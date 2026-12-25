#import <UIKit/UIKit.h>
#import "KMKomariModels.h"

@interface KMServerCardCell : UITableViewCell

@property (nonatomic, copy) void (^onTodayTrafficTapped)(KMNodeInfo *node);

+ (CGFloat)heightForBundle:(KMNodeBundle *)bundle
              todayTraffic:(KMNodeDailyTraffic *)todayTraffic
              width:(CGFloat)width;

- (void)configureWithBundle:(KMNodeBundle *)bundle
               todayTraffic:(KMNodeDailyTraffic *)todayTraffic;

@end
