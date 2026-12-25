#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, KMSkinType) {
    KMSkinClassicSilver = 0, // 经典拉丝银蓝
    KMSkinEmeraldLinen = 1,  // 翡翠机房亚麻
    KMSkinDarkRack = 2       // 深邃机架底座
};

@interface KMAppSettings : NSObject <NSCopying>

@property (nonatomic, assign) KMSkinType skin;
@property (nonatomic, assign) BOOL dockAlwaysOn;
@property (nonatomic, assign) NSInteger refreshSeconds;
@property (nonatomic, assign) BOOL compactCards;
@property (nonatomic, copy) NSString *displayCurrency;
@property (nonatomic, assign) NSInteger expiryWarningDays;
@property (nonatomic, assign) BOOL enableIpGeoLookup;

@property (nonatomic, assign) BOOL alertsEnabled;
@property (nonatomic, assign) BOOL alertOnOffline;
@property (nonatomic, assign) BOOL alertOnExpiry;
@property (nonatomic, assign) NSInteger alertCpuThreshold;
@property (nonatomic, assign) NSInteger alertRamThreshold;
@property (nonatomic, assign) NSInteger alertTrafficThreshold;

+ (NSString *)displayNameForSkin:(KMSkinType)skin;

- (NSDictionary *)toJSON;
+ (instancetype)fromJSON:(NSDictionary *)json;

@end
