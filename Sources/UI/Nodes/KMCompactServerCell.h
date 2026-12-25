#import <UIKit/UIKit.h>
#import "KMKomariModels.h"

@interface KMCompactServerCell : UITableViewCell

+ (CGFloat)rowHeight;
- (void)configureWithBundle:(KMNodeBundle *)bundle;

@end
