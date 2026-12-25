#import <Foundation/Foundation.h>

@interface KMFormatters : NSObject

+ (NSString *)formatBytes:(double)bytes decimals:(int)decimals;
+ (NSString *)formatAxisBytes:(double)bytes;
+ (NSString *)formatSpeed:(double)bytesPerSec;
+ (NSString *)formatCompactSpeed:(double)bytesPerSec;
+ (NSString *)formatUptime:(int64_t)seconds;
+ (NSString *)formatLatency:(double)ms decimals:(int)decimals;
+ (NSString *)formatPercent:(double)pct decimals:(int)decimals;

+ (int64_t)computeUsedTrafficUp:(int64_t)up down:(int64_t)down limitType:(NSString *)limitType;
+ (BOOL)hasExpiryDate:(NSTimeInterval)expiredAt;
+ (NSInteger)daysUntilExpiry:(NSTimeInterval)expiredAt hasDate:(BOOL *)outHasDate;
+ (NSString *)formatExpiryLabel:(NSTimeInterval)expiredAt autoRenewal:(BOOL)autoRenewal;

+ (NSString *)normalizeRegionCode:(NSString *)raw;
+ (NSString *)normalizeCurrencyCode:(NSString *)raw;
+ (NSString *)currencySymbol:(NSString *)code;
+ (NSString *)greetingForHour:(NSInteger)hour;
+ (NSString *)bandwidthRatingLabel:(double)totalBytesPerSec;
+ (double)computeStabilityScoreWithOnlineRatio:(double)onlineRatio
                                    avgLossPct:(double)avgLossPct
                                     avgCpuPct:(double)avgCpuPct
                                       avgTail:(double)avgTail;
+ (NSString *)shortOsName:(NSString *)os;
+ (NSString *)osMicroTag:(NSString *)os;

@end
