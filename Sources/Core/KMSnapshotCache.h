#import <Foundation/Foundation.h>
#import "KMKomariModels.h"

@interface KMCachedSnapshot : NSObject
@property (nonatomic, assign) NSTimeInterval savedAt;
@property (nonatomic, strong) NSArray *nodes;       // KMNodeInfo*
@property (nonatomic, strong) NSDictionary *statuses; // NSString* -> KMNodeStatus*
@property (nonatomic, strong) KMPublicSiteInfo *publicInfo;
@property (nonatomic, copy) NSString *serverVersion;
@end

@interface KMSnapshotCache : NSObject

+ (instancetype)sharedCache;

- (void)saveSnapshotForServer:(NSString *)serverId
                        nodes:(NSArray *)nodes
                     statuses:(NSDictionary *)statuses
                   publicInfo:(KMPublicSiteInfo *)publicInfo
                serverVersion:(NSString *)serverVersion;
- (KMCachedSnapshot *)loadSnapshotForServer:(NSString *)serverId;
- (void)clearSnapshotForServer:(NSString *)serverId;
- (void)clearAllSnapshots;

- (void)saveFxRates:(NSDictionary *)usdBaseRates;
- (NSDictionary *)loadFxRatesWithMaxAge:(NSTimeInterval)maxAge;

- (void)saveIpGeo:(NSDictionary *)record forIp:(NSString *)ip;
- (NSDictionary *)loadIpGeoForIp:(NSString *)ip;
- (NSInteger)clearIpGeoCache;

@end
