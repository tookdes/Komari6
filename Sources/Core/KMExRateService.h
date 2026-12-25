#import <Foundation/Foundation.h>

@interface KMExRateService : NSObject

+ (instancetype)sharedService;
+ (NSDictionary *)fallbackUsdRates;

- (NSDictionary *)currentRates;
- (void)refreshForce:(BOOL)force completion:(void (^)(NSDictionary *rates))completion;

+ (double)convertAmount:(double)amount
                fromRaw:(NSString *)fromRaw
                 toCode:(NSString *)toCode
               usdRates:(NSDictionary *)usdRates;

@end
