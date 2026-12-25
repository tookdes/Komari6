#import "KMCpuBenchmark.h"
#import "KMCompat.h"

@implementation KMCpuBenchmarkRating
@end

static NSRegularExpression *KMRegex(NSString *pattern) {
    return [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
}

static NSString *KMRegexReplace(NSString *input, NSString *pattern, NSString *replacement) {
    NSRegularExpression *re = KMRegex(pattern);
    if (!re) return input;
    return [re stringByReplacingMatchesInString:input options:0 range:NSMakeRange(0, input.length) withTemplate:replacement];
}

static NSString *KMRegexFirstGroup(NSString *input, NSString *pattern, NSUInteger groupIdx) {
    NSRegularExpression *re = KMRegex(pattern);
    if (!re) return nil;
    NSTextCheckingResult *m = [re firstMatchInString:input options:0 range:NSMakeRange(0, input.length)];
    if (!m || groupIdx >= m.numberOfRanges) return nil;
    NSRange r = [m rangeAtIndex:groupIdx];
    return r.location == NSNotFound ? nil : [input substringWithRange:r];
}

static BOOL KMRegexMatches(NSString *input, NSString *pattern) {
    NSRegularExpression *re = KMRegex(pattern);
    if (!re) return NO;
    return [re firstMatchInString:input options:0 range:NSMakeRange(0, input.length)] != nil;
}

static KMCpuBenchmarkRating *KMRatingForTier(KMCpuBenchmarkTier tier) {
    KMCpuBenchmarkRating *r = [[KMCpuBenchmarkRating alloc] init];
    r.tier = tier;
    switch (tier) {
        case KMCpuBenchmarkTierS:
            r.code = @"S"; r.percent = 92; r.label = @"顶级"; r.ratingDescription = @"近代旗舰或高密度计算平台"; break;
        case KMCpuBenchmarkTierA:
            r.code = @"A"; r.percent = 76; r.label = @"高性能"; r.ratingDescription = @"近代高性能服务器或桌面平台"; break;
        case KMCpuBenchmarkTierB:
            r.code = @"B"; r.percent = 58; r.label = @"主流"; r.ratingDescription = @"仍具实用价值的主流平台"; break;
        case KMCpuBenchmarkTierC:
            r.code = @"C"; r.percent = 38; r.label = @"较旧平台"; r.ratingDescription = @"较早代际或偏低功耗平台"; break;
        case KMCpuBenchmarkTierD:
            r.code = @"D"; r.percent = 20; r.label = @"入门/老旧"; r.ratingDescription = @"入门、低功耗或老旧平台"; break;
        case KMCpuBenchmarkTierUnknown:
        default:
            r.code = @"?"; r.percent = 0; r.label = @"未收录"; r.ratingDescription = @"型号不足以完成本地近似分级"; break;
    }
    return r;
}

@implementation KMCpuBenchmark

+ (NSString *)normalizeQuery:(NSString *)cpuName {
    if (!cpuName) return @"";
    NSMutableString *hw = [NSMutableString stringWithCapacity:cpuName.length];
    for (NSUInteger i = 0; i < cpuName.length; i++) {
        unichar c = [cpuName characterAtIndex:i];
        if (c == 0x3000) [hw appendString:@" "];
        else if (c >= 0xFF01 && c <= 0xFF5E) [hw appendFormat:@"%C", (unichar)(c - 0xFEE0)];
        else [hw appendFormat:@"%C", c];
    }
    NSString *s = hw;
    s = KMRegexReplace(s, @"\\((?:r|tm|c)\\)|[®™©]", @"");
    s = KMRegexReplace(s, @"\\s+\\d+-core processor\\b.*$", @"");
    s = KMRegexReplace(s, @"\\s+processor\\b.*$", @"");
    s = KMRegexReplace(s, @"\\s+@\\s+[\\d.]+\\s*(?:ghz|mhz)\\b.*$", @"");
    s = KMRegexReplace(s, @"\\bcpu\\b", @"");
    s = KMRegexReplace(s, @"\\s+", @" ");
    return KMTrim(s);
}

+ (NSString *)passMarkLookupURLForCpu:(NSString *)cpuName {
    NSString *q = [self normalizeQuery:cpuName];
    if (q.length > 0) {
        return [@"https://www.cpubenchmark.net/cpu_lookup.php?cpu=" stringByAppendingString:KMURLEncode(q)];
    }
    return @"https://www.cpubenchmark.net/cpu-list/all";
}

+ (KMCpuBenchmarkRating *)rateAmdEpyc:(NSString *)name {
    NSString *model = KMRegexFirstGroup(name, @"\\bepyc\\s+([34789][a-z0-9-]{2,})", 1);
    if (!model) return nil;
    NSString *digits = KMRegexReplace(model, @"\\D", @"");
    if (digits.length == 0) return KMRatingForTier(KMCpuBenchmarkTierB);
    int family = [[digits substringToIndex:1] intValue];
    int gen = [[digits substringFromIndex:digits.length - 1] intValue];
    if (family == 9 || gen >= 4) return KMRatingForTier(KMCpuBenchmarkTierS);
    if (family == 8 || gen == 3) return KMRatingForTier(KMCpuBenchmarkTierA);
    if (gen == 2) return KMRatingForTier(KMCpuBenchmarkTierB);
    if (gen == 1) return KMRatingForTier(KMCpuBenchmarkTierC);
    return KMRatingForTier(KMCpuBenchmarkTierB);
}

+ (KMCpuBenchmarkRating *)rateIntelScalable:(NSString *)name {
    NSString *sku = KMRegexFirstGroup(name, @"\\bxeon\\s+(?:platinum|gold|silver|bronze|max)\\s+(\\d{4,5})", 1);
    if (!sku) return nil;
    if (sku.length < 2) return KMRatingForTier(KMCpuBenchmarkTierB);
    int prefix = [[sku substringToIndex:2] intValue];
    if (prefix == 84 || prefix == 85 || prefix == 64 || prefix == 65 || prefix == 67 || prefix == 69) return KMRatingForTier(KMCpuBenchmarkTierS);
    if (prefix == 43 || prefix == 53 || prefix == 63 || prefix == 83) return KMRatingForTier(KMCpuBenchmarkTierA);
    if (prefix == 42 || prefix == 52 || prefix == 62 || prefix == 82) return KMRatingForTier(KMCpuBenchmarkTierB);
    if (prefix == 41 || prefix == 51 || prefix == 61 || prefix == 81) return KMRatingForTier(KMCpuBenchmarkTierC);
    return KMRatingForTier(KMCpuBenchmarkTierB);
}

+ (KMCpuBenchmarkRating *)rateIntelCore:(NSString *)name {
    if (KMRegexMatches(name, @"\\bcore\\s+ultra\\s+[579]\\s+2\\d{2}")) return KMRatingForTier(KMCpuBenchmarkTierS);
    if (KMRegexMatches(name, @"\\bcore\\s+ultra\\s+[3579]\\s+1\\d{2}")) return KMRatingForTier(KMCpuBenchmarkTierA);
    NSString *sku = KMRegexFirstGroup(name, @"\\bcore\\s+i[3579][ -](\\d{4,5})", 1);
    if (!sku || sku.length == 0) return nil;
    int gen = sku.length >= 5 ? [[sku substringToIndex:2] intValue] : [[sku substringToIndex:1] intValue];
    if (gen >= 13) return KMRatingForTier(KMCpuBenchmarkTierS);
    if (gen == 12) return KMRatingForTier(KMCpuBenchmarkTierA);
    if (gen >= 10) return KMRatingForTier(KMCpuBenchmarkTierB);
    if (gen >= 8) return KMRatingForTier(KMCpuBenchmarkTierC);
    return KMRatingForTier(KMCpuBenchmarkTierD);
}

+ (KMCpuBenchmarkRating *)rateAmdRyzen:(NSString *)name {
    NSString *trSku = KMRegexFirstGroup(name, @"\\b(?:ryzen\\s+)?threadripper(?:\\s+pro)?\\s+(\\d{4})", 1);
    if (trSku.length > 0) {
        int gen = [[trSku substringToIndex:1] intValue];
        if (gen >= 7) return KMRatingForTier(KMCpuBenchmarkTierS);
        if (gen >= 3) return KMRatingForTier(KMCpuBenchmarkTierA);
        return KMRatingForTier(KMCpuBenchmarkTierB);
    }
    NSString *sku = KMRegexFirstGroup(name, @"\\bryzen\\s+[3579]\\s+(?:pro\\s+)?(\\d{4,5})", 1);
    if (!sku || sku.length == 0) return nil;
    int gen = [[sku substringToIndex:1] intValue];
    if (gen >= 9 || gen == 7) return KMRatingForTier(KMCpuBenchmarkTierS);
    if (gen >= 5) return KMRatingForTier(KMCpuBenchmarkTierA);
    if (gen >= 3) return KMRatingForTier(KMCpuBenchmarkTierB);
    return KMRatingForTier(KMCpuBenchmarkTierC);
}

+ (KMCpuBenchmarkRating *)ratingForCpu:(NSString *)cpuName {
    NSString *name = [self normalizeQuery:cpuName];
    if (name.length == 0 || [name isEqualToString:@"-"]) {
        return KMRatingForTier(KMCpuBenchmarkTierUnknown);
    }

    KMCpuBenchmarkRating *matched = [self rateAmdEpyc:name]
        ?: [self rateIntelScalable:name]
        ?: [self rateIntelCore:name]
        ?: [self rateAmdRyzen:name];

    if (!matched) {
        NSArray *rules = @[
            @[@"\\b(?:xeon\\s+6|xeon\\s+[67]\\d{3}[ep])\\b", @(KMCpuBenchmarkTierS)],
            @[@"\\bxeon\\s+w[ -]?(?:24|34)\\d{2}\\b", @(KMCpuBenchmarkTierS)],
            @[@"\\bxeon\\s+w[ -]?(?:32|33)\\d{2}\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\bxeon\\s+w[ -]?(?:21|22)\\d{2}\\b", @(KMCpuBenchmarkTierB)],
            @[@"\\bxeon\\s+e[ -]?24\\d{2}\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\bxeon\\s+e[ -]?23\\d{2}\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\bxeon\\s+e[ -]?(?:21|22)\\d{2}\\b", @(KMCpuBenchmarkTierB)],
            @[@"\\bxeon\\s+d[ -]?27\\d{2}\\b", @(KMCpuBenchmarkTierB)],
            @[@"\\bxeon\\s+d[ -]?21\\d{2}\\b", @(KMCpuBenchmarkTierC)],
            @[@"\\bxeon\\s+d[ -]?15\\d{2}\\b", @(KMCpuBenchmarkTierD)],
            @[@"\\bxeon\\s+(?:e5|e7)[ -]?\\d{4}\\s+v4\\b", @(KMCpuBenchmarkTierC)],
            @[@"\\bxeon\\s+(?:e5|e7)[ -]?\\d{4}\\s+v3\\b", @(KMCpuBenchmarkTierD)],
            @[@"\\bxeon\\s+(?:e3|e5|e7)[ -]?\\d{4}(?:\\s+v[12])?\\b", @(KMCpuBenchmarkTierD)],
            @[@"\\b(?:epyc|xeon)\\b", @(KMCpuBenchmarkTierC)],
            @[@"\\bapple\\s+m[45](?:\\s+(?:pro|max|ultra))?\\b", @(KMCpuBenchmarkTierS)],
            @[@"\\bapple\\s+m3(?:\\s+(?:pro|max|ultra))?\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\bapple\\s+m2(?:\\s+(?:pro|max|ultra))?\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\bapple\\s+m1(?:\\s+(?:pro|max|ultra))?\\b", @(KMCpuBenchmarkTierB)],
            @[@"\\b(?:ampereone|graviton\\s*4|neoverse[ -]?v2)\\b", @(KMCpuBenchmarkTierS)],
            @[@"\\b(?:altra\\s+max|graviton\\s*3|neoverse[ -]?(?:v1|n2))\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\b(?:ampere\\s+altra|graviton\\s*2|neoverse[ -]?n1|kunpeng\\s*920)\\b", @(KMCpuBenchmarkTierB)],
            @[@"\\b(?:graviton|neoverse|thunderx|phytium|aarch64|armv8|armv9)\\b", @(KMCpuBenchmarkTierC)],
            @[@"\\bpower10\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\bpower9\\b", @(KMCpuBenchmarkTierB)],
            @[@"\\bpower8\\b", @(KMCpuBenchmarkTierC)],
            @[@"\\b(?:nvidia\\s+grace|cortex[ -]?x\\d+)\\b", @(KMCpuBenchmarkTierA)],
            @[@"\\b(?:intel\\s+)?n(?:50|95|97|100|150|200|250|300|305)\\b", @(KMCpuBenchmarkTierD)],
            @[@"\\b(?:celeron|pentium|atom|athlon|sempron|opteron|amd\\s+fx|core\\s+2)\\b", @(KMCpuBenchmarkTierD)],
            @[@"\\b(?:kvm64|qemu|virtual\\s+cpu|common\\s+kvm|generic\\s+cpu)\\b", @(KMCpuBenchmarkTierD)]
        ];
        KMCpuBenchmarkTier tier = KMCpuBenchmarkTierUnknown;
        for (NSArray *pair in rules) {
            if (KMRegexMatches(name, pair[0])) {
                tier = (KMCpuBenchmarkTier)[pair[1] integerValue];
                break;
            }
        }
        matched = KMRatingForTier(tier);
    }

    if (matched.tier == KMCpuBenchmarkTierUnknown) return matched;
    NSInteger idx = (NSInteger)matched.tier;
    NSArray *serverLabels = @[@"旗舰服务器级", @"高端服务器级", @"中端服务器级", @"入门服务器级", @"老旧服务器级"];
    NSArray *consumerLabels = @[@"旗舰消费级", @"高端消费级", @"中端消费级", @"入门消费级", @"老旧消费级"];
    NSArray *cloudLabels = @[@"旗舰云计算级", @"高端云计算级", @"云原生 ARM 级", @"入门 ARM 级", @"老旧 ARM 级"];

    if (KMRegexMatches(name, @"\\b(?:kvm64|qemu|virtual\\s+cpu|common\\s+kvm|generic\\s+cpu)\\b")) {
        matched.label = @"虚拟化通用";
    } else if (KMRegexMatches(name, @"\\b(?:(?:intel\\s+)?n(?:50|95|97|100|150|200|250|300|305)|celeron|pentium|atom)\\b")) {
        matched.label = @"入门低功耗级";
    } else if (KMRegexMatches(name, @"\\b(?:epyc|xeon|opteron|power\\d+)\\b")) {
        matched.label = serverLabels[(NSUInteger)idx];
    } else if (KMRegexMatches(name, @"\\b(?:ampere|ampereone|altra|graviton|neoverse|kunpeng|thunderx|phytium|nvidia\\s+grace|cortex|aarch64|armv[89])\\b")) {
        matched.label = cloudLabels[(NSUInteger)idx];
    } else if (KMRegexMatches(name, @"\\b(?:core(?:\\s+ultra)?|ryzen|threadripper|apple\\s+m\\d|celeron|pentium|atom|athlon|sempron|amd\\s+fx|intel\\s+n\\d+)\\b")) {
        matched.label = consumerLabels[(NSUInteger)idx];
    } else {
        matched.label = @"通用";
    }
    return matched;
}

@end
