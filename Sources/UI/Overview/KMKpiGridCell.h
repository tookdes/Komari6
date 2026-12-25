#import <UIKit/UIKit.h>

@interface KMKpiGridCell : UITableViewCell

@property (nonatomic, copy) void (^onFirstTileTapped)(void);
@property (nonatomic, copy) void (^onStabilityTileTapped)(void);

+ (CGFloat)rowHeight;
- (void)reloadDataFromStore;

@end
