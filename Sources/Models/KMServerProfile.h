#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, KMAuthMode) {
    KMAuthModeGuest = 0,
    KMAuthModePassword = 1,
    KMAuthModeApiKey = 2
};

typedef NS_ENUM(NSInteger, KMTransportMode) {
    KMTransportModeAuto = 0,
    KMTransportModeRpc2Polling = 1,
    KMTransportModeWebSocket = 2
};

@interface KMServerProfile : NSObject <NSCopying>

@property (nonatomic, copy) NSString *serverId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *baseUrl;
@property (nonatomic, assign) KMAuthMode authMode;
@property (nonatomic, copy) NSString *username;
@property (nonatomic, assign) KMTransportMode transportMode;
@property (nonatomic, assign) BOOL allowInsecureTLS;
@property (nonatomic, copy) NSString *lastServerVersion;
@property (nonatomic, copy) NSString *siteTitle;
@property (nonatomic, assign) BOOL isPrivateSite;
@property (nonatomic, assign) NSTimeInterval createdAt;

- (NSString *)displayTitle;
- (NSString *)hostLabel;
- (NSString *)authBadgeLabel;

+ (NSString *)labelForAuthMode:(KMAuthMode)mode;
+ (NSString *)labelForTransportMode:(KMTransportMode)mode;

- (NSDictionary *)toJSON;
+ (instancetype)fromJSON:(NSDictionary *)json;

@end
