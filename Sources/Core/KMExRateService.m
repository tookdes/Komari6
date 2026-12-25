#import "KMExRateService.h"
#import "KMCompat.h"
#import "KMFormatters.h"
#import "KMSnapshotCache.h"
#import "KMTlsTransport.h"

@interface KMExRateService ()
@property (nonatomic, strong) NSDictionary *cachedRates;
@end

@implementation KMExRateService

+ (instancetype)sharedService {
    static KMExRateService *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[KMExRateService alloc] init];
    });
    return inst;
}

+ (NSDictionary *)fallbackUsdRates {
    return @{
        @"USD": @1.0,
        @"CNY": @7.20,
        @"EUR": @0.92,
        @"GBP": @0.79,
        @"HKD": @7.78,
        @"JPY": @152.0,
        @"SGD": @1.34,
        @"TWD": @32.2,
        @"CAD": @1.38,
        @"AUD": @1.53,
        @"KRW": @1380.0,
        @"RUB": @92.0
    };
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSMutableDictionary *merged = [[KMExRateService fallbackUsdRates] mutableCopy];
        NSDictionary *disk = [[KMSnapshotCache sharedCache] loadFxRatesWithMaxAge:86400.0];
        if (disk) [merged addEntriesFromDictionary:disk];
        merged[@"USD"] = @1.0;
        _cachedRates = merged;
    }
    return self;
}

- (NSDictionary *)currentRates {
    return self.cachedRates;
}

- (void)refreshForce:(BOOL)force completion:(void (^)(NSDictionary *))completion {
    if (!force) {
        NSDictionary *disk = [[KMSnapshotCache sharedCache] loadFxRatesWithMaxAge:86400.0];
        if (disk.count > 1) {
            NSMutableDictionary *merged = [[KMExRateService fallbackUsdRates] mutableCopy];
            [merged addEntriesFromDictionary:disk];
            merged[@"USD"] = @1.0;
            self.cachedRates = merged;
            if (completion) completion(self.cachedRates);
            return;
        }
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSError *err = nil;
        KMHTTPResponse *resp = [KMTlsHTTPClient sendMethod:@"GET"
                                                       url:@"https://api.frankfurter.dev/v2/rates?base=USD"
                                                   headers:@{@"Accept": @"application/json"}
                                                      body:nil
                                             allowInsecure:NO
                                                   timeout:7.0
                                                     error:&err];
        NSMutableDictionary *parsed = [NSMutableDictionary dictionaryWithObject:@1.0 forKey:@"USD"];
        if (resp && resp.statusCode == 200) {
            id decoded = KMDecodeJSONData(resp.body);
            NSArray *arr = KMSafeArray(decoded);
            NSDictionary *dict = KMSafeDict(decoded);
            if (arr) {
                for (id item in arr) {
                    NSDictionary *m = KMSafeDict(item);
                    NSString *quote = KMSafeString(m[@"quote"]);
                    double rate = KMSafeDouble(m[@"rate"], 0.0);
                    if (quote.length > 0 && rate > 0) {
                        parsed[[quote uppercaseString]] = @(rate);
                    }
                }
            } else if (dict && KMSafeDict(dict[@"rates"])) {
                NSDictionary *rates = KMSafeDict(dict[@"rates"]);
                for (id k in rates) {
                    double rate = KMSafeDouble(rates[k], 0.0);
                    if (rate > 0) parsed[[KMSafeStringOrEmpty(k) uppercaseString]] = @(rate);
                }
            }
        }
        if (parsed.count > 1) {
            [[KMSnapshotCache sharedCache] saveFxRates:parsed];
            NSMutableDictionary *merged = [[KMExRateService fallbackUsdRates] mutableCopy];
            [merged addEntriesFromDictionary:parsed];
            merged[@"USD"] = @1.0;
            dispatch_async(dispatch_get_main_queue(), ^{
                self.cachedRates = merged;
                if (completion) completion(self.cachedRates);
            });
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(self.cachedRates);
            });
        }
    });
}

+ (double)convertAmount:(double)amount fromRaw:(NSString *)fromRaw toCode:(NSString *)toCode usdRates:(NSDictionary *)usdRates {
    if (amount == 0) return 0;
    NSString *from = [KMFormatters normalizeCurrencyCode:fromRaw];
    NSString *to = [KMFormatters normalizeCurrencyCode:toCode];
    if ([from isEqualToString:to]) return amount;
    NSDictionary *fb = [self fallbackUsdRates];
    double fromRate = KMSafeDouble(usdRates[from] ?: fb[from], 0.0);
    double toRate = KMSafeDouble(usdRates[to] ?: fb[to], 0.0);
    if (fromRate <= 0 || toRate <= 0) return amount;
    return (amount / fromRate) * toRate;
}

@end
