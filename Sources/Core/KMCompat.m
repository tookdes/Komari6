#import "KMCompat.h"
#import <Security/Security.h>
#include <zlib.h>
#include <math.h>
#include <time.h>
#include <string.h>
#include <stdlib.h>

BOOL KMIsNull(id v) {
    return v == nil || v == [NSNull null];
}

BOOL KMStringContains(NSString *haystack, NSString *needle) {
    if (![haystack isKindOfClass:[NSString class]] || ![needle isKindOfClass:[NSString class]]) return NO;
    if (needle.length == 0) return YES;
    return [haystack rangeOfString:needle].location != NSNotFound;
}

BOOL KMStringContainsCI(NSString *haystack, NSString *needle) {
    if (![haystack isKindOfClass:[NSString class]] || ![needle isKindOfClass:[NSString class]]) return NO;
    if (needle.length == 0) return YES;
    return [haystack rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
}

NSString *KMTrim(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return @"";
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

NSString *KMURLEncode(NSString *s) {
    if (!s) return @"";
    CFStringRef escaped = CFURLCreateStringByAddingPercentEscapes(
        kCFAllocatorDefault,
        (__bridge CFStringRef)s,
        NULL,
        CFSTR("!*'();:@&=+$,/?%#[]"),
        kCFStringEncodingUTF8
    );
    return CFBridgingRelease(escaped) ?: @"";
}

NSString *KMNormalizeBaseUrl(NSString *raw) {
    NSString *s = KMTrim(raw);
    if (s.length == 0) return @"";
    NSString *lower = [s lowercaseString];
    if (![lower hasPrefix:@"http://"] && ![lower hasPrefix:@"https://"] &&
        ![lower hasPrefix:@"ws://"] && ![lower hasPrefix:@"wss://"]) {
        s = [@"https://" stringByAppendingString:s];
    }
    while ([s hasSuffix:@"/"] && s.length > 1) {
        s = [s substringToIndex:s.length - 1];
    }
    return s;
}

NSString *KMHostLabelFromUrl(NSString *baseUrl) {
    NSString *host = nil;
    if (KMParseURLParts(baseUrl, NULL, &host, NULL, NULL) && host.length > 0) {
        return host;
    }
    return baseUrl ?: @"";
}

BOOL KMParseURLParts(NSString *urlString,
                     NSString **outScheme,
                     NSString **outHost,
                     uint16_t *outPort,
                     NSString **outPathAndQuery) {
    NSString *s = KMTrim(urlString);
    if (s.length == 0) return NO;
    NSRange schemeRange = [s rangeOfString:@"://"];
    if (schemeRange.location == NSNotFound || schemeRange.location == 0) return NO;

    NSString *scheme = [[s substringToIndex:schemeRange.location] lowercaseString];
    NSString *rest = [s substringFromIndex:NSMaxRange(schemeRange)];

    // Strip fragment if present
    NSRange fragRange = [rest rangeOfString:@"#"];
    if (fragRange.location != NSNotFound) {
        rest = [rest substringToIndex:fragRange.location];
    }

    NSString *authority = rest;
    NSString *pathAndQuery = @"/";
    NSRange slashRange = [rest rangeOfString:@"/"];
    NSRange qRange = [rest rangeOfString:@"?"];
    NSUInteger pathStart = NSNotFound;
    if (slashRange.location != NSNotFound && qRange.location != NSNotFound) {
        pathStart = MIN(slashRange.location, qRange.location);
    } else if (slashRange.location != NSNotFound) {
        pathStart = slashRange.location;
    } else if (qRange.location != NSNotFound) {
        pathStart = qRange.location;
    }

    if (pathStart != NSNotFound) {
        authority = [rest substringToIndex:pathStart];
        NSString *tail = [rest substringFromIndex:pathStart];
        pathAndQuery = [tail hasPrefix:@"?"] ? [@"/" stringByAppendingString:tail] : tail;
    }
    if (pathAndQuery.length == 0) pathAndQuery = @"/";

    // Strip userinfo if any
    NSRange atRange = [authority rangeOfString:@"@" options:NSBackwardsSearch];
    if (atRange.location != NSNotFound) {
        authority = [authority substringFromIndex:NSMaxRange(atRange)];
    }
    if (authority.length == 0) return NO;

    NSString *host = authority;
    uint16_t defaultPort = ([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"wss"]) ? 443 : 80;
    uint16_t port = defaultPort;

    if ([authority hasPrefix:@"["]) {
        NSRange closeBracket = [authority rangeOfString:@"]"];
        if (closeBracket.location == NSNotFound) return NO;
        host = [authority substringWithRange:NSMakeRange(1, closeBracket.location - 1)];
        NSString *after = [authority substringFromIndex:NSMaxRange(closeBracket)];
        if ([after hasPrefix:@":"]) {
            NSInteger parsedPort = [[after substringFromIndex:1] integerValue];
            if (parsedPort < 1 || parsedPort > 65535) return NO;
            port = (uint16_t)parsedPort;
        }
    } else {
        NSRange colon = [authority rangeOfString:@":" options:NSBackwardsSearch];
        if (colon.location != NSNotFound) {
            NSString *portStr = [authority substringFromIndex:NSMaxRange(colon)];
            NSInteger parsedPort = [portStr integerValue];
            if (portStr.length == 0 || parsedPort < 1 || parsedPort > 65535) return NO;
            port = (uint16_t)parsedPort;
            host = [authority substringToIndex:colon.location];
        }
    }

    if (host.length == 0) return NO;
    if (outScheme) *outScheme = scheme;
    if (outHost) *outHost = host;
    if (outPort) *outPort = port;
    if (outPathAndQuery) *outPathAndQuery = pathAndQuery;
    return YES;
}

NSString *KMSafeString(id v) {
    if (KMIsNull(v)) return nil;
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return [v description];
}

NSString *KMSafeStringOrEmpty(id v) {
    return KMSafeString(v) ?: @"";
}

NSDictionary *KMSafeDict(id v) {
    return [v isKindOfClass:[NSDictionary class]] ? v : nil;
}

NSArray *KMSafeArray(id v) {
    return [v isKindOfClass:[NSArray class]] ? v : nil;
}

BOOL KMSafeBool(id v, BOOL fallback) {
    if (KMIsNull(v)) return fallback;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v boolValue];
    if ([v isKindOfClass:[NSString class]]) {
        NSString *s = [KMTrim(v) lowercaseString];
        if ([s isEqualToString:@"true"] || [s isEqualToString:@"1"] || [s isEqualToString:@"yes"]) return YES;
        if ([s isEqualToString:@"false"] || [s isEqualToString:@"0"] || [s isEqualToString:@"no"]) return NO;
    }
    return fallback;
}

double KMSafeDouble(id v, double fallback) {
    if (KMIsNull(v)) return fallback;
    double d = fallback;
    if ([v isKindOfClass:[NSNumber class]]) {
        d = [(NSNumber *)v doubleValue];
    } else if ([v isKindOfClass:[NSString class]]) {
        NSString *s = KMTrim(v);
        if (s.length == 0) return fallback;
        d = [s doubleValue];
    } else {
        return fallback;
    }
    return (isnan(d) || isinf(d)) ? fallback : d;
}

long long KMSafeInt64(id v, long long fallback) {
    if (KMIsNull(v)) return fallback;
    if ([v isKindOfClass:[NSNumber class]]) {
        double d = [(NSNumber *)v doubleValue];
        if (isnan(d) || isinf(d)) return fallback;
        return [(NSNumber *)v longLongValue];
    }
    if ([v isKindOfClass:[NSString class]]) {
        NSString *s = KMTrim(v);
        if (s.length == 0) return fallback;
        return (long long)llround([s doubleValue]);
    }
    return fallback;
}

NSInteger KMSafeInt(id v, NSInteger fallback) {
    return (NSInteger)KMSafeInt64(v, (long long)fallback);
}

id KMDecodeJSONData(NSData *data) {
    if (![data isKindOfClass:[NSData class]] || data.length == 0) return nil;
    return [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
}

id KMDecodeJSONString(NSString *text) {
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return nil;
    NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];
    return KMDecodeJSONData(d);
}

NSData *KMEncodeJSONObject(id obj) {
    if (!obj || ![NSJSONSerialization isValidJSONObject:obj]) return nil;
    return [NSJSONSerialization dataWithJSONObject:obj options:0 error:nil];
}

NSData *KMRandomBytes(NSUInteger len) {
    if (len == 0) return [NSData data];
    NSMutableData *data = [NSMutableData dataWithLength:len];
    if (SecRandomCopyBytes(kSecRandomDefault, len, data.mutableBytes) != errSecSuccess) {
        arc4random_buf(data.mutableBytes, len);
    }
    return data;
}

NSString *KMRandomUUID(void) {
    CFUUIDRef uuid = CFUUIDCreate(NULL);
    NSString *str = CFBridgingRelease(CFUUIDCreateString(NULL, uuid));
    CFRelease(uuid);
    return [str lowercaseString];
}

NSString *KMBase64Encode(NSData *data) {
    if (!data || data.length == 0) return @"";
    static const char table[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const uint8_t *p = (const uint8_t *)data.bytes;
    NSUInteger len = data.length;
    NSMutableData *outData = [NSMutableData dataWithLength:4 * ((len + 2) / 3)];
    char *out = (char *)outData.mutableBytes;
    for (NSUInteger i = 0; i < len; i += 3) {
        uint32_t n = ((uint32_t)p[i]) << 16;
        if (i + 1 < len) n |= ((uint32_t)p[i + 1]) << 8;
        if (i + 2 < len) n |= ((uint32_t)p[i + 2]);
        *out++ = table[(n >> 18) & 63];
        *out++ = table[(n >> 12) & 63];
        *out++ = (i + 1 < len) ? table[(n >> 6) & 63] : '=';
        *out++ = (i + 2 < len) ? table[n & 63] : '=';
    }
    return [[NSString alloc] initWithData:outData encoding:NSASCIIStringEncoding];
}

static int km_b64_val(unsigned char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+' || c == '-') return 62;
    if (c == '/' || c == '_') return 63;
    return -1;
}

NSData *KMBase64Decode(NSString *str) {
    if (!str || str.length == 0) return [NSData data];
    NSData *ascii = [str dataUsingEncoding:NSASCIIStringEncoding];
    if (!ascii) return nil;
    const uint8_t *src = (const uint8_t *)ascii.bytes;
    NSMutableData *out = [NSMutableData dataWithCapacity:(ascii.length * 3) / 4 + 3];
    uint32_t acc = 0;
    int bits = 0;
    for (NSUInteger i = 0; i < ascii.length; i++) {
        uint8_t ch = src[i];
        if (ch == '=') break;
        int val = km_b64_val(ch);
        if (val < 0) continue;
        acc = (acc << 6) | (uint32_t)val;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            uint8_t byte = (uint8_t)((acc >> bits) & 0xFF);
            [out appendBytes:&byte length:1];
        }
    }
    return out;
}

NSData *KMGunzipData(NSData *compressed) {
    if (!compressed || compressed.length < 2) return compressed;
    const uint8_t *b = (const uint8_t *)compressed.bytes;
    BOOL isGzip = (b[0] == 0x1f && b[1] == 0x8b);
    z_stream strm;
    memset(&strm, 0, sizeof(strm));
    strm.next_in = (Bytef *)compressed.bytes;
    strm.avail_in = (uInt)compressed.length;
    if (inflateInit2(&strm, isGzip ? (16 + MAX_WBITS) : MAX_WBITS) != Z_OK) {
        return compressed;
    }
    NSMutableData *out = [NSMutableData dataWithLength:compressed.length * 2 + 1024];
    int status = Z_OK;
    do {
        if (strm.total_out >= out.length) {
            [out increaseLengthBy:compressed.length + 4096];
        }
        strm.next_out = (Bytef *)out.mutableBytes + strm.total_out;
        strm.avail_out = (uInt)(out.length - strm.total_out);
        status = inflate(&strm, Z_NO_FLUSH);
    } while (status == Z_OK);
    inflateEnd(&strm);
    if (status == Z_STREAM_END) {
        [out setLength:strm.total_out];
        return out;
    }
    return compressed;
}

// 64-bit civil-date to Unix days (Howard Hinnant algorithm), immune to 32-bit time_t Year-2038 overflow on armv7.
static int64_t km_days_from_civil(int y, int m, int d) {
    y -= (m <= 2) ? 1 : 0;
    const int era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = (unsigned)(y - era * 400);
    const unsigned doy = (153U * (unsigned)(m + (m > 2 ? -3 : 9)) + 2U) / 5U + (unsigned)d - 1U;
    const unsigned doe = yoe * 365U + yoe / 4U - yoe / 100U + doy;
    return (int64_t)era * 146097LL + (int64_t)doe - 719468LL;
}

NSTimeInterval KMParseDateTimestamp(id raw) {
    if (KMIsNull(raw)) return 0;
    if ([raw isKindOfClass:[NSDate class]]) {
        NSTimeInterval ts = [(NSDate *)raw timeIntervalSince1970];
        return ts > 31536000.0 ? ts : 0; // after 1971
    }
    if ([raw isKindOfClass:[NSNumber class]]) {
        double v = [(NSNumber *)raw doubleValue];
        if (v <= 0 || isnan(v) || isinf(v)) return 0;
        return (v > 1000000000000.0) ? (v / 1000.0) : v;
    }
    NSString *s = KMTrim(KMSafeString(raw));
    if (s.length < 8 || [s hasPrefix:@"0001-01-01"]) return 0;

    // Fast 64-bit C parser for RFC3339: YYYY-MM-DD[T ]HH:MM:SS[.frac][Z|+HH:MM|-HH:MM]
    const char *cs = [s UTF8String];
    if (!cs) return 0;
    int Y = 0, M = 0, D = 0, h = 0, m = 0, sec = 0;
    if (sscanf(cs, "%d-%d-%d", &Y, &M, &D) < 3 || Y <= 1971 || M < 1 || M > 12 || D < 1 || D > 31) return 0;
    const char *tPtr = strchr(cs, 'T');
    if (!tPtr) tPtr = strchr(cs, 't');
    if (!tPtr) tPtr = strchr(cs, ' ');
    double frac = 0;
    int tzOffsetSec = 0;
    BOOL hasExplicitTZ = NO;
    if (tPtr) {
        sscanf(tPtr + 1, "%d:%d:%d", &h, &m, &sec);
        const char *dot = strchr(tPtr + 1, '.');
        if (dot) {
            double f = strtod(dot, NULL);
            if (f > 0 && f < 1.0) frac = f;
        }
        const char *p = tPtr + 1;
        while (*p && *p != 'Z' && *p != 'z' && *p != '+' && *p != '-') p++;
        if (*p == 'Z' || *p == 'z') {
            hasExplicitTZ = YES;
            tzOffsetSec = 0;
        } else if (*p == '+' || *p == '-') {
            hasExplicitTZ = YES;
            int sign = (*p == '+') ? 1 : -1;
            int oh = 0, om = 0;
            if (sscanf(p + 1, "%2d:%2d", &oh, &om) >= 1) {
                tzOffsetSec = sign * (oh * 3600 + om * 60);
            }
        }
    } else {
        // Date-only string YYYY-MM-DD -> treat as 00:00:00 UTC
        hasExplicitTZ = YES;
    }

    int64_t days = km_days_from_civil(Y, M, D);
    int64_t utcSec = days * 86400LL + (int64_t)h * 3600LL + (int64_t)m * 60LL + (int64_t)sec;
    if (!hasExplicitTZ) {
        NSInteger localOff = [[NSTimeZone localTimeZone] secondsFromGMT];
        utcSec -= (int64_t)localOff;
    } else {
        utcSec -= (int64_t)tzOffsetSec;
    }
    return (utcSec > 31536000LL) ? ((double)utcSec + frac) : 0;
}

NSString *KMFormatRFC3339UTC(NSTimeInterval ts) {
    if (ts <= 0) return @"";
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"];
        fmt.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss'Z'";
    });
    @synchronized(fmt) {
        return [fmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]];
    }
}

NSString *KMFormatLocalTime(NSTimeInterval ts, NSString *pattern) {
    if (ts <= 0) return @"--";
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSMutableDictionary dictionary];
    });
    @synchronized(cache) {
        NSDateFormatter *fmt = cache[pattern];
        if (!fmt) {
            fmt = [[NSDateFormatter alloc] init];
            fmt.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
            fmt.timeZone = [NSTimeZone localTimeZone];
            fmt.dateFormat = pattern;
            cache[pattern] = fmt;
        }
        return [fmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]];
    }
}

NSTimeInterval KMMidnightTodayTimestamp(void) {
    time_t now = time(NULL);
    struct tm localTm;
    localtime_r(&now, &localTm);
    localTm.tm_hour = 0;
    localTm.tm_min = 0;
    localTm.tm_sec = 0;
    localTm.tm_isdst = -1;
    return (NSTimeInterval)mktime(&localTm);
}

NSString *KMAppSupportDir(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *base = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    NSString *dir = [base stringByAppendingPathComponent:@"Komari6"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

NSString *KMCachesDir(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    NSString *base = paths.count > 0 ? paths[0] : NSTemporaryDirectory();
    NSString *dir = [base stringByAppendingPathComponent:@"Komari6"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
