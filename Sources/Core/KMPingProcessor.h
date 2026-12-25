#import <Foundation/Foundation.h>

@interface KMProcessedPingPoint : NSObject
@property (nonatomic, assign) NSTimeInterval time;
@property (nonatomic, assign) BOOL hasRaw;
@property (nonatomic, assign) double rawMs;
@property (nonatomic, assign) BOOL hasDisplay;
@property (nonatomic, assign) double displayMs;
@property (nonatomic, assign) BOOL isLoss;
@property (nonatomic, assign) BOOL isClamped;
@end

@interface KMPingProcessor : NSObject

/// Processes raw KMPingRecord array (`value < 0` = loss) with optional
/// MAD spike-clipping ("削峰平滑") and gap bridging ("断点连线").
+ (NSArray *)processRecords:(NSArray *)records
               smoothSpikes:(BOOL)smoothSpikes
                connectGaps:(BOOL)connectGaps
               windowRadius:(NSInteger)windowRadius;

@end
