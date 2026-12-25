#import "KMRpcClient.h"
#import "KMCompat.h"
#import "KMTlsTransport.h"
#import "KMVault.h"
#include <libkern/OSAtomic.h>

NSString *const KMRpcErrorDomain = @"com.komari.monitor6.rpc";
NSString *const KMErrorKindUserInfoKey = @"KMErrorKind";
NSString *const KMErrorHttpStatusUserInfoKey = @"KMErrorHttpStatus";
NSString *const KMErrorRetryAfterUserInfoKey = @"KMErrorRetryAfter";

static NSError *KMRpcError(KMErrorKind kind, NSString *message, NSInteger httpStatus, NSTimeInterval retryAfter) {
    NSMutableDictionary *ui = [NSMutableDictionary dictionary];
    ui[NSLocalizedDescriptionKey] = message.length > 0 ? message : @"请求失败";
    ui[KMErrorKindUserInfoKey] = @(kind);
    if (httpStatus > 0) ui[KMErrorHttpStatusUserInfoKey] = @(httpStatus);
    if (retryAfter > 0) ui[KMErrorRetryAfterUserInfoKey] = @(retryAfter);
    return [NSError errorWithDomain:KMRpcErrorDomain code:(NSInteger)kind userInfo:ui];
}

static NSError *KMRpcErrorFromMessage(NSString *message, NSInteger rpcCode, NSInteger httpStatus, NSTimeInterval retryAfter) {
    NSString *msg = message ?: @"";
    NSString *lower = [msg lowercaseString];
    if (KMStringContains(lower, @"invalid 2fa")) {
        return KMRpcError(KMErrorKindTwoFactorInvalid, @"2FA 验证码错误，请重试", httpStatus, 0);
    }
    if (KMStringContains(lower, @"2fa code is required") ||
        (KMStringContains(lower, @"2fa") && KMStringContains(lower, @"required"))) {
        return KMRpcError(KMErrorKindTwoFactorRequired, @"此操作需要 2FA 双重验证码", httpStatus, 0);
    }
    if (KMStringContains(lower, @"private site")) {
        return KMRpcError(KMErrorKindPrivateSite, @"该站点为私有站点，请先登录", httpStatus, 0);
    }
    if (httpStatus == 429) {
        return KMRpcError(KMErrorKindRateLimited, @"请求过于频繁 (HTTP 429)，请稍后重试", httpStatus, retryAfter > 0 ? retryAfter : 5.0);
    }
    if (rpcCode == -32601 || KMStringContains(lower, @"method not found")) {
        return KMRpcError(KMErrorKindMethodNotFound, msg.length > 0 ? msg : @"接口不支持", httpStatus, 0);
    }
    if (httpStatus == 401 || httpStatus == 403 ||
        KMStringContains(lower, @"unauthorized") ||
        KMStringContains(lower, @"permission denied") ||
        KMStringContains(lower, @"invalid credentials")) {
        NSString *friendly = KMStringContains(lower, @"invalid credentials")
            ? @"用户名或密码错误"
            : (msg.length > 0 ? msg : @"未授权或登录已过期");
        return KMRpcError(KMErrorKindUnauthorized, friendly, httpStatus, 0);
    }
    KMErrorKind kind = (rpcCode != 0) ? KMErrorKindRpcError : KMErrorKindServerError;
    return KMRpcError(kind, msg.length > 0 ? msg : @"请求失败", httpStatus, 0);
}

KMErrorKind KMErrorKindFromError(NSError *error) {
    if (!error) return KMErrorKindServerError;
    if ([error.domain isEqualToString:KMRpcErrorDomain]) {
        NSNumber *n = error.userInfo[KMErrorKindUserInfoKey];
        if (n) return (KMErrorKind)[n integerValue];
    }
    return KMErrorKindNetwork;
}

BOOL KMErrorNeeds2FA(NSError *error) {
    KMErrorKind k = KMErrorKindFromError(error);
    return k == KMErrorKindTwoFactorRequired || k == KMErrorKindTwoFactorInvalid;
}

BOOL KMErrorIsAuthFailure(NSError *error) {
    KMErrorKind k = KMErrorKindFromError(error);
    return k == KMErrorKindUnauthorized || k == KMErrorKindPrivateSite;
}

NSTimeInterval KMErrorRetryAfter(NSError *error) {
    NSNumber *n = error.userInfo[KMErrorRetryAfterUserInfoKey];
    return n ? [n doubleValue] : 0;
}

@interface KMRpcClient () {
    volatile int32_t _nextRpcId;
    NSString *_ephemeralSecret;
    dispatch_queue_t _workQueue;
}
@end

@implementation KMRpcClient

- (instancetype)initWithProfile:(KMServerProfile *)profile {
    return [self initWithProfile:profile ephemeralSecret:nil];
}

- (instancetype)initWithProfile:(KMServerProfile *)profile ephemeralSecret:(NSString *)ephemeralSecret {
    self = [super init];
    if (self) {
        _profile = [profile copy];
        _ephemeralSecret = [ephemeralSecret copy];
        _nextRpcId = 1;
        _workQueue = dispatch_queue_create("com.komari.monitor6.rpc", DISPATCH_QUEUE_CONCURRENT);
    }
    return self;
}

- (NSString *)baseUrl {
    return KMNormalizeBaseUrl(self.profile.baseUrl);
}

- (NSDictionary *)buildAuthHeadersWith2FA:(NSString *)twoFactorCode {
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    headers[@"Accept"] = @"application/json";
    headers[@"Content-Type"] = @"application/json";
    if (self.profile.authMode == KMAuthModeApiKey) {
        NSString *key = _ephemeralSecret.length > 0 ? _ephemeralSecret : [[KMVault sharedVault] readApiKeyForServer:self.profile.serverId];
        if (key.length > 0) {
            headers[@"Authorization"] = [@"Bearer " stringByAppendingString:key];
        }
    } else if (self.profile.authMode == KMAuthModePassword) {
        NSString *sess = _ephemeralSecret.length > 0 ? _ephemeralSecret : [[KMVault sharedVault] readSessionTokenForServer:self.profile.serverId];
        if (sess.length > 0) {
            headers[@"Cookie"] = [@"session_token=" stringByAppendingString:sess];
        }
    }
    NSString *code = KMTrim(twoFactorCode);
    if (code.length > 0) {
        headers[@"X-2FA-Code"] = code;
    }
    return headers;
}

- (NSString *)extractSessionCookieFromHeaders:(NSArray *)setCookies {
    for (NSString *raw in setCookies) {
        NSRange r = [raw rangeOfString:@"session_token="];
        if (r.location != NSNotFound) {
            NSString *tail = [raw substringFromIndex:NSMaxRange(r)];
            NSRange semi = [tail rangeOfString:@";"];
            NSString *val = KMTrim(semi.location != NSNotFound ? [tail substringToIndex:semi.location] : tail);
            if (val.length > 0) return val;
        }
    }
    return nil;
}

- (NSString *)extractErrorMessageFromBody:(id)data {
    NSDictionary *d = KMSafeDict(data);
    if (!d) return nil;
    NSDictionary *errObj = KMSafeDict(d[@"error"]);
    if (errObj && !KMIsNull(errObj[@"message"])) return KMSafeString(errObj[@"message"]);
    if (!KMIsNull(d[@"message"])) return KMSafeString(d[@"message"]);
    if (!KMIsNull(d[@"error"])) return KMSafeString(d[@"error"]);
    return nil;
}

- (NSTimeInterval)parseRetryAfter:(KMHTTPResponse *)resp {
    NSString *ra = KMTrim(resp.headers[@"retry-after"]);
    if (ra.length == 0) return 0;
    double sec = [ra doubleValue];
    return (sec > 0 && sec <= 300) ? sec : 5.0;
}

- (void)dispatchMain:(dispatch_block_t)block {
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

#pragma mark - Synchronous Core RPC2 / REST Helpers (called on _workQueue)

- (id)syncRpcCall:(NSString *)method params:(id)params twoFactorCode:(NSString *)twoFactorCode error:(NSError **)outError {
    NSDictionary *headers = [self buildAuthHeadersWith2FA:twoFactorCode];
    int32_t reqId = OSAtomicIncrement32(&_nextRpcId);
    id bodyParams = params;
    NSString *code = KMTrim(twoFactorCode);
    if (code.length > 0 && [params isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *m = [(NSDictionary *)params mutableCopy];
        m[@"2fa_code"] = code;
        bodyParams = m;
    }

    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:@{
        @"jsonrpc": @"2.0",
        @"id": @(reqId),
        @"method": method ?: @""
    }];
    if (bodyParams) payload[@"params"] = bodyParams;

    NSData *bodyData = KMEncodeJSONObject(payload);
    NSString *url = [[self baseUrl] stringByAppendingString:@"/api/rpc2"];
    NSError *netErr = nil;
    KMHTTPResponse *resp = [KMTlsHTTPClient sendMethod:@"POST"
                                                   url:url
                                               headers:headers
                                                  body:bodyData
                                         allowInsecure:self.profile.allowInsecureTLS
                                               timeout:18.0
                                                 error:&netErr];
    if (!resp) {
        if (outError) *outError = KMRpcError(KMErrorKindNetwork, netErr.localizedDescription ?: @"无法连接服务器", 0, 0);
        return nil;
    }

    id decoded = KMDecodeJSONData(resp.body);
    if (resp.statusCode == 404 || resp.statusCode == 405) {
        if (outError) *outError = KMRpcError(KMErrorKindMethodNotFound, @"RPC2 接口不可用", resp.statusCode, 0);
        return nil;
    }
    if (resp.statusCode >= 400) {
        NSString *msg = [self extractErrorMessageFromBody:decoded] ?: [NSString stringWithFormat:@"HTTP %ld", (long)resp.statusCode];
        if (outError) *outError = KMRpcErrorFromMessage(msg, 0, resp.statusCode, [self parseRetryAfter:resp]);
        return nil;
    }
    NSDictionary *dict = KMSafeDict(decoded);
    if (dict) {
        NSDictionary *errObj = KMSafeDict(dict[@"error"]);
        if (errObj) {
            NSInteger rpcCode = KMSafeInt(errObj[@"code"], -32000);
            NSString *errMsg = KMSafeStringOrEmpty(errObj[@"message"]);
            if (errMsg.length == 0) errMsg = @"RPC 错误";
            if (outError) *outError = KMRpcErrorFromMessage(errMsg, rpcCode, resp.statusCode, 0);
            return nil;
        }
        return dict[@"result"];
    }
    if (outError) *outError = KMRpcError(KMErrorKindInvalidResponse, @"服务器返回了非预期的数据格式", resp.statusCode, 0);
    return nil;
}

- (id)syncRestMethod:(NSString *)httpMethod
                path:(NSString *)path
               query:(NSDictionary *)query
                body:(id)bodyObj
       twoFactorCode:(NSString *)twoFactorCode
      unwrapStandard:(BOOL)unwrapStandard
               error:(NSError **)outError {
    NSMutableString *fullPath = [NSMutableString stringWithString:path ?: @"/"];
    if (query.count > 0) {
        NSMutableArray *qs = [NSMutableArray array];
        for (NSString *k in query) {
            NSString *v = KMSafeStringOrEmpty(query[k]);
            if (v.length > 0) {
                [qs addObject:[NSString stringWithFormat:@"%@=%@", KMURLEncode(k), KMURLEncode(v)]];
            }
        }
        if (qs.count > 0) {
            [fullPath appendFormat:@"%@%@", KMStringContains(fullPath, @"?") ? @"&" : @"?", [qs componentsJoinedByString:@"&"]];
        }
    }

    NSDictionary *headers = [self buildAuthHeadersWith2FA:twoFactorCode];
    NSData *bodyData = bodyObj ? KMEncodeJSONObject(bodyObj) : nil;
    NSString *url = [[self baseUrl] stringByAppendingString:fullPath];

    NSError *netErr = nil;
    KMHTTPResponse *resp = [KMTlsHTTPClient sendMethod:httpMethod
                                                   url:url
                                               headers:headers
                                                  body:bodyData
                                         allowInsecure:self.profile.allowInsecureTLS
                                               timeout:18.0
                                                 error:&netErr];
    if (!resp) {
        if (outError) *outError = KMRpcError(KMErrorKindNetwork, netErr.localizedDescription ?: @"无法连接服务器", 0, 0);
        return nil;
    }

    id decoded = KMDecodeJSONData(resp.body);
    if (resp.statusCode >= 400) {
        NSString *msg = [self extractErrorMessageFromBody:decoded] ?: [NSString stringWithFormat:@"HTTP %ld", (long)resp.statusCode];
        if (outError) *outError = KMRpcErrorFromMessage(msg, 0, resp.statusCode, [self parseRetryAfter:resp]);
        return nil;
    }
    NSDictionary *dict = KMSafeDict(decoded);
    if (dict) {
        if ([KMSafeString(dict[@"status"]) isEqualToString:@"error"]) {
            NSString *msg = KMSafeString(dict[@"message"]) ?: KMSafeString(dict[@"error"]) ?: @"请求失败";
            if (outError) *outError = KMRpcErrorFromMessage(msg, 0, resp.statusCode, 0);
            return nil;
        }
        if (unwrapStandard && dict[@"status"] && dict[@"data"]) {
            return dict[@"data"];
        }
    }
    return decoded ?: resp.body;
}

- (id)syncAdminWithRestFallbackRpc:(NSString *)rpcMethod
                            params:(id)params
                          restPath:(NSString *)restPath
                     twoFactorCode:(NSString *)twoFactorCode
                        restUnwrap:(BOOL)restUnwrap
                             error:(NSError **)outError {
    NSError *err = nil;
    id res = [self syncRpcCall:rpcMethod params:params twoFactorCode:twoFactorCode error:&err];
    if (!err) return res;
    KMErrorKind kind = KMErrorKindFromError(err);
    if (KMErrorNeeds2FA(err) || KMErrorIsAuthFailure(err) || kind == KMErrorKindNetwork || kind != KMErrorKindMethodNotFound) {
        if (outError) *outError = err;
        return nil;
    }
    return [self syncRestMethod:@"POST" path:restPath query:nil body:params twoFactorCode:twoFactorCode unwrapStandard:restUnwrap error:outError];
}

#pragma mark - Auth

- (void)loginWithUsername:(NSString *)username
                 password:(NSString *)password
            twoFactorCode:(NSString *)twoFactorCode
               completion:(void (^)(NSString *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSMutableDictionary *body = [NSMutableDictionary dictionaryWithDictionary:@{
            @"username": KMTrim(username),
            @"password": password ?: @""
        }];
        NSString *code = KMTrim(twoFactorCode);
        if (code.length > 0) body[@"2fa_code"] = code;

        NSString *url = [[self baseUrl] stringByAppendingString:@"/api/login"];
        NSError *netErr = nil;
        KMHTTPResponse *resp = [KMTlsHTTPClient sendMethod:@"POST"
                                                       url:url
                                                   headers:@{@"Accept": @"application/json", @"Content-Type": @"application/json"}
                                                      body:KMEncodeJSONObject(body)
                                             allowInsecure:self.profile.allowInsecureTLS
                                                   timeout:18.0
                                                     error:&netErr];
        if (!resp) {
            NSError *e = KMRpcError(KMErrorKindNetwork, netErr.localizedDescription ?: @"连接失败", 0, 0);
            [self dispatchMain:^{ if (completion) completion(nil, e); }];
            return;
        }
        id decoded = KMDecodeJSONData(resp.body);
        NSDictionary *dict = KMSafeDict(decoded);
        if (resp.statusCode >= 400 || [KMSafeString(dict[@"status"]) isEqualToString:@"error"]) {
            NSString *msg = [self extractErrorMessageFromBody:dict] ?: [NSString stringWithFormat:@"登录失败 (HTTP %ld)", (long)resp.statusCode];
            NSError *e = KMRpcErrorFromMessage(msg, 0, resp.statusCode, [self parseRetryAfter:resp]);
            [self dispatchMain:^{ if (completion) completion(nil, e); }];
            return;
        }

        NSString *token = [self extractSessionCookieFromHeaders:resp.setCookieHeaders];
        if (token.length == 0 && dict) {
            NSDictionary *dataDict = KMSafeDict(dict[@"data"]);
            if (dataDict) {
                NSDictionary *sc = KMSafeDict(dataDict[@"set-cookie"]);
                if (sc && KMSafeString(sc[@"session_token"]).length > 0) {
                    token = KMSafeString(sc[@"session_token"]);
                } else if (KMSafeString(dataDict[@"session_token"]).length > 0) {
                    token = KMSafeString(dataDict[@"session_token"]);
                }
            }
        }
        if (token.length == 0) {
            NSError *e = KMRpcError(KMErrorKindInvalidResponse, @"登录成功但未收到 session_token", resp.statusCode, 0);
            [self dispatchMain:^{ if (completion) completion(nil, e); }];
            return;
        }
        if (self.profile.serverId.length > 0 && !self->_ephemeralSecret) {
            [[KMVault sharedVault] writeSessionToken:token forServer:self.profile.serverId];
        }
        [self dispatchMain:^{ if (completion) completion(token, nil); }];
    });
}

- (void)logoutWithCompletion:(void (^)(void))completion {
    dispatch_async(_workQueue, ^{
        NSDictionary *headers = [self buildAuthHeadersWith2FA:nil];
        NSString *url = [[self baseUrl] stringByAppendingString:@"/api/logout"];
        [KMTlsHTTPClient sendMethod:@"GET" url:url headers:headers body:nil allowInsecure:self.profile.allowInsecureTLS timeout:8.0 error:nil];
        if (self.profile.serverId.length > 0) {
            [[KMVault sharedVault] writeSessionToken:nil forServer:self.profile.serverId];
        }
        [self dispatchMain:^{ if (completion) completion(); }];
    });
}

#pragma mark - Public / Common Monitoring

- (void)getPublicInfo:(void (^)(KMPublicSiteInfo *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRestMethod:@"GET" path:@"/api/public" query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&err];
        NSDictionary *d = KMSafeDict(res);
        if (d) {
            KMPublicSiteInfo *info = [KMPublicSiteInfo fromJSON:d];
            [self dispatchMain:^{ if (completion) completion(info, nil); }];
            return;
        }
        if (err && KMErrorIsAuthFailure(err)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *rpcErr = nil;
        id rpcRes = [self syncRpcCall:@"common:getPublicInfo" params:nil twoFactorCode:nil error:&rpcErr];
        NSDictionary *rd = KMSafeDict(rpcRes);
        if (rd) {
            KMPublicSiteInfo *info = [KMPublicSiteInfo fromJSON:rd];
            [self dispatchMain:^{ if (completion) completion(info, nil); }];
        } else {
            [self dispatchMain:^{ if (completion) completion(nil, rpcErr ?: err); }];
        }
    });
}

- (void)getMe:(void (^)(KMUserMe *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"common:getMe" params:nil twoFactorCode:nil error:&err];
        NSDictionary *d = KMSafeDict(res);
        if (d) {
            KMUserMe *me = [KMUserMe fromJSON:d];
            [self dispatchMain:^{ if (completion) completion(me, nil); }];
            return;
        }
        if (err && KMErrorKindFromError(err) == KMErrorKindNetwork) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET" path:@"/api/me" query:nil body:nil twoFactorCode:nil unwrapStandard:NO error:&restErr];
        NSDictionary *rd = KMSafeDict(restRes);
        if (rd) {
            NSDictionary *inner = KMSafeDict(rd[@"data"]) ?: rd;
            KMUserMe *me = [KMUserMe fromJSON:inner];
            [self dispatchMain:^{ if (completion) completion(me, nil); }];
            return;
        }
        [self dispatchMain:^{ if (completion) completion([KMUserMe guestUser], nil); }];
    });
}

- (void)getVersion:(void (^)(KMServerVersion *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRestMethod:@"GET" path:@"/api/version" query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&err];
        NSDictionary *d = KMSafeDict(res);
        if (!d) {
            id rpcRes = [self syncRpcCall:@"common:getVersion" params:nil twoFactorCode:nil error:nil];
            d = KMSafeDict(rpcRes);
        }
        KMServerVersion *ver = d ? [KMServerVersion fromJSON:d] : nil;
        [self dispatchMain:^{ if (completion) completion(ver, nil); }];
    });
}

- (NSArray *)parseNodeCollection:(id)raw {
    NSMutableArray *list = [NSMutableArray array];
    NSArray *arr = KMSafeArray(raw);
    if (arr) {
        for (id item in arr) {
            NSDictionary *d = KMSafeDict(item);
            if (d) [list addObject:[KMNodeInfo fromJSON:d fallbackUuid:nil]];
        }
        return list;
    }
    NSDictionary *dict = KMSafeDict(raw);
    if (dict) {
        for (id key in dict) {
            NSDictionary *val = KMSafeDict(dict[key]);
            if (val) [list addObject:[KMNodeInfo fromJSON:val fallbackUuid:KMSafeString(key)]];
        }
    }
    return list;
}

- (void)getNodes:(void (^)(NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"common:getNodes" params:nil twoFactorCode:nil error:&err];
        if (!err && res) {
            NSArray *list = [self parseNodeCollection:res];
            [self dispatchMain:^{ if (completion) completion(list, nil); }];
            return;
        }
        if (err && (KMErrorIsAuthFailure(err) || KMErrorKindFromError(err) == KMErrorKindNetwork)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET" path:@"/api/nodes" query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&restErr];
        if (!restErr && restRes) {
            NSArray *list = [self parseNodeCollection:restRes];
            [self dispatchMain:^{ if (completion) completion(list, nil); }];
        } else {
            [self dispatchMain:^{ if (completion) completion(nil, restErr ?: err); }];
        }
    });
}

- (void)getNodesLatestStatus:(NSArray *)uuids completion:(void (^)(NSDictionary *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        id params = (uuids.count > 0) ? @{@"uuids": uuids} : nil;
        NSError *err = nil;
        id res = [self syncRpcCall:@"common:getNodesLatestStatus" params:params twoFactorCode:nil error:&err];
        if (err) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        NSDictionary *dict = KMSafeDict(res);
        for (id key in dict) {
            NSDictionary *val = KMSafeDict(dict[key]);
            if (val) {
                NSString *ks = KMSafeStringOrEmpty(key);
                out[ks] = [KMNodeStatus fromRpcJSON:val uuid:ks];
            }
        }
        [self dispatchMain:^{ if (completion) completion(out, nil); }];
    });
}

- (NSArray *)parseLoadList:(id)raw uuid:(NSString *)uuid {
    NSMutableArray *records = [NSMutableArray array];
    NSArray *arr = KMSafeArray(raw);
    if (arr) {
        for (id item in arr) {
            NSDictionary *d = KMSafeDict(item);
            if (d) [records addObject:[KMLoadRecord fromJSON:d clientId:uuid]];
        }
    } else {
        NSDictionary *dict = KMSafeDict(raw);
        id inner = dict[@"records"];
        NSArray *innerArr = KMSafeArray(inner);
        NSDictionary *innerDict = KMSafeDict(inner);
        if (innerArr) {
            for (id item in innerArr) {
                NSDictionary *d = KMSafeDict(item);
                if (d) [records addObject:[KMLoadRecord fromJSON:d clientId:uuid]];
            }
        } else if (innerDict) {
            NSArray *nodeList = KMSafeArray(innerDict[uuid]);
            if (!nodeList && innerDict.count > 0) {
                nodeList = KMSafeArray(innerDict.allValues.firstObject);
            }
            for (id item in nodeList ?: @[]) {
                NSDictionary *d = KMSafeDict(item);
                if (d) [records addObject:[KMLoadRecord fromJSON:d clientId:uuid]];
            }
        }
    }
    [records sortUsingComparator:^NSComparisonResult(KMLoadRecord *a, KMLoadRecord *b) {
        if (a.time < b.time) return NSOrderedAscending;
        if (a.time > b.time) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    return records;
}

- (void)getNodeRecentStatus:(NSString *)uuid completion:(void (^)(NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"common:getNodeRecentStatus" params:@{@"uuid": uuid ?: @""} twoFactorCode:nil error:&err];
        if (!err && res) {
            NSArray *recs = [self parseLoadList:res uuid:uuid];
            [self dispatchMain:^{ if (completion) completion(recs, nil); }];
            return;
        }
        if (err && (KMErrorIsAuthFailure(err) || KMErrorKindFromError(err) == KMErrorKindNetwork)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET" path:[NSString stringWithFormat:@"/api/recent/%@", uuid ?: @""] query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&restErr];
        if (!restErr && restRes) {
            NSArray *recs = [self parseLoadList:restRes uuid:uuid];
            [self dispatchMain:^{ if (completion) completion(recs, nil); }];
        } else {
            [self dispatchMain:^{ if (completion) completion(nil, restErr ?: err); }];
        }
    });
}

- (void)getLoadRecordsForUuid:(NSString *)uuid hours:(NSInteger)hours maxCount:(NSInteger)maxCount completion:(void (^)(NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSDictionary *params = @{
            @"type": @"load",
            @"uuid": uuid ?: @"",
            @"load_type": @"all",
            @"maxCount": @(maxCount > 0 ? maxCount : 360),
            @"hours": @(hours)
        };
        NSError *err = nil;
        id res = [self syncRpcCall:@"common:getRecords" params:params twoFactorCode:nil error:&err];
        if (!err && res) {
            NSArray *recs = [self parseLoadList:res uuid:uuid];
            [self dispatchMain:^{ if (completion) completion(recs, nil); }];
            return;
        }
        if (err && (KMErrorIsAuthFailure(err) || KMErrorKindFromError(err) == KMErrorKindNetwork)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET"
                                     path:@"/api/records/load"
                                    query:@{@"uuid": uuid ?: @"", @"hours": [@(hours) stringValue]}
                                     body:nil
                            twoFactorCode:nil
                           unwrapStandard:YES
                                    error:&restErr];
        if (!restErr && restRes) {
            NSArray *recs = [self parseLoadList:restRes uuid:uuid];
            [self dispatchMain:^{ if (completion) completion(recs, nil); }];
        } else {
            [self dispatchMain:^{ if (completion) completion(nil, restErr ?: err); }];
        }
    });
}

- (void)getTodayTrafficSummaryForUuid:(NSString *)uuid completion:(void (^)(NSDictionary *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        NSTimeInterval midnight = KMMidnightTodayTimestamp();
        NSMutableDictionary *params = [NSMutableDictionary dictionaryWithDictionary:@{
            @"type": @"load",
            @"start": KMFormatRFC3339UTC(midnight),
            @"end": KMFormatRFC3339UTC(now),
            @"load_type": @"network",
            @"maxCount": @(uuid.length > 0 ? 1000 : 3000)
        }];
        if (uuid.length > 0) params[@"uuid"] = uuid;

        NSError *err = nil;
        id res = [self syncRpcCall:@"common:getRecords" params:params twoFactorCode:nil error:&err];
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        NSDictionary *dict = KMSafeDict(res);
        NSDictionary *recMap = dict ? KMSafeDict(dict[@"records"]) : nil;
        if (recMap) {
            for (id key in recMap) {
                NSString *nid = KMSafeStringOrEmpty(key);
                NSArray *arr = KMSafeArray(recMap[key]);
                if (arr) {
                    NSMutableArray *recs = [NSMutableArray arrayWithCapacity:arr.count];
                    for (id item in arr) {
                        NSDictionary *m = KMSafeDict(item);
                        if (m) [recs addObject:[KMLoadRecord fromJSON:m clientId:nid]];
                    }
                    out[nid] = [KMNodeDailyTraffic fromRecords:recs];
                }
            }
        } else if (uuid.length > 0 && res) {
            NSArray *recs = [self parseLoadList:res uuid:uuid];
            out[uuid] = [KMNodeDailyTraffic fromRecords:recs];
        }
        [self dispatchMain:^{ if (completion) completion(out, nil); }];
    });
}

- (KMPingRecordsResponse *)parsePingResponse:(id)raw {
    KMPingRecordsResponse *resp = [[KMPingRecordsResponse alloc] init];
    NSDictionary *d = KMSafeDict(raw);
    if (!d) {
        resp.records = @[];
        resp.tasks = @[];
        return resp;
    }
    NSMutableArray *recs = [NSMutableArray array];
    for (id item in KMSafeArray(d[@"records"]) ?: @[]) {
        NSDictionary *m = KMSafeDict(item);
        if (m) [recs addObject:[KMPingRecord fromJSON:m]];
    }
    [recs sortUsingComparator:^NSComparisonResult(KMPingRecord *a, KMPingRecord *b) {
        if (a.time < b.time) return NSOrderedAscending;
        if (a.time > b.time) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSMutableArray *tasks = [NSMutableArray array];
    for (id item in KMSafeArray(d[@"tasks"]) ?: @[]) {
        NSDictionary *m = KMSafeDict(item);
        if (m) [tasks addObject:[KMPingTaskSummary fromJSON:m]];
    }
    resp.records = recs;
    resp.tasks = tasks;
    resp.fromTs = KMParseDateTimestamp(d[@"from"]);
    resp.toTs = KMParseDateTimestamp(d[@"to"]);
    return resp;
}

- (void)getPingRecordsForUuid:(NSString *)uuid hours:(NSInteger)hours taskId:(NSInteger)taskId maxCount:(NSInteger)maxCount completion:(void (^)(KMPingRecordsResponse *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSDictionary *params = @{
            @"type": @"ping",
            @"uuid": uuid ?: @"",
            @"hours": @(hours),
            @"task_id": @(taskId),
            @"maxCount": @(maxCount > 0 ? maxCount : 2400)
        };
        NSError *err = nil;
        id res = [self syncRpcCall:@"common:getRecords" params:params twoFactorCode:nil error:&err];
        if (!err && res) {
            KMPingRecordsResponse *pr = [self parsePingResponse:res];
            [self dispatchMain:^{ if (completion) completion(pr, nil); }];
            return;
        }
        if (err && (KMErrorIsAuthFailure(err) || KMErrorKindFromError(err) == KMErrorKindNetwork)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSMutableDictionary *q = [NSMutableDictionary dictionaryWithDictionary:@{
            @"uuid": uuid ?: @"",
            @"hours": [@(hours) stringValue]
        }];
        if (taskId > 0) q[@"task_id"] = [@(taskId) stringValue];
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET" path:@"/api/records/ping" query:q body:nil twoFactorCode:nil unwrapStandard:YES error:&restErr];
        if (!restErr && restRes) {
            KMPingRecordsResponse *pr = [self parsePingResponse:restRes];
            [self dispatchMain:^{ if (completion) completion(pr, nil); }];
        } else {
            [self dispatchMain:^{ if (completion) completion(nil, restErr ?: err); }];
        }
    });
}

#pragma mark - Admin APIs

- (void)adminListClients:(void (^)(NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:listClients" params:nil twoFactorCode:nil error:&err];
        if (!err && res) {
            NSArray *list = [self parseNodeCollection:res];
            [self dispatchMain:^{ if (completion) completion(list, nil); }];
            return;
        }
        if (err && (KMErrorIsAuthFailure(err) || KMErrorKindFromError(err) == KMErrorKindNetwork)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET" path:@"/api/admin/client/list" query:nil body:nil twoFactorCode:nil unwrapStandard:NO error:&restErr];
        if (!restErr && restRes) {
            NSDictionary *d = KMSafeDict(restRes);
            NSArray *list = [self parseNodeCollection:(d && d[@"data"]) ? d[@"data"] : restRes];
            [self dispatchMain:^{ if (completion) completion(list, nil); }];
        } else {
            [self dispatchMain:^{ if (completion) completion(nil, restErr ?: err); }];
        }
    });
}

- (void)adminAddClientWithName:(NSString *)name completion:(void (^)(NSString *, NSString *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSString *t = KMTrim(name);
        NSDictionary *params = t.length > 0 ? @{@"name": t} : @{};
        NSError *err = nil;
        id res = [self syncAdminWithRestFallbackRpc:@"admin:addClient" params:params restPath:@"/api/admin/client/add" twoFactorCode:nil restUnwrap:NO error:&err];
        NSDictionary *d = KMSafeDict(res);
        if (d) {
            NSDictionary *data = KMSafeDict(d[@"data"]) ?: d;
            NSString *uid = KMSafeStringOrEmpty(data[@"uuid"]);
            NSString *tok = KMSafeStringOrEmpty(data[@"token"]);
            [self dispatchMain:^{ if (completion) completion(uid, tok, nil); }];
        } else {
            NSError *outErr = err ?: KMRpcError(KMErrorKindInvalidResponse, @"创建节点响应异常", 0, 0);
            [self dispatchMain:^{ if (completion) completion(nil, nil, outErr); }];
        }
    });
}

- (void)adminGetClientToken:(NSString *)uuid completion:(void (^)(NSString *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:getClientToken" params:@{@"uuid": uuid ?: @""} twoFactorCode:nil error:&err];
        NSDictionary *d = KMSafeDict(res);
        if (d && KMSafeString(d[@"token"]).length > 0) {
            NSString *tok = KMSafeString(d[@"token"]);
            [self dispatchMain:^{ if (completion) completion(tok, nil); }];
            return;
        }
        if (err && (KMErrorIsAuthFailure(err) || KMErrorKindFromError(err) == KMErrorKindNetwork)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET" path:[NSString stringWithFormat:@"/api/admin/client/%@/token", uuid ?: @""] query:nil body:nil twoFactorCode:nil unwrapStandard:NO error:&restErr];
        NSDictionary *rd = KMSafeDict(restRes);
        NSString *tok = KMSafeString(rd[@"token"]) ?: KMSafeString(KMSafeDict(rd[@"data"])[@"token"]) ?: @"";
        [self dispatchMain:^{ if (completion) completion(tok, restErr); }];
    });
}

- (void)adminEditClient:(NSString *)uuid fields:(NSDictionary *)fields completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSMutableDictionary *params = [NSMutableDictionary dictionaryWithDictionary:fields ?: @{}];
        params[@"uuid"] = uuid ?: @"";
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:editClient"
                                    params:params
                                  restPath:[NSString stringWithFormat:@"/api/admin/client/%@/edit", uuid ?: @""]
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminRemoveClient:(NSString *)uuid completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:removeClient"
                                    params:@{@"uuid": uuid ?: @""}
                                  restPath:[NSString stringWithFormat:@"/api/admin/client/%@/remove", uuid ?: @""]
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminGetClientTraffic:(NSString *)uuid completion:(void (^)(KMAdminClientTraffic *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:getClientTraffic" params:@{@"uuid": uuid ?: @""} twoFactorCode:nil error:&err];
        NSDictionary *d = KMSafeDict(res);
        if (d) {
            KMAdminClientTraffic *t = [KMAdminClientTraffic fromJSON:d];
            [self dispatchMain:^{ if (completion) completion(t, nil); }];
            return;
        }
        if (err && (KMErrorIsAuthFailure(err) || KMErrorKindFromError(err) == KMErrorKindNetwork)) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSError *restErr = nil;
        id restRes = [self syncRestMethod:@"GET" path:[NSString stringWithFormat:@"/api/admin/client/%@/traffic", uuid ?: @""] query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&restErr];
        NSDictionary *rd = KMSafeDict(restRes);
        if (rd) {
            KMAdminClientTraffic *t = [KMAdminClientTraffic fromJSON:rd];
            [self dispatchMain:^{ if (completion) completion(t, nil); }];
        } else {
            NSError *outErr = restErr ?: KMRpcError(KMErrorKindInvalidResponse, @"当前服务端版本不支持流量账期接口（需 Komari v1.6+）", 0, 0);
            [self dispatchMain:^{ if (completion) completion(nil, outErr); }];
        }
    });
}

- (void)adminUpdateTrafficConfigForUuid:(NSString *)uuid mode:(NSString *)mode resetDay:(NSInteger)resetDay intervalDays:(NSInteger)intervalDays timezone:(NSString *)timezone completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSDictionary *payload = @{
            @"uuid": uuid ?: @"",
            @"mode": mode ?: @"agent",
            @"reset_day": @(resetDay),
            @"interval_days": @(intervalDays),
            @"timezone": timezone.length > 0 ? timezone : @"Asia/Shanghai",
            @"preserve_current_usage": @YES
        };
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:updateClientTrafficConfig"
                                    params:payload
                                  restPath:[NSString stringWithFormat:@"/api/admin/client/%@/traffic/config", uuid ?: @""]
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminCalibrateTrafficForUuid:(NSString *)uuid targetUp:(NSNumber *)targetUp targetDown:(NSNumber *)targetDown note:(NSString *)note completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:@{
            @"uuid": uuid ?: @"",
            @"suppress_alert": @YES
        }];
        if (targetUp) payload[@"target_up"] = targetUp;
        if (targetDown) payload[@"target_down"] = targetDown;
        NSString *trimmedNote = KMTrim(note);
        if (trimmedNote.length > 0) payload[@"note"] = trimmedNote;
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:calibrateClientTraffic"
                                    params:payload
                                  restPath:[NSString stringWithFormat:@"/api/admin/client/%@/traffic/calibrate", uuid ?: @""]
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminResetTrafficCycleForUuid:(NSString *)uuid note:(NSString *)note completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:@{@"uuid": uuid ?: @""}];
        NSString *trimmedNote = KMTrim(note);
        if (trimmedNote.length > 0) payload[@"note"] = trimmedNote;
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:resetClientTrafficCycle"
                                    params:payload
                                  restPath:[NSString stringWithFormat:@"/api/admin/client/%@/traffic/reset", uuid ?: @""]
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminGetAllPingTasks:(void (^)(NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:getAllPingTasks" params:nil twoFactorCode:nil error:&err];
        if (err && !KMErrorIsAuthFailure(err) && KMErrorKindFromError(err) != KMErrorKindNetwork) {
            err = nil;
            res = [self syncRestMethod:@"GET" path:@"/api/admin/ping/" query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&err];
        }
        if (err) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSMutableArray *out = [NSMutableArray array];
        for (id item in KMSafeArray(res) ?: @[]) {
            NSDictionary *d = KMSafeDict(item);
            if (d) [out addObject:[KMAdminPingTask fromJSON:d]];
        }
        [self dispatchMain:^{ if (completion) completion(out, nil); }];
    });
}

- (void)adminAddPingTaskWithName:(NSString *)name target:(NSString *)target type:(NSString *)type interval:(NSInteger)interval clients:(NSArray *)clients defaultOn:(BOOL)defaultOn completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSDictionary *params = @{
            @"name": KMTrim(name),
            @"target": KMTrim(target),
            @"type": type ?: @"icmp",
            @"interval": @(interval),
            @"clients": clients ?: @[],
            @"default_on": @(defaultOn)
        };
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:addPingTask" params:params restPath:@"/api/admin/ping/add" twoFactorCode:nil restUnwrap:YES error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminEditPingTask:(KMAdminPingTask *)task completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSDictionary *params = @{@"tasks": @[[task toJSON]]};
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:editPingTask" params:params restPath:@"/api/admin/ping/edit" twoFactorCode:nil restUnwrap:YES error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminDeletePingTasks:(NSArray *)ids completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:deletePingTask" params:@{@"id": ids ?: @[]} restPath:@"/api/admin/ping/delete" twoFactorCode:nil restUnwrap:YES error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminGetTasks:(void (^)(NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:getTasks" params:nil twoFactorCode:nil error:&err];
        if (err && !KMErrorIsAuthFailure(err) && KMErrorKindFromError(err) != KMErrorKindNetwork) {
            err = nil;
            res = [self syncRestMethod:@"GET" path:@"/api/admin/task/all" query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&err];
        }
        if (err) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSMutableArray *out = [NSMutableArray array];
        NSArray *arr = KMSafeArray(res) ?: @[];
        for (id item in [arr reverseObjectEnumerator]) {
            NSDictionary *d = KMSafeDict(item);
            if (d) [out addObject:[KMExecTask fromJSON:d]];
        }
        [self dispatchMain:^{ if (completion) completion(out, nil); }];
    });
}

- (void)adminExecCommand:(NSString *)command clients:(NSArray *)clients twoFactorCode:(NSString *)twoFactorCode completion:(void (^)(NSString *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncAdminWithRestFallbackRpc:@"admin:exec"
                                             params:@{@"command": command ?: @"", @"clients": clients ?: @[]}
                                           restPath:@"/api/admin/task/exec"
                                      twoFactorCode:twoFactorCode
                                         restUnwrap:YES
                                              error:&err];
        NSDictionary *d = KMSafeDict(res);
        NSString *tid = d ? KMSafeStringOrEmpty(d[@"task_id"]) : @"";
        [self dispatchMain:^{ if (completion) completion(tid, err); }];
    });
}

- (void)adminListOfflineNotifications:(void (^)(NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:listOfflineNotifications" params:nil twoFactorCode:nil error:&err];
        if (err && !KMErrorIsAuthFailure(err) && KMErrorKindFromError(err) != KMErrorKindNetwork) {
            err = nil;
            res = [self syncRestMethod:@"GET" path:@"/api/admin/notification/offline" query:nil body:nil twoFactorCode:nil unwrapStandard:YES error:&err];
        }
        if (err) {
            [self dispatchMain:^{ if (completion) completion(nil, err); }];
            return;
        }
        NSMutableArray *out = [NSMutableArray array];
        for (id item in KMSafeArray(res) ?: @[]) {
            NSDictionary *d = KMSafeDict(item);
            if (d) [out addObject:[KMOfflineNotificationRule fromJSON:d]];
        }
        [self dispatchMain:^{ if (completion) completion(out, nil); }];
    });
}

- (void)adminSaveOfflineNotification:(KMOfflineNotificationRule *)rule completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:editOfflineNotification"
                                    params:@[[rule toJSON]]
                                  restPath:@"/api/admin/notification/offline/edit"
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminToggleOfflineNotifications:(NSArray *)uuids enable:(BOOL)enable completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:(enable ? @"admin:enableOfflineNotification" : @"admin:disableOfflineNotification")
                                    params:(uuids ?: @[])
                                  restPath:(enable ? @"/api/admin/notification/offline/enable" : @"/api/admin/notification/offline/disable")
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminTestSendMessage:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:testSendMessage"
                                    params:@{}
                                  restPath:@"/api/admin/test/sendMessage"
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminGetLogsPage:(NSInteger)page limit:(NSInteger)limit msgType:(NSString *)msgType query:(NSString *)query completion:(void (^)(NSArray *, NSInteger, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSMutableDictionary *params = [NSMutableDictionary dictionaryWithDictionary:@{
            @"limit": [NSString stringWithFormat:@"%ld", (long)limit],
            @"page": [NSString stringWithFormat:@"%ld", (long)page]
        }];
        if (msgType.length > 0) params[@"msg_type"] = msgType;
        NSString *q = KMTrim(query);
        if (q.length > 0) params[@"q"] = q;

        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:getLogs" params:params twoFactorCode:nil error:&err];
        if (err && !KMErrorIsAuthFailure(err) && KMErrorKindFromError(err) != KMErrorKindNetwork) {
            err = nil;
            res = [self syncRestMethod:@"GET" path:@"/api/admin/logs" query:params body:nil twoFactorCode:nil unwrapStandard:YES error:&err];
        }
        if (err) {
            [self dispatchMain:^{ if (completion) completion(nil, 0, err); }];
            return;
        }
        NSDictionary *d = KMSafeDict(res);
        NSMutableArray *list = [NSMutableArray array];
        for (id item in KMSafeArray(d[@"logs"]) ?: @[]) {
            NSDictionary *m = KMSafeDict(item);
            if (m) [list addObject:[KMAuditLogEntry fromJSON:m]];
        }
        NSInteger total = d ? KMSafeInt(d[@"total"], (NSInteger)list.count) : 0;
        [self dispatchMain:^{ if (completion) completion(list, total, nil); }];
    });
}

- (void)adminGetSessions:(void (^)(NSString *, NSArray *, NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        id res = [self syncRpcCall:@"admin:getSessions" params:nil twoFactorCode:nil error:&err];
        if (err && !KMErrorIsAuthFailure(err) && KMErrorKindFromError(err) != KMErrorKindNetwork) {
            err = nil;
            res = [self syncRestMethod:@"GET" path:@"/api/admin/session/get" query:nil body:nil twoFactorCode:nil unwrapStandard:NO error:&err];
        }
        if (err) {
            [self dispatchMain:^{ if (completion) completion(@"", nil, err); }];
            return;
        }
        NSDictionary *d = KMSafeDict(res);
        NSMutableArray *out = [NSMutableArray array];
        for (id item in KMSafeArray(d[@"data"]) ?: @[]) {
            NSDictionary *m = KMSafeDict(item);
            if (m) [out addObject:[KMAdminSession fromJSON:m]];
        }
        NSString *cur = d ? KMSafeStringOrEmpty(d[@"current"]) : @"";
        [self dispatchMain:^{ if (completion) completion(cur, out, nil); }];
    });
}

- (void)adminDeleteSession:(NSString *)session completion:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:deleteSession"
                                    params:@{@"session": session ?: @""}
                                  restPath:@"/api/admin/session/remove"
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (void)adminDeleteAllSessions:(void (^)(NSError *))completion {
    dispatch_async(_workQueue, ^{
        NSError *err = nil;
        [self syncAdminWithRestFallbackRpc:@"admin:deleteAllSessions"
                                    params:@{}
                                  restPath:@"/api/admin/session/remove/all"
                             twoFactorCode:nil
                                restUnwrap:YES
                                     error:&err];
        [self dispatchMain:^{ if (completion) completion(err); }];
    });
}

- (NSString *)buildAgentInstallCommandForToken:(NSString *)token {
    return [NSString stringWithFormat:
            @"curl -fsSL https://raw.githubusercontent.com/komari-monitor/komari-agent/refs/heads/main/install.sh -o install.sh && chmod +x install.sh && sudo ./install.sh -e %@ -t %@",
            [self baseUrl], token ?: @""];
}

@end
