#import "KMPingProcessor.h"
#import "KMKomariModels.h"
#include <math.h>
#include <stdlib.h>

@implementation KMProcessedPingPoint
@end

static int km_cmp_double(const void *a, const void *b) {
    double da = *(const double *)a;
    double db = *(const double *)b;
    if (da < db) return -1;
    if (da > db) return 1;
    return 0;
}

static double km_median_sorted(const double *vals, NSUInteger n) {
    if (n == 0) return 0;
    NSUInteger mid = n / 2;
    if (n % 2 == 1) return vals[mid];
    return (vals[mid - 1] + vals[mid]) * 0.5;
}

static double km_mad(const double *vals, NSUInteger n, double med) {
    if (n == 0) return 0;
    double *devs = (double *)malloc(n * sizeof(double));
    if (!devs) return 0;
    for (NSUInteger i = 0; i < n; i++) devs[i] = fabs(vals[i] - med);
    qsort(devs, n, sizeof(double), km_cmp_double);
    double out = km_median_sorted(devs, n);
    free(devs);
    return out;
}

@implementation KMPingProcessor

+ (NSArray *)processRecords:(NSArray *)records
               smoothSpikes:(BOOL)smoothSpikes
                connectGaps:(BOOL)connectGaps
               windowRadius:(NSInteger)windowRadius {
    if (records.count == 0) return @[];
    if (windowRadius <= 0) windowRadius = 4;

    NSArray *sorted = [records sortedArrayUsingComparator:^NSComparisonResult(KMPingRecord *a, KMPingRecord *b) {
        if (a.time < b.time) return NSOrderedAscending;
        if (a.time > b.time) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    NSUInteger n = sorted.count;
    double *rawVals = (double *)malloc(n * sizeof(double));
    double *validSorted = (double *)malloc(n * sizeof(double));
    double *clamped = (double *)malloc(n * sizeof(double));
    double *smoothed = (double *)malloc(n * sizeof(double));
    uint8_t *isLoss = (uint8_t *)calloc(n, 1);
    uint8_t *isClamped = (uint8_t *)calloc(n, 1);

    NSUInteger validCount = 0;
    for (NSUInteger i = 0; i < n; i++) {
        KMPingRecord *r = sorted[i];
        if (r.value < 0) {
            isLoss[i] = 1;
            rawVals[i] = -1.0;
        } else {
            rawVals[i] = (double)r.value;
            validSorted[validCount++] = rawVals[i];
        }
    }

    NSMutableArray *out = [NSMutableArray arrayWithCapacity:n];
    if (validCount == 0) {
        for (NSUInteger i = 0; i < n; i++) {
            KMPingRecord *r = sorted[i];
            KMProcessedPingPoint *pt = [[KMProcessedPingPoint alloc] init];
            pt.time = r.time;
            pt.isLoss = YES;
            [out addObject:pt];
        }
        free(rawVals); free(validSorted); free(clamped); free(smoothed); free(isLoss); free(isClamped);
        return out;
    }

    qsort(validSorted, validCount, sizeof(double), km_cmp_double);
    double globalMed = km_median_sorted(validSorted, validCount);
    double globalMad = km_mad(validSorted, validCount, globalMed);

    double *neigh = (double *)malloc((size_t)(windowRadius * 2 + 1) * sizeof(double));
    for (NSUInteger i = 0; i < n; i++) {
        if (isLoss[i]) {
            clamped[i] = -1.0;
            continue;
        }
        double v = rawVals[i];
        if (!smoothSpikes) {
            clamped[i] = v;
            continue;
        }
        NSInteger start = MAX((NSInteger)0, (NSInteger)i - windowRadius);
        NSInteger end = MIN((NSInteger)n - 1, (NSInteger)i + windowRadius);
        NSUInteger nc = 0;
        for (NSInteger j = start; j <= end; j++) {
            if (!isLoss[j]) neigh[nc++] = rawVals[j];
        }
        double med = globalMed;
        double mad = globalMad;
        if (nc >= 3) {
            qsort(neigh, nc, sizeof(double), km_cmp_double);
            med = km_median_sorted(neigh, nc);
            mad = km_mad(neigh, nc, med);
        }
        double robustScale = mad * 1.4826;
        double allowance = fmax(3.2 * robustScale, fmax(med * 0.55, 30.0));
        double cap = med + allowance;
        if (v > cap && cap > 0) {
            clamped[i] = cap;
            isClamped[i] = 1;
        } else {
            clamped[i] = v;
        }
    }
    free(neigh);

    for (NSUInteger i = 0; i < n; i++) {
        if (isLoss[i]) {
            smoothed[i] = -1.0;
            continue;
        }
        double cur = clamped[i];
        if (!smoothSpikes) {
            smoothed[i] = cur;
            continue;
        }
        double weighted = cur * 0.6;
        double weightSum = 0.6;
        if (i > 0 && !isLoss[i - 1]) {
            weighted += clamped[i - 1] * 0.2;
            weightSum += 0.2;
        }
        if (i + 1 < n && !isLoss[i + 1]) {
            weighted += clamped[i + 1] * 0.2;
            weightSum += 0.2;
        }
        smoothed[i] = weighted / weightSum;
    }

    for (NSUInteger i = 0; i < n; i++) {
        if (isLoss[i] && connectGaps) continue;
        KMPingRecord *r = sorted[i];
        KMProcessedPingPoint *pt = [[KMProcessedPingPoint alloc] init];
        pt.time = r.time;
        pt.isLoss = (isLoss[i] != 0);
        pt.isClamped = (isClamped[i] != 0);
        if (!pt.isLoss) {
            pt.hasRaw = YES;
            pt.rawMs = rawVals[i];
            pt.hasDisplay = YES;
            pt.displayMs = smoothed[i];
        }
        [out addObject:pt];
    }

    free(rawVals); free(validSorted); free(clamped); free(smoothed); free(isLoss); free(isClamped);
    return out;
}

@end
