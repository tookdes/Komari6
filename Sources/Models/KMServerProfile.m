#import "KMServerProfile.h"
#import "KMCompat.h"

@implementation KMServerProfile

- (instancetype)init {
    self = [super init];
    if (self) {
        _serverId = KMRandomUUID();
        _name = @"Komari";
        _baseUrl = @"";
        _authMode = KMAuthModeGuest;
        _transportMode = KMTransportModeAuto;
        _createdAt = [[NSDate date] timeIntervalSince1970];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    KMServerProfile *p = [[[self class] allocWithZone:zone] init];
    p.serverId = self.serverId;
    p.name = self.name;
    p.baseUrl = self.baseUrl;
    p.authMode = self.authMode;
    p.username = self.username;
    p.transportMode = self.transportMode;
    p.allowInsecureTLS = self.allowInsecureTLS;
    p.lastServerVersion = self.lastServerVersion;
    p.siteTitle = self.siteTitle;
    p.isPrivateSite = self.isPrivateSite;
    p.createdAt = self.createdAt;
    return p;
}

- (NSString *)displayTitle {
    NSString *t = KMTrim(self.siteTitle);
    return t.length > 0 ? t : (self.name.length > 0 ? self.name : @"Komari");
}

- (NSString *)hostLabel {
    return KMHostLabelFromUrl(self.baseUrl);
}

- (NSString *)authBadgeLabel {
    switch (self.authMode) {
        case KMAuthModeApiKey: return @"API Key";
        case KMAuthModePassword: return @"Admin";
        case KMAuthModeGuest:
        default: return @"Guest";
    }
}

+ (NSString *)labelForAuthMode:(KMAuthMode)mode {
    switch (mode) {
        case KMAuthModePassword: return @"账密 + 2FA";
        case KMAuthModeApiKey: return @"API Key（推荐）";
        case KMAuthModeGuest:
        default: return @"访客免登";
    }
}

+ (NSString *)labelForTransportMode:(KMTransportMode)mode {
    switch (mode) {
        case KMTransportModeRpc2Polling: return @"JSON-RPC 2.0 轮询";
        case KMTransportModeWebSocket: return @"WebSocket 实时流";
        case KMTransportModeAuto:
        default: return @"自动（RPC2 / WS 兼容）";
    }
}

- (NSDictionary *)toJSON {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"id"] = self.serverId ?: @"";
    d[@"name"] = self.name ?: @"Komari";
    d[@"baseUrl"] = self.baseUrl ?: @"";
    d[@"authMode"] = self.authMode == KMAuthModePassword ? @"password" : (self.authMode == KMAuthModeApiKey ? @"apiKey" : @"guest");
    if (self.username.length > 0) d[@"username"] = self.username;
    d[@"transportMode"] = self.transportMode == KMTransportModeRpc2Polling ? @"rpc2Polling" : (self.transportMode == KMTransportModeWebSocket ? @"webSocket" : @"auto");
    d[@"allowInsecureTLS"] = @(self.allowInsecureTLS);
    if (self.lastServerVersion.length > 0) d[@"lastServerVersion"] = self.lastServerVersion;
    if (self.siteTitle.length > 0) d[@"siteTitle"] = self.siteTitle;
    d[@"isPrivateSite"] = @(self.isPrivateSite);
    d[@"createdAt"] = KMFormatRFC3339UTC(self.createdAt);
    return d;
}

+ (instancetype)fromJSON:(NSDictionary *)json {
    KMServerProfile *p = [[KMServerProfile alloc] init];
    if (![json isKindOfClass:[NSDictionary class]]) return p;
    NSString *sid = KMSafeStringOrEmpty(json[@"id"]);
    if (sid.length > 0) p.serverId = sid;
    p.name = KMSafeStringOrEmpty(json[@"name"]);
    if (p.name.length == 0) p.name = @"Komari";
    p.baseUrl = KMNormalizeBaseUrl(KMSafeStringOrEmpty(json[@"baseUrl"]));

    NSString *am = [KMSafeStringOrEmpty(json[@"authMode"]) lowercaseString];
    if ([am isEqualToString:@"password"]) p.authMode = KMAuthModePassword;
    else if ([am isEqualToString:@"apikey"] || [am isEqualToString:@"api_key"]) p.authMode = KMAuthModeApiKey;
    else p.authMode = KMAuthModeGuest;

    p.username = KMSafeString(json[@"username"]);

    NSString *tm = [KMSafeStringOrEmpty(json[@"transportMode"]) lowercaseString];
    if ([tm isEqualToString:@"rpc2polling"]) p.transportMode = KMTransportModeRpc2Polling;
    else if ([tm isEqualToString:@"websocket"]) p.transportMode = KMTransportModeWebSocket;
    else p.transportMode = KMTransportModeAuto;

    p.allowInsecureTLS = KMSafeBool(json[@"allowInsecureTLS"], NO);
    p.lastServerVersion = KMSafeString(json[@"lastServerVersion"]);
    p.siteTitle = KMSafeString(json[@"siteTitle"]);
    p.isPrivateSite = KMSafeBool(json[@"isPrivateSite"], NO);
    NSTimeInterval ts = KMParseDateTimestamp(json[@"createdAt"]);
    if (ts > 0) p.createdAt = ts;
    return p;
}

@end
