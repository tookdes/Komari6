#import <Foundation/Foundation.h>

@interface KMPublicSiteInfo : NSObject
@property (nonatomic, copy) NSString *sitename;
@property (nonatomic, copy) NSString *siteDescription;
@property (nonatomic, assign) BOOL privateSite;
@property (nonatomic, copy) NSString *theme;
@property (nonatomic, assign) BOOL oauthEnabled;
@property (nonatomic, assign) BOOL disablePasswordLogin;
+ (instancetype)fromJSON:(NSDictionary *)json;
- (NSDictionary *)toJSON;
@end

@interface KMUserMe : NSObject
@property (nonatomic, copy) NSString *username;
@property (nonatomic, assign) BOOL loggedIn;
@property (nonatomic, copy) NSString *uuid;
@property (nonatomic, assign) BOOL twoFaEnabled;
@property (nonatomic, copy) NSString *ssoType;
@property (nonatomic, copy) NSString *ssoId;
@property (nonatomic, readonly) BOOL isAdmin;
@property (nonatomic, readonly) BOOL isApiKey;
+ (instancetype)guestUser;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMServerVersion : NSObject
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *gitHash;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMNodeInfo : NSObject
@property (nonatomic, copy) NSString *uuid;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *cpuName;
@property (nonatomic, copy) NSString *virtualization;
@property (nonatomic, copy) NSString *arch;
@property (nonatomic, assign) NSInteger cpuCores;
@property (nonatomic, assign) NSInteger cpuPhysicalCores;
@property (nonatomic, copy) NSString *os;
@property (nonatomic, copy) NSString *kernelVersion;
@property (nonatomic, copy) NSString *gpuName;
@property (nonatomic, copy) NSString *ipv4;
@property (nonatomic, copy) NSString *ipv6;
@property (nonatomic, copy) NSString *region;
@property (nonatomic, copy) NSString *remark;
@property (nonatomic, copy) NSString *publicRemark;
@property (nonatomic, assign) int64_t memTotal;
@property (nonatomic, assign) int64_t swapTotal;
@property (nonatomic, assign) int64_t diskTotal;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, assign) NSInteger weight;
@property (nonatomic, assign) double price;
@property (nonatomic, assign) NSInteger billingCycle;
@property (nonatomic, assign) BOOL autoRenewal;
@property (nonatomic, copy) NSString *currency;
@property (nonatomic, assign) NSTimeInterval expiredAt;
@property (nonatomic, copy) NSString *group;
@property (nonatomic, copy) NSString *tags;
@property (nonatomic, assign) BOOL hidden;
@property (nonatomic, assign) int64_t trafficLimit;
@property (nonatomic, copy) NSString *trafficLimitType;
@property (nonatomic, copy) NSString *token;

@property (nonatomic, readonly) NSString *regionCode;
@property (nonatomic, readonly) NSArray *tagList;
@property (nonatomic, readonly) double monthlyCost;

+ (instancetype)fromJSON:(NSDictionary *)json fallbackUuid:(NSString *)fallbackUuid;
- (NSDictionary *)toJSON;
@end

@interface KMPingStat : NSObject
@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) NSInteger latest;
@property (nonatomic, assign) NSInteger avg;
@property (nonatomic, assign) double tail;
@property (nonatomic, assign) double loss;
@property (nonatomic, assign) NSInteger minVal;
@property (nonatomic, assign) NSInteger maxVal;
+ (instancetype)fromJSON:(NSDictionary *)json key:(NSString *)key;
- (NSDictionary *)toJSON;
@end

@interface KMNodeStatus : NSObject
@property (nonatomic, copy) NSString *uuid;
@property (nonatomic, assign) NSTimeInterval time;
@property (nonatomic, assign) double cpu;
@property (nonatomic, assign) double gpu;
@property (nonatomic, assign) int64_t ram;
@property (nonatomic, assign) int64_t ramTotal;
@property (nonatomic, assign) int64_t swap;
@property (nonatomic, assign) int64_t swapTotal;
@property (nonatomic, assign) double load1;
@property (nonatomic, assign) double load5;
@property (nonatomic, assign) double load15;
@property (nonatomic, assign) double temp;
@property (nonatomic, assign) int64_t disk;
@property (nonatomic, assign) int64_t diskTotal;
@property (nonatomic, assign) int64_t netIn;
@property (nonatomic, assign) int64_t netOut;
@property (nonatomic, assign) int64_t netTotalUp;
@property (nonatomic, assign) int64_t netTotalDown;
@property (nonatomic, copy) NSString *trafficCycleMode;
@property (nonatomic, assign) NSTimeInterval trafficCycleStart;
@property (nonatomic, assign) NSTimeInterval trafficCycleEnd;
@property (nonatomic, assign) BOOL trafficCalibrated;
@property (nonatomic, assign) NSInteger processCount;
@property (nonatomic, assign) NSInteger connections;
@property (nonatomic, assign) NSInteger connectionsUdp;
@property (nonatomic, assign) BOOL online;
@property (nonatomic, assign) int64_t uptime;
@property (nonatomic, strong) NSDictionary *ping; // NSString* -> KMPingStat*

- (double)ramPercentWithFallback:(int64_t)fallbackTotal;
- (double)diskPercentWithFallback:(int64_t)fallbackTotal;
- (double)avgPingLatency;
- (double)avgPingLoss;

+ (instancetype)fromRpcJSON:(NSDictionary *)json uuid:(NSString *)uuid;
+ (instancetype)fromWsReportJSON:(NSDictionary *)json uuid:(NSString *)uuid online:(BOOL)online preservePing:(NSDictionary *)preservePing;
- (NSDictionary *)toJSON;
@end

@interface KMLoadRecord : NSObject
@property (nonatomic, copy) NSString *client;
@property (nonatomic, assign) NSTimeInterval time;
@property (nonatomic, assign) double cpu;
@property (nonatomic, assign) double gpu;
@property (nonatomic, assign) int64_t ram;
@property (nonatomic, assign) int64_t ramTotal;
@property (nonatomic, assign) int64_t swap;
@property (nonatomic, assign) int64_t swapTotal;
@property (nonatomic, assign) double load;
@property (nonatomic, assign) double temp;
@property (nonatomic, assign) int64_t disk;
@property (nonatomic, assign) int64_t diskTotal;
@property (nonatomic, assign) int64_t netIn;
@property (nonatomic, assign) int64_t netOut;
@property (nonatomic, assign) int64_t netTotalUp;
@property (nonatomic, assign) int64_t netTotalDown;
@property (nonatomic, assign) NSInteger processCount;
@property (nonatomic, assign) NSInteger connections;
@property (nonatomic, assign) NSInteger connectionsUdp;
@property (nonatomic, readonly) NSInteger connectionsTcp;
+ (instancetype)fromJSON:(NSDictionary *)json clientId:(NSString *)clientId;
@end

@interface KMPingRecord : NSObject
@property (nonatomic, assign) NSInteger taskId;
@property (nonatomic, assign) NSTimeInterval time;
@property (nonatomic, assign) NSInteger value; // < 0 means loss
@property (nonatomic, copy) NSString *client;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMPingTaskSummary : NSObject
@property (nonatomic, assign) NSInteger taskId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *type;
@property (nonatomic, assign) NSInteger interval;
@property (nonatomic, assign) BOOL defaultOn;
@property (nonatomic, assign) double loss;
@property (nonatomic, assign) NSInteger minVal;
@property (nonatomic, assign) NSInteger maxVal;
@property (nonatomic, assign) NSInteger avg;
@property (nonatomic, assign) NSInteger latest;
@property (nonatomic, assign) NSInteger total;
@property (nonatomic, assign) NSInteger p50;
@property (nonatomic, assign) NSInteger p99;
@property (nonatomic, assign) double p99P50Ratio;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMPingRecordsResponse : NSObject
@property (nonatomic, strong) NSArray *records; // KMPingRecord*
@property (nonatomic, strong) NSArray *tasks;   // KMPingTaskSummary*
@property (nonatomic, assign) NSTimeInterval fromTs;
@property (nonatomic, assign) NSTimeInterval toTs;
@end

@interface KMNodeDailyTraffic : NSObject
@property (nonatomic, assign) int64_t upBytes;
@property (nonatomic, assign) int64_t downBytes;
@property (nonatomic, assign) int64_t peakUpSpeed;
@property (nonatomic, assign) int64_t peakDownSpeed;
@property (nonatomic, assign) NSTimeInterval peakUpAt;
@property (nonatomic, assign) NSTimeInterval peakDownAt;
@property (nonatomic, readonly) int64_t totalBytes;
+ (instancetype)fromRecords:(NSArray *)records;
@end

@interface KMNodeBundle : NSObject
@property (nonatomic, strong) KMNodeInfo *info;
@property (nonatomic, strong) KMNodeStatus *status;
@property (nonatomic, readonly) BOOL isOnline;
@property (nonatomic, readonly) double cpu;
@property (nonatomic, readonly) double ramPct;
@property (nonatomic, readonly) double diskPct;
@property (nonatomic, readonly) int64_t usedTraffic;
@property (nonatomic, readonly) double trafficPct;
@property (nonatomic, readonly) NSInteger expiryDays;
@property (nonatomic, readonly) BOOL hasExpiryDate;
+ (instancetype)bundleWithInfo:(KMNodeInfo *)info status:(KMNodeStatus *)status;
@end

// Admin models
@interface KMAdminPingTask : NSObject
@property (nonatomic, assign) NSInteger taskId;
@property (nonatomic, assign) NSInteger weight;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSArray *clients;
@property (nonatomic, assign) BOOL defaultOn;
@property (nonatomic, copy) NSString *type;
@property (nonatomic, copy) NSString *target;
@property (nonatomic, assign) NSInteger interval;
+ (instancetype)fromJSON:(NSDictionary *)json;
- (NSDictionary *)toJSON;
@end

@interface KMAdminClientTraffic : NSObject
@property (nonatomic, copy) NSString *uuid;
@property (nonatomic, copy) NSString *mode;
@property (nonatomic, assign) NSInteger resetDay;
@property (nonatomic, assign) NSInteger intervalDays;
@property (nonatomic, copy) NSString *anchorDate;
@property (nonatomic, copy) NSString *timezone;
@property (nonatomic, assign) NSTimeInterval cycleStartAt;
@property (nonatomic, assign) NSTimeInterval cycleEndAt;
@property (nonatomic, assign) int64_t effectiveUp;
@property (nonatomic, assign) int64_t effectiveDown;
@property (nonatomic, assign) int64_t trafficLimit;
@property (nonatomic, copy) NSString *trafficLimitType;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMExecTaskResult : NSObject
@property (nonatomic, copy) NSString *client;
@property (nonatomic, copy) NSString *result;
@property (nonatomic, strong) NSNumber *exitCode;
@property (nonatomic, assign) NSTimeInterval finishedAt;
@property (nonatomic, assign) NSTimeInterval createdAt;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMExecTask : NSObject
@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, strong) NSArray *clients;
@property (nonatomic, copy) NSString *command;
@property (nonatomic, strong) NSArray *results; // KMExecTaskResult*
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMOfflineNotificationRule : NSObject
@property (nonatomic, copy) NSString *client;
@property (nonatomic, assign) BOOL enable;
@property (nonatomic, assign) NSInteger gracePeriod;
@property (nonatomic, assign) NSTimeInterval lastNotified;
+ (instancetype)fromJSON:(NSDictionary *)json;
- (NSDictionary *)toJSON;
@end

@interface KMAuditLogEntry : NSObject
@property (nonatomic, assign) NSInteger logId;
@property (nonatomic, copy) NSString *ip;
@property (nonatomic, copy) NSString *uuid;
@property (nonatomic, copy) NSString *message;
@property (nonatomic, copy) NSString *msgType;
@property (nonatomic, assign) NSTimeInterval time;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMAdminSession : NSObject
@property (nonatomic, copy) NSString *uuid;
@property (nonatomic, copy) NSString *session;
@property (nonatomic, copy) NSString *userAgent;
@property (nonatomic, copy) NSString *ip;
@property (nonatomic, copy) NSString *loginMethod;
@property (nonatomic, assign) NSTimeInterval latestOnline;
@property (nonatomic, copy) NSString *latestIp;
@property (nonatomic, assign) NSTimeInterval expires;
@property (nonatomic, assign) NSTimeInterval createdAt;
@property (nonatomic, readonly) NSString *maskedToken;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end
