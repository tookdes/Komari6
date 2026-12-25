#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, KMCpuBenchmarkTier) {
    KMCpuBenchmarkTierS = 0,
    KMCpuBenchmarkTierA,
    KMCpuBenchmarkTierB,
    KMCpuBenchmarkTierC,
    KMCpuBenchmarkTierD,
    KMCpuBenchmarkTierUnknown
};

@interface KMCpuBenchmarkRating : NSObject
@property (nonatomic, assign) KMCpuBenchmarkTier tier;
@property (nonatomic, copy) NSString *code;
@property (nonatomic, assign) NSInteger percent;
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *ratingDescription;
@end

@interface KMCpuBenchmark : NSObject
+ (NSString *)normalizeQuery:(NSString *)cpuName;
+ (NSString *)passMarkLookupURLForCpu:(NSString *)cpuName;
+ (KMCpuBenchmarkRating *)ratingForCpu:(NSString *)cpuName;
@end
