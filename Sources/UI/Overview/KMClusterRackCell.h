#import <UIKit/UIKit.h>
#import "KMKomariModels.h"

@interface KMClusterRackCell : UITableViewCell

@property (nonatomic, copy) void (^onSelectNode)(KMNodeInfo *node);

+ (CGFloat)heightForNodeCount:(NSInteger)nodeCount;
- (void)reloadFromStore;

@end
