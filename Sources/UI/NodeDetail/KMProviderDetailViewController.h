#import <UIKit/UIKit.h>
#import "KMKomariModels.h"
#import "KMProviderService.h"
#import "KMGroupedTableViewController.h"

@interface KMProviderDetailViewController : KMGroupedTableViewController

- (instancetype)initWithNode:(KMNodeInfo *)node metadata:(KMNodeProviderMetadata *)metadata;

@end
