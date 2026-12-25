#import <UIKit/UIKit.h>
#import "KMKomariModels.h"
#import "KMGroupedTableViewController.h"

@interface KMTodayTrafficViewController : KMGroupedTableViewController

+ (void)presentFrom:(UIViewController *)host forNode:(KMNodeInfo *)node;
- (instancetype)initWithNode:(KMNodeInfo *)node;

@end
