#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <stdint.h>

FOUNDATION_EXTERN BOOL KMStringContains(NSString *haystack, NSString *needle);
FOUNDATION_EXTERN BOOL KMStringContainsCI(NSString *haystack, NSString *needle);
FOUNDATION_EXTERN NSString *KMTrim(NSString *s);
FOUNDATION_EXTERN NSString *KMURLEncode(NSString *s);
FOUNDATION_EXTERN NSString *KMNormalizeBaseUrl(NSString *raw);
FOUNDATION_EXTERN NSString *KMHostLabelFromUrl(NSString *baseUrl);
FOUNDATION_EXTERN BOOL KMParseURLParts(NSString *urlString,
                                      NSString **outScheme,
                                      NSString **outHost,
                                      uint16_t *outPort,
                                      NSString **outPathAndQuery);

FOUNDATION_EXTERN NSString *KMSafeString(id v);
FOUNDATION_EXTERN NSString *KMSafeStringOrEmpty(id v);
FOUNDATION_EXTERN NSDictionary *KMSafeDict(id v);
FOUNDATION_EXTERN NSArray *KMSafeArray(id v);
FOUNDATION_EXTERN BOOL KMSafeBool(id v, BOOL fallback);
FOUNDATION_EXTERN double KMSafeDouble(id v, double fallback);
FOUNDATION_EXTERN long long KMSafeInt64(id v, long long fallback);
FOUNDATION_EXTERN NSInteger KMSafeInt(id v, NSInteger fallback);

FOUNDATION_EXTERN id KMDecodeJSONData(NSData *data);
FOUNDATION_EXTERN id KMDecodeJSONString(NSString *text);
FOUNDATION_EXTERN NSData *KMEncodeJSONObject(id obj);

FOUNDATION_EXTERN NSData *KMRandomBytes(NSUInteger len);
FOUNDATION_EXTERN NSString *KMRandomUUID(void);
FOUNDATION_EXTERN NSString *KMBase64Encode(NSData *data);
FOUNDATION_EXTERN NSData *KMBase64Decode(NSString *str);
FOUNDATION_EXTERN NSData *KMGunzipData(NSData *compressed);

FOUNDATION_EXTERN NSTimeInterval KMParseDateTimestamp(id raw);
FOUNDATION_EXTERN NSString *KMFormatRFC3339UTC(NSTimeInterval ts);
FOUNDATION_EXTERN NSString *KMFormatLocalTime(NSTimeInterval ts, NSString *pattern);
FOUNDATION_EXTERN NSTimeInterval KMMidnightTodayTimestamp(void);

FOUNDATION_EXTERN NSString *KMAppSupportDir(void);
FOUNDATION_EXTERN NSString *KMCachesDir(void);
FOUNDATION_EXTERN BOOL KMIsNull(id v);
