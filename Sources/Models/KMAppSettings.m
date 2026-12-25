#import "KMAppSettings.h"
#import "KMCompat.h"

@implementation KMAppSettings

- (instancetype)init {
    self = [super init];
    if (self) {
        _skin = KMSkinClassicSilver;
        _dockAlwaysOn = NO;
        _refreshSeconds = 3;
        _compactCards = NO;
        _displayCurrency = @"CNY";
        _expiryWarningDays = 14;
        _enableIpGeoLookup = YES;
        _alertsEnabled = YES;
        _alertOnOffline = YES;
        _alertOnExpiry = YES;
        _alertCpuThreshold = 90;
        _alertRamThreshold = 90;
        _alertTrafficThreshold = 85;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    KMAppSettings *s = [[[self class] allocWithZone:zone] init];
    s.skin = self.skin;
    s.dockAlwaysOn = self.dockAlwaysOn;
    s.refreshSeconds = self.refreshSeconds;
    s.compactCards = self.compactCards;
    s.displayCurrency = self.displayCurrency;
    s.expiryWarningDays = self.expiryWarningDays;
    s.enableIpGeoLookup = self.enableIpGeoLookup;
    s.alertsEnabled = self.alertsEnabled;
    s.alertOnOffline = self.alertOnOffline;
    s.alertOnExpiry = self.alertOnExpiry;
    s.alertCpuThreshold = self.alertCpuThreshold;
    s.alertRamThreshold = self.alertRamThreshold;
    s.alertTrafficThreshold = self.alertTrafficThreshold;
    return s;
}

+ (NSString *)displayNameForSkin:(KMSkinType)skin {
    switch (skin) {
        case KMSkinEmeraldLinen: return @"翡翠机房";
        case KMSkinDarkRack: return @"深邃机架（底座暗色）";
        case KMSkinClassicSilver:
        default: return @"经典拉丝银蓝";
    }
}

- (NSDictionary *)toJSON {
    return @{
        @"skin": @(self.skin),
        @"dockAlwaysOn": @(self.dockAlwaysOn),
        @"refreshSeconds": @(self.refreshSeconds),
        @"compactCards": @(self.compactCards),
        @"displayCurrency": self.displayCurrency ?: @"CNY",
        @"expiryWarningDays": @(self.expiryWarningDays),
        @"enableIpGeoLookup": @(self.enableIpGeoLookup),
        @"alertsEnabled": @(self.alertsEnabled),
        @"alertOnOffline": @(self.alertOnOffline),
        @"alertOnExpiry": @(self.alertOnExpiry),
        @"alertCpuThreshold": @(self.alertCpuThreshold),
        @"alertRamThreshold": @(self.alertRamThreshold),
        @"alertTrafficThreshold": @(self.alertTrafficThreshold)
    };
}

+ (instancetype)fromJSON:(NSDictionary *)json {
    KMAppSettings *s = [[KMAppSettings alloc] init];
    if (![json isKindOfClass:[NSDictionary class]]) return s;
    NSInteger sk = KMSafeInt(json[@"skin"], 0);
    if (sk >= 0 && sk <= 2) s.skin = (KMSkinType)sk;
    s.dockAlwaysOn = KMSafeBool(json[@"dockAlwaysOn"], NO);
    NSInteger rs = KMSafeInt(json[@"refreshSeconds"], 3);
    s.refreshSeconds = MAX(1, MIN(60, rs));
    s.compactCards = KMSafeBool(json[@"compactCards"], NO);
    NSString *cur = KMSafeStringOrEmpty(json[@"displayCurrency"]);
    s.displayCurrency = cur.length > 0 ? cur : @"CNY";
    NSInteger ew = KMSafeInt(json[@"expiryWarningDays"], 14);
    s.expiryWarningDays = MAX(1, MIN(90, ew));
    s.enableIpGeoLookup = KMSafeBool(json[@"enableIpGeoLookup"], YES);
    s.alertsEnabled = KMSafeBool(json[@"alertsEnabled"], YES);
    s.alertOnOffline = KMSafeBool(json[@"alertOnOffline"], YES);
    s.alertOnExpiry = KMSafeBool(json[@"alertOnExpiry"], YES);
    s.alertCpuThreshold = MAX(50, MIN(100, KMSafeInt(json[@"alertCpuThreshold"], 90)));
    s.alertRamThreshold = MAX(50, MIN(100, KMSafeInt(json[@"alertRamThreshold"], 90)));
    s.alertTrafficThreshold = MAX(50, MIN(100, KMSafeInt(json[@"alertTrafficThreshold"], 85)));
    return s;
}

@end
