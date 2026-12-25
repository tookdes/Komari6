#import <UIKit/UIKit.h>
#import "KMServerProfile.h"
#import "KMGroupedTableViewController.h"

@interface KMSiteEditorViewController : KMGroupedTableViewController

@property (nonatomic, copy) void (^onCompleted)(KMServerProfile *savedProfile);

- (instancetype)initWithProfile:(KMServerProfile *)profile;
- (instancetype)initWithProfile:(KMServerProfile *)profile preferredAuthMode:(KMAuthMode)authMode;

@end
