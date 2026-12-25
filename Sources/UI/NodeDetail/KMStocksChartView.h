#import <UIKit/UIKit.h>

@interface KMChartSeriesPoint : NSObject
@property (nonatomic, assign) NSTimeInterval time;
@property (nonatomic, assign) BOOL valid;
@property (nonatomic, assign) double value;
@property (nonatomic, assign) BOOL clamped;
@property (nonatomic, assign) double rawValue;
@end

@interface KMChartSeries : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, assign) BOOL fillArea;
@property (nonatomic, strong) NSArray *points; // KMChartSeriesPoint*
@end

typedef NSString *(^KMChartValueFormatter)(double value);

@interface KMStocksChartView : UIView

@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, copy) NSString *subtitleText;
@property (nonatomic, strong) NSArray *seriesList; // KMChartSeries*
@property (nonatomic, assign) NSTimeInterval minTime;
@property (nonatomic, assign) NSTimeInterval maxTime;
@property (nonatomic, assign) double forcedMinY;
@property (nonatomic, assign) BOOL hasForcedMinY;
@property (nonatomic, assign) double forcedMaxY;
@property (nonatomic, assign) BOOL hasForcedMaxY;
@property (nonatomic, copy) KMChartValueFormatter valueFormatter;
@property (nonatomic, readonly) BOOL isTrackingTouch;

@end
