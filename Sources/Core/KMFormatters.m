#import "KMFormatters.h"
#import "KMCompat.h"
#include <math.h>

@implementation KMFormatters

+ (NSString *)formatBytes:(double)bytes decimals:(int)decimals {
    if (isnan(bytes) || isinf(bytes)) return @"0 B";
    static NSArray *units = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        units = @[@"B", @"KB", @"MB", @"GB", @"TB", @"PB"];
    });
    BOOL negative = bytes < 0;
    double value = fabs(bytes);
    NSUInteger unitIndex = 0;
    while (value >= 1024.0 && unitIndex < units.count - 1) {
        value /= 1024.0;
        unitIndex++;
    }
    NSString *prefix = negative ? @"-" : @"";
    if (unitIndex == 0) {
        return [NSString stringWithFormat:@"%@%.0f B", prefix, round(value)];
    }
    int digits = (value >= 100.0) ? MIN(1, decimals) : decimals;
    NSString *fmt = [NSString stringWithFormat:@"%%@%%.%df %%@", digits];
    return [NSString stringWithFormat:fmt, prefix, value, units[unitIndex]];
}

+ (NSString *)formatAxisBytes:(double)bytes {
    if (bytes <= 0 || isnan(bytes) || isinf(bytes)) return @"0";
    static NSArray *units = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        units = @[@"B", @"K", @"M", @"G", @"T", @"P"];
    });
    double v = bytes;
    NSUInteger idx = 0;
    while (v >= 1024.0 && idx < units.count - 1) {
        v /= 1024.0;
        idx++;
    }
    if (idx == 0) return [NSString stringWithFormat:@"%.0fB", v];
    if (v >= 100.0) return [NSString stringWithFormat:@"%.0f%@", v, units[idx]];
    return [NSString stringWithFormat:@"%.1f%@", v, units[idx]];
}

+ (NSString *)formatSpeed:(double)bytesPerSec {
    if (bytesPerSec <= 0 || isnan(bytesPerSec) || isinf(bytesPerSec)) return @"0 B/s";
    return [[self formatBytes:bytesPerSec decimals:2] stringByAppendingString:@"/s"];
}

+ (NSString *)formatCompactSpeed:(double)bytesPerSec {
    if (bytesPerSec <= 0 || isnan(bytesPerSec) || isinf(bytesPerSec)) return @"0B/s";
    static NSArray *units = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        units = @[@"B", @"K", @"M", @"G", @"T", @"P"];
    });
    double value = bytesPerSec;
    NSUInteger idx = 0;
    while (value >= 1024.0 && idx < units.count - 1) {
        value /= 1024.0;
        idx++;
    }
    if (idx == 0) return [NSString stringWithFormat:@"%.0fB/s", round(value)];
    if (value >= 10.0) return [NSString stringWithFormat:@"%.1f%@/s", value, units[idx]];
    return [NSString stringWithFormat:@"%.2f%@/s", value, units[idx]];
}

+ (NSString *)formatUptime:(int64_t)seconds {
    if (seconds <= 0) return @"0 分钟";
    int64_t days = seconds / 86400;
    int64_t hours = (seconds % 86400) / 3600;
    int64_t mins = (seconds % 3600) / 60;
    if (days >= 7) return [NSString stringWithFormat:@"%lld 天", days];
    if (days > 0) return [NSString stringWithFormat:@"%lld 天 %lld 时", days, hours];
    if (hours > 0) return [NSString stringWithFormat:@"%lld 时 %lld 分", hours, mins];
    return [NSString stringWithFormat:@"%lld 分钟", MAX((int64_t)1, mins)];
}

+ (NSString *)formatLatency:(double)ms decimals:(int)decimals {
    if (ms < 0 || isnan(ms) || isinf(ms)) return @"--";
    NSString *fmt = [NSString stringWithFormat:@"%%.%df ms", decimals];
    return [NSString stringWithFormat:fmt, ms];
}

+ (NSString *)formatPercent:(double)pct decimals:(int)decimals {
    if (isnan(pct) || isinf(pct)) return @"0%";
    double clamped = fmax(0.0, fmin(100.0, pct));
    NSString *fmt = [NSString stringWithFormat:@"%%.%df%%%%", decimals];
    return [NSString stringWithFormat:fmt, clamped];
}

+ (int64_t)computeUsedTrafficUp:(int64_t)up down:(int64_t)down limitType:(NSString *)limitType {
    int64_t safeUp = up > 0 ? up : 0;
    int64_t safeDown = down > 0 ? down : 0;
    NSString *lt = [KMTrim(limitType) lowercaseString];
    if ([lt isEqualToString:@"sum"] || [lt isEqualToString:@"total"] || [lt isEqualToString:@"both"]) {
        return safeUp + safeDown;
    }
    if ([lt isEqualToString:@"min"]) return MIN(safeUp, safeDown);
    if ([lt isEqualToString:@"up"]) return safeUp;
    if ([lt isEqualToString:@"down"]) return safeDown;
    return MAX(safeUp, safeDown);
}

+ (BOOL)hasExpiryDate:(NSTimeInterval)expiredAt {
    return expiredAt > 63072000.0; // > 1972
}

+ (NSInteger)daysUntilExpiry:(NSTimeInterval)expiredAt hasDate:(BOOL *)outHasDate {
    if (![self hasExpiryDate:expiredAt]) {
        if (outHasDate) *outHasDate = NO;
        return 0;
    }
    if (outHasDate) *outHasDate = YES;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    double diff = expiredAt - now;
    if (diff >= 0) return (NSInteger)ceil(diff / 86400.0);
    return (NSInteger)floor(diff / 86400.0);
}

+ (NSString *)formatExpiryLabel:(NSTimeInterval)expiredAt autoRenewal:(BOOL)autoRenewal {
    BOOL hasDate = NO;
    NSInteger days = [self daysUntilExpiry:expiredAt hasDate:&hasDate];
    if (!hasDate) return @"长期";
    if (days < 0) return [NSString stringWithFormat:@"已过期 %ld 天", (long)(-days)];
    if (days == 0) return @"今日到期";
    if (days > 3650) return @"长期";
    return autoRenewal
        ? [NSString stringWithFormat:@"%ld 天 · 续", (long)days]
        : [NSString stringWithFormat:@"剩 %ld 天", (long)days];
}

+ (NSString *)normalizeRegionCode:(NSString *)raw {
    NSString *trimmed = KMTrim(raw);
    if (trimmed.length == 0) return @"OTHER";

    // Decode UTF-32 regional indicator pairs (U+1F1E6..U+1F1FF) without breaking surrogate pairs
    NSData *utf32 = [trimmed dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
    if (utf32.length >= 8) {
        const uint32_t *cps = (const uint32_t *)utf32.bytes;
        NSUInteger count = utf32.length / 4;
        uint32_t ind[2] = {0, 0};
        NSUInteger found = 0;
        for (NSUInteger i = 0; i < count && found < 2; i++) {
            if (cps[i] >= 0x1F1E6 && cps[i] <= 0x1F1FF) {
                ind[found++] = cps[i];
            }
        }
        if (found == 2) {
            char c1 = (char)('A' + (ind[0] - 0x1F1E6));
            char c2 = (char)('A' + (ind[1] - 0x1F1E6));
            return [NSString stringWithFormat:@"%c%c", c1, c2];
        }
    }

    NSMutableString *ascii = [NSMutableString string];
    for (NSUInteger i = 0; i < trimmed.length; i++) {
        unichar ch = [trimmed characterAtIndex:i];
        if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')) {
            [ascii appendFormat:@"%C", ch];
        }
    }
    NSString *up = [ascii uppercaseString];
    if (up.length == 2) return up;
    if (up.length > 2) {
        static NSDictionary *map = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            map = @{
                @"USA": @"US", @"UNITEDSTATES": @"US",
                @"HONGKONG": @"HK", @"JAPAN": @"JP",
                @"SINGAPORE": @"SG", @"GERMANY": @"DE",
                @"MALAYSIA": @"MY", @"CHINA": @"CN",
                @"TAIWAN": @"TW", @"KOREA": @"KR",
                @"UNITEDKINGDOM": @"GB", @"UK": @"GB",
                @"FRANCE": @"FR", @"NETHERLANDS": @"NL",
                @"CANADA": @"CA", @"AUSTRALIA": @"AU",
                @"RUSSIA": @"RU", @"INDIA": @"IN"
            };
        });
        if (map[up]) return map[up];
        return [up substringToIndex:MIN((NSUInteger)4, up.length)];
    }
    return trimmed;
}

+ (NSString *)normalizeCurrencyCode:(NSString *)raw {
    NSString *s = [KMTrim(raw) uppercaseString];
    if (s.length == 0 || [s isEqualToString:@"$"] || [s isEqualToString:@"US$"] || [s isEqualToString:@"USD"]) return @"USD";
    if ([s isEqualToString:@"¥"] || [s isEqualToString:@"￥"] || [s isEqualToString:@"RMB"] || [s isEqualToString:@"CNY"]) return @"CNY";
    if ([s isEqualToString:@"€"] || [s isEqualToString:@"EUR"]) return @"EUR";
    if ([s isEqualToString:@"£"] || [s isEqualToString:@"GBP"]) return @"GBP";
    if ([s isEqualToString:@"HK$"] || [s isEqualToString:@"HKD"]) return @"HKD";
    if ([s isEqualToString:@"NT$"] || [s isEqualToString:@"TWD"]) return @"TWD";
    if ([s isEqualToString:@"S$"] || [s isEqualToString:@"SGD"]) return @"SGD";
    if ([s isEqualToString:@"JP¥"] || [s isEqualToString:@"JPY"]) return @"JPY";
    if ([s isEqualToString:@"₩"] || [s isEqualToString:@"KRW"]) return @"KRW";
    if ([s isEqualToString:@"C$"] || [s isEqualToString:@"CAD"]) return @"CAD";
    if ([s isEqualToString:@"A$"] || [s isEqualToString:@"AUD"]) return @"AUD";
    if ([s isEqualToString:@"₽"] || [s isEqualToString:@"RUB"]) return @"RUB";
    return s.length == 3 ? s : @"USD";
}

+ (NSString *)currencySymbol:(NSString *)code {
    NSString *norm = [self normalizeCurrencyCode:code];
    if ([norm isEqualToString:@"CNY"]) return @"¥";
    if ([norm isEqualToString:@"EUR"]) return @"€";
    if ([norm isEqualToString:@"GBP"]) return @"£";
    if ([norm isEqualToString:@"HKD"]) return @"HK$";
    if ([norm isEqualToString:@"JPY"]) return @"JP¥";
    if ([norm isEqualToString:@"SGD"]) return @"S$";
    if ([norm isEqualToString:@"TWD"]) return @"NT$";
    return @"$";
}

+ (NSString *)greetingForHour:(NSInteger)hour {
    if (hour < 6) return @"凌晨好";
    if (hour < 11) return @"早上好";
    if (hour < 14) return @"中午好";
    if (hour < 18) return @"下午好";
    return @"晚上好";
}

+ (NSString *)bandwidthRatingLabel:(double)totalBytesPerSec {
    double mbps = (totalBytesPerSec * 8.0) / (1000.0 * 1000.0);
    if (mbps < 0.2) return @"IDLE";
    if (mbps < 50.0) return @"LIGHT";
    if (mbps < 250.0) return @"MODERATE";
    if (mbps < 1000.0) return @"HEAVY";
    return @"PEAK";
}

+ (double)computeStabilityScoreWithOnlineRatio:(double)onlineRatio
                                    avgLossPct:(double)avgLossPct
                                     avgCpuPct:(double)avgCpuPct
                                       avgTail:(double)avgTail {
    double r = fmax(0.0, fmin(1.0, onlineRatio)) * 50.0;
    double lossP = fmax(0.0, fmin(28.0, fmax(0.0, fmin(100.0, avgLossPct)) * 0.5));
    double cpuP = fmax(0.0, avgCpuPct - 60.0) * 0.3;
    double tailP = fmax(0.0, fmin(10.0, fmax(0.0, fmin(5.0, avgTail)) * 2.0));
    double raw = r + 50.0 - lossP - cpuP - tailP;
    return fmax(0.0, fmin(100.0, raw));
}

+ (NSString *)shortOsName:(NSString *)os {
    NSString *raw = KMTrim(os);
    if (raw.length == 0) return @"Linux";
    NSString *lower = [raw lowercaseString];
    if (KMStringContains(lower, @"ubuntu")) return @"Ubuntu";
    if (KMStringContains(lower, @"debian")) return @"Debian";
    if (KMStringContains(lower, @"alpine")) return @"Alpine";
    if (KMStringContains(lower, @"centos")) return @"CentOS";
    if (KMStringContains(lower, @"rocky")) return @"Rocky";
    if (KMStringContains(lower, @"alma")) return @"Alma";
    if (KMStringContains(lower, @"fedora")) return @"Fedora";
    if (KMStringContains(lower, @"arch")) return @"Arch";
    if (KMStringContains(lower, @"windows")) return @"Windows";
    if (KMStringContains(lower, @"freebsd")) return @"FreeBSD";
    if (KMStringContains(lower, @"darwin") || KMStringContains(lower, @"mac")) return @"macOS";
    if (KMStringContains(lower, @"openwrt")) return @"OpenWrt";
    return [[raw componentsSeparatedByString:@" "] firstObject] ?: raw;
}

+ (NSString *)osMicroTag:(NSString *)os {
    NSString *lower = [KMTrim(os) lowercaseString];
    if (KMStringContains(lower, @"ubuntu")) return @"UB";
    if (KMStringContains(lower, @"debian")) return @"DB";
    if (KMStringContains(lower, @"alpine")) return @"AL";
    if (KMStringContains(lower, @"windows")) return @"WN";
    if (KMStringContains(lower, @"centos") || KMStringContains(lower, @"rocky") || KMStringContains(lower, @"alma")) return @"EL";
    if (KMStringContains(lower, @"arch")) return @"AR";
    if (KMStringContains(lower, @"fedora")) return @"FD";
    if (KMStringContains(lower, @"freebsd")) return @"FB";
    if (KMStringContains(lower, @"openwrt")) return @"OW";
    return @"LX";
}

@end
