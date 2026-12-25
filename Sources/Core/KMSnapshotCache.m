#import "KMSnapshotCache.h"
#import "KMCompat.h"

@implementation KMCachedSnapshot
@end

@interface KMSnapshotCache () {
    dispatch_queue_t _ioQueue;
}
@end

@implementation KMSnapshotCache

+ (instancetype)sharedCache {
    static KMSnapshotCache *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[KMSnapshotCache alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _ioQueue = dispatch_queue_create("com.komari.monitor6.cache", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (NSString *)snapshotsDir {
    NSString *dir = [KMCachesDir() stringByAppendingPathComponent:@"snapshots"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)geoDir {
    NSString *dir = [KMCachesDir() stringByAppendingPathComponent:@"ipgeo"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)safeFileToken:(NSString *)raw {
    NSMutableString *out = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar ch = [raw characterAtIndex:i];
        if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') || ch == '_' || ch == '-') {
            [out appendFormat:@"%C", ch];
        } else {
            [out appendString:@"_"];
        }
    }
    return out.length > 0 ? out : @"default";
}

- (NSString *)snapshotPathForServer:(NSString *)serverId {
    return [[self snapshotsDir] stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%@.json", [self safeFileToken:serverId]]];
}

- (void)saveSnapshotForServer:(NSString *)serverId
                        nodes:(NSArray *)nodes
                     statuses:(NSDictionary *)statuses
                   publicInfo:(KMPublicSiteInfo *)publicInfo
                serverVersion:(NSString *)serverVersion {
    if (serverId.length == 0) return;
    NSMutableArray *nodeJSONs = [NSMutableArray arrayWithCapacity:nodes.count];
    for (KMNodeInfo *n in nodes) [nodeJSONs addObject:[n toJSON]];
    NSMutableDictionary *statusJSONs = [NSMutableDictionary dictionaryWithCapacity:statuses.count];
    for (NSString *k in statuses) {
        KMNodeStatus *st = statuses[k];
        statusJSONs[k] = [st toJSON];
    }
    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:@{
        @"savedAt": KMFormatRFC3339UTC([[NSDate date] timeIntervalSince1970]),
        @"nodes": nodeJSONs,
        @"statuses": statusJSONs
    }];
    if (publicInfo) payload[@"publicInfo"] = [publicInfo toJSON];
    if (serverVersion.length > 0) payload[@"serverVersion"] = serverVersion;

    NSData *bytes = KMEncodeJSONObject(payload);
    if (!bytes) return;
    NSString *path = [self snapshotPathForServer:serverId];
    dispatch_async(_ioQueue, ^{
        [bytes writeToFile:path atomically:YES];
    });
}

- (KMCachedSnapshot *)loadSnapshotForServer:(NSString *)serverId {
    if (serverId.length == 0) return nil;
    NSString *path = [self snapshotPathForServer:serverId];
    __block NSData *raw = nil;
    dispatch_sync(_ioQueue, ^{
        raw = [NSData dataWithContentsOfFile:path];
    });
    NSDictionary *map = KMSafeDict(KMDecodeJSONData(raw));
    if (!map) return nil;

    KMCachedSnapshot *snap = [[KMCachedSnapshot alloc] init];
    NSTimeInterval ts = KMParseDateTimestamp(map[@"savedAt"]);
    snap.savedAt = ts > 0 ? ts : [[NSDate date] timeIntervalSince1970];

    NSMutableArray *nodes = [NSMutableArray array];
    for (id item in KMSafeArray(map[@"nodes"]) ?: @[]) {
        NSDictionary *nd = KMSafeDict(item);
        if (nd) [nodes addObject:[KMNodeInfo fromJSON:nd fallbackUuid:nil]];
    }
    snap.nodes = nodes;

    NSMutableDictionary *statuses = [NSMutableDictionary dictionary];
    NSDictionary *rawSt = KMSafeDict(map[@"statuses"]);
    for (id key in rawSt) {
        NSDictionary *sd = KMSafeDict(rawSt[key]);
        if (sd) {
            NSString *ks = KMSafeStringOrEmpty(key);
            statuses[ks] = [KMNodeStatus fromRpcJSON:sd uuid:ks];
        }
    }
    snap.statuses = statuses;

    NSDictionary *pub = KMSafeDict(map[@"publicInfo"]);
    if (pub) snap.publicInfo = [KMPublicSiteInfo fromJSON:pub];
    snap.serverVersion = KMSafeString(map[@"serverVersion"]);
    return snap;
}

- (void)clearSnapshotForServer:(NSString *)serverId {
    if (serverId.length == 0) return;
    NSString *path = [self snapshotPathForServer:serverId];
    dispatch_async(_ioQueue, ^{
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    });
}

- (void)clearAllSnapshots {
    NSString *dir = [self snapshotsDir];
    dispatch_async(_ioQueue, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil]) {
            [fm removeItemAtPath:[dir stringByAppendingPathComponent:f] error:nil];
        }
    });
}

- (void)saveFxRates:(NSDictionary *)usdBaseRates {
    if (!usdBaseRates) return;
    NSData *bytes = KMEncodeJSONObject(@{
        @"at": @([[NSDate date] timeIntervalSince1970]),
        @"rates": usdBaseRates
    });
    if (!bytes) return;
    NSString *path = [KMCachesDir() stringByAppendingPathComponent:@"fx_rates.json"];
    dispatch_async(_ioQueue, ^{
        [bytes writeToFile:path atomically:YES];
    });
}

- (NSDictionary *)loadFxRatesWithMaxAge:(NSTimeInterval)maxAge {
    NSString *path = [KMCachesDir() stringByAppendingPathComponent:@"fx_rates.json"];
    __block NSData *raw = nil;
    dispatch_sync(_ioQueue, ^{
        raw = [NSData dataWithContentsOfFile:path];
    });
    NSDictionary *map = KMSafeDict(KMDecodeJSONData(raw));
    if (!map) return nil;
    double at = KMSafeDouble(map[@"at"], 0.0);
    double age = [[NSDate date] timeIntervalSince1970] - at;
    if (age < 0 || age > maxAge) return nil;
    return KMSafeDict(map[@"rates"]);
}

- (void)saveIpGeo:(NSDictionary *)record forIp:(NSString *)ip {
    if (!record || ip.length == 0) return;
    NSData *bytes = KMEncodeJSONObject(record);
    if (!bytes) return;
    NSString *path = [[self geoDir] stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"%@.json", [self safeFileToken:ip]]];
    dispatch_async(_ioQueue, ^{
        [bytes writeToFile:path atomically:YES];
    });
}

- (NSDictionary *)loadIpGeoForIp:(NSString *)ip {
    if (ip.length == 0) return nil;
    NSString *path = [[self geoDir] stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"%@.json", [self safeFileToken:ip]]];
    __block NSData *raw = nil;
    dispatch_sync(_ioQueue, ^{
        raw = [NSData dataWithContentsOfFile:path];
    });
    return KMSafeDict(KMDecodeJSONData(raw));
}

- (NSInteger)clearIpGeoCache {
    NSString *dir = [self geoDir];
    __block NSInteger count = 0;
    dispatch_sync(_ioQueue, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil]) {
            if ([fm removeItemAtPath:[dir stringByAppendingPathComponent:f] error:nil]) count++;
        }
    });
    return count;
}

@end
