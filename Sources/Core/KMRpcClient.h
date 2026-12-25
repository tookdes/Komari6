#import <Foundation/Foundation.h>
#import "KMServerProfile.h"
#import "KMKomariModels.h"

typedef NS_ENUM(NSInteger, KMErrorKind) {
    KMErrorKindNetwork = 0,
    KMErrorKindUnauthorized,
    KMErrorKindPrivateSite,
    KMErrorKindTwoFactorRequired,
    KMErrorKindTwoFactorInvalid,
    KMErrorKindMethodNotFound,
    KMErrorKindRpcError,
    KMErrorKindServerError,
    KMErrorKindInvalidResponse,
    KMErrorKindRateLimited
};

FOUNDATION_EXTERN NSString *const KMRpcErrorDomain;
FOUNDATION_EXTERN NSString *const KMErrorKindUserInfoKey;
FOUNDATION_EXTERN NSString *const KMErrorHttpStatusUserInfoKey;
FOUNDATION_EXTERN NSString *const KMErrorRetryAfterUserInfoKey;

FOUNDATION_EXTERN KMErrorKind KMErrorKindFromError(NSError *error);
FOUNDATION_EXTERN BOOL KMErrorNeeds2FA(NSError *error);
FOUNDATION_EXTERN BOOL KMErrorIsAuthFailure(NSError *error);
FOUNDATION_EXTERN NSTimeInterval KMErrorRetryAfter(NSError *error);

@interface KMRpcClient : NSObject

@property (nonatomic, strong, readonly) KMServerProfile *profile;
@property (nonatomic, readonly) NSString *baseUrl;

- (instancetype)initWithProfile:(KMServerProfile *)profile;
- (instancetype)initWithProfile:(KMServerProfile *)profile ephemeralSecret:(NSString *)ephemeralSecret;

- (NSDictionary *)buildAuthHeadersWith2FA:(NSString *)twoFactorCode;

// Auth
- (void)loginWithUsername:(NSString *)username
                 password:(NSString *)password
            twoFactorCode:(NSString *)twoFactorCode
               completion:(void (^)(NSString *sessionToken, NSError *error))completion;
- (void)logoutWithCompletion:(void (^)(void))completion;

// Public / Common Monitoring
- (void)getPublicInfo:(void (^)(KMPublicSiteInfo *info, NSError *error))completion;
- (void)getMe:(void (^)(KMUserMe *me, NSError *error))completion;
- (void)getVersion:(void (^)(KMServerVersion *version, NSError *error))completion;
- (void)getNodes:(void (^)(NSArray *nodes, NSError *error))completion;
- (void)getNodesLatestStatus:(NSArray *)uuids completion:(void (^)(NSDictionary *statuses, NSError *error))completion;
- (void)getNodeRecentStatus:(NSString *)uuid completion:(void (^)(NSArray *records, NSError *error))completion;
- (void)getLoadRecordsForUuid:(NSString *)uuid hours:(NSInteger)hours maxCount:(NSInteger)maxCount completion:(void (^)(NSArray *records, NSError *error))completion;
- (void)getTodayTrafficSummaryForUuid:(NSString *)uuid completion:(void (^)(NSDictionary *summaryMap, NSError *error))completion;
- (void)getPingRecordsForUuid:(NSString *)uuid hours:(NSInteger)hours taskId:(NSInteger)taskId maxCount:(NSInteger)maxCount completion:(void (^)(KMPingRecordsResponse *resp, NSError *error))completion;

// Admin: Nodes
- (void)adminListClients:(void (^)(NSArray *nodes, NSError *error))completion;
- (void)adminAddClientWithName:(NSString *)name completion:(void (^)(NSString *uuid, NSString *token, NSError *error))completion;
- (void)adminGetClientToken:(NSString *)uuid completion:(void (^)(NSString *token, NSError *error))completion;
- (void)adminEditClient:(NSString *)uuid fields:(NSDictionary *)fields completion:(void (^)(NSError *error))completion;
- (void)adminRemoveClient:(NSString *)uuid completion:(void (^)(NSError *error))completion;

// Admin: Traffic
- (void)adminGetClientTraffic:(NSString *)uuid completion:(void (^)(KMAdminClientTraffic *traffic, NSError *error))completion;
- (void)adminUpdateTrafficConfigForUuid:(NSString *)uuid
                                   mode:(NSString *)mode
                               resetDay:(NSInteger)resetDay
                           intervalDays:(NSInteger)intervalDays
                               timezone:(NSString *)timezone
                             completion:(void (^)(NSError *error))completion;
- (void)adminCalibrateTrafficForUuid:(NSString *)uuid
                            targetUp:(NSNumber *)targetUp
                          targetDown:(NSNumber *)targetDown
                                note:(NSString *)note
                          completion:(void (^)(NSError *error))completion;
- (void)adminResetTrafficCycleForUuid:(NSString *)uuid note:(NSString *)note completion:(void (^)(NSError *error))completion;

// Admin: Ping Tasks
- (void)adminGetAllPingTasks:(void (^)(NSArray *tasks, NSError *error))completion;
- (void)adminAddPingTaskWithName:(NSString *)name target:(NSString *)target type:(NSString *)type interval:(NSInteger)interval clients:(NSArray *)clients defaultOn:(BOOL)defaultOn completion:(void (^)(NSError *error))completion;
- (void)adminEditPingTask:(KMAdminPingTask *)task completion:(void (^)(NSError *error))completion;
- (void)adminDeletePingTasks:(NSArray *)ids completion:(void (^)(NSError *error))completion;

// Admin: Batch Exec
- (void)adminGetTasks:(void (^)(NSArray *tasks, NSError *error))completion;
- (void)adminExecCommand:(NSString *)command clients:(NSArray *)clients twoFactorCode:(NSString *)twoFactorCode completion:(void (^)(NSString *taskId, NSError *error))completion;

// Admin: Offline Notifications
- (void)adminListOfflineNotifications:(void (^)(NSArray *rules, NSError *error))completion;
- (void)adminSaveOfflineNotification:(KMOfflineNotificationRule *)rule completion:(void (^)(NSError *error))completion;
- (void)adminToggleOfflineNotifications:(NSArray *)uuids enable:(BOOL)enable completion:(void (^)(NSError *error))completion;
- (void)adminTestSendMessage:(void (^)(NSError *error))completion;

// Admin: Audit Logs & Sessions
- (void)adminGetLogsPage:(NSInteger)page limit:(NSInteger)limit msgType:(NSString *)msgType query:(NSString *)query completion:(void (^)(NSArray *logs, NSInteger total, NSError *error))completion;
- (void)adminGetSessions:(void (^)(NSString *currentSession, NSArray *sessions, NSError *error))completion;
- (void)adminDeleteSession:(NSString *)session completion:(void (^)(NSError *error))completion;
- (void)adminDeleteAllSessions:(void (^)(NSError *error))completion;

- (NSString *)buildAgentInstallCommandForToken:(NSString *)token;

@end
