#import <Foundation/Foundation.h>
#import "KMServerProfile.h"
#import "KMAppSettings.h"
#import "KMKomariModels.h"
#import "KMRpcClient.h"
#import "KMRealtimeStream.h"

FOUNDATION_EXTERN NSString *const KMClusterStateDidChangeNotification;
FOUNDATION_EXTERN NSString *const KMSettingsDidChangeNotification;
FOUNDATION_EXTERN NSString *const KMServersDidChangeNotification;

typedef NS_ENUM(NSInteger, KMNodeSortField) {
    KMNodeSortWeight = 0,
    KMNodeSortName,
    KMNodeSortCpu,
    KMNodeSortRam,
    KMNodeSortSpeed,
    KMNodeSortTraffic,
    KMNodeSortLatency,
    KMNodeSortExpiry
};

typedef NS_ENUM(NSInteger, KMOnlineFilter) {
    KMOnlineFilterAll = 0,
    KMOnlineFilterOnline,
    KMOnlineFilterOffline
};

@interface KMClusterStore : NSObject

+ (instancetype)sharedStore;

// Settings
@property (nonatomic, strong, readonly) KMAppSettings *settings;
- (void)updateSettings:(void (^)(KMAppSettings *s))transform;

// Server profiles
@property (nonatomic, strong, readonly) NSArray *servers;
@property (nonatomic, copy, readonly) NSString *activeServerId;
@property (nonatomic, readonly) KMServerProfile *activeServer;
@property (nonatomic, readonly) KMRpcClient *activeClient;

- (KMServerProfile *)addServerWithName:(NSString *)name
                               baseUrl:(NSString *)baseUrl
                              authMode:(KMAuthMode)authMode
                              username:(NSString *)username
                         transportMode:(KMTransportMode)transportMode
                      allowInsecureTLS:(BOOL)allowInsecureTLS
                                apiKey:(NSString *)apiKey
                              activate:(BOOL)activate;
- (KMServerProfile *)addServerProfile:(KMServerProfile *)profile
                               apiKey:(NSString *)apiKey
                         sessionToken:(NSString *)sessionToken
                             activate:(BOOL)activate;
- (void)updateServer:(KMServerProfile *)updated newApiKey:(NSString *)newApiKey clearSecrets:(BOOL)clearSecrets;
- (void)selectServer:(NSString *)serverId;
- (void)deleteServer:(NSString *)serverId;

// Active Cluster Telemetry
@property (nonatomic, strong, readonly) KMPublicSiteInfo *publicInfo;
@property (nonatomic, strong, readonly) KMUserMe *me;
@property (nonatomic, strong, readonly) KMServerVersion *serverVersion;
@property (nonatomic, strong, readonly) NSArray *nodes;         // KMNodeInfo*
@property (nonatomic, strong, readonly) NSDictionary *statuses; // uuid -> KMNodeStatus*
@property (nonatomic, strong, readonly) NSDictionary *todayTraffic; // uuid -> KMNodeDailyTraffic*
@property (nonatomic, strong, readonly) NSArray *netUpHistory;  // NSNumber* (double)
@property (nonatomic, strong, readonly) NSArray *netDownHistory;
@property (nonatomic, assign, readonly) KMActiveTransport transport;
@property (nonatomic, assign, readonly) BOOL isInitialLoading;
@property (nonatomic, assign, readonly) BOOL isFromCache;
@property (nonatomic, assign, readonly) BOOL needsAuth;
@property (nonatomic, copy, readonly) NSString *errorMessage;
@property (nonatomic, assign, readonly) NSTimeInterval lastUpdatedAt;

// Computed Aggregates
@property (nonatomic, readonly) NSArray *bundles; // KMNodeBundle*
@property (nonatomic, readonly) NSInteger totalCount;
@property (nonatomic, readonly) NSInteger onlineCount;
@property (nonatomic, readonly) NSInteger offlineCount;
@property (nonatomic, readonly) double onlineRatio;
@property (nonatomic, readonly) double avgCpu;
@property (nonatomic, readonly) int64_t totalNetIn;
@property (nonatomic, readonly) int64_t totalNetOut;
@property (nonatomic, readonly) int64_t totalTodayUp;
@property (nonatomic, readonly) int64_t totalTodayDown;
@property (nonatomic, readonly) double avgPingLoss;
@property (nonatomic, readonly) double ctLoss;
@property (nonatomic, readonly) double cuLoss;
@property (nonatomic, readonly) double cmLoss;
@property (nonatomic, readonly) NSArray *cpuEqualizerBars; // 6 NSNumber*
@property (nonatomic, readonly) double stabilityScore;
@property (nonatomic, readonly) NSArray *sortedRegions; // array of @{@"code":, @"count":}

- (NSArray *)expiringNodes;
- (NSArray *)bundlesFilteredByRegion:(NSString *)region
                        onlineFilter:(KMOnlineFilter)onlineFilter
                              search:(NSString *)search
                           sortField:(KMNodeSortField)sortField
                           ascending:(BOOL)ascending;
+ (NSString *)labelForSortField:(KMNodeSortField)field;

// Lifecycle
- (void)refreshAll:(BOOL)includeTodayTraffic;
- (void)refreshNodesMetadata;
- (void)setAppForeground:(BOOL)foreground;
- (void)scheduleExpiryLocalNotifications;

@end
