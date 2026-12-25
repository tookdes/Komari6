#import "KMAppDelegate.h"
#import "KMOverviewViewController.h"
#import "KMNodesViewController.h"
#import "KMAdminHubViewController.h"
#import "KMSettingsViewController.h"
#import "KMClusterStore.h"
#import "KMTheme.h"
#import <openssl/ssl.h>
#import <QuartzCore/QuartzCore.h>

@interface KMAppDelegate () {
    UITabBarController *_tabController;
    UINavigationController *_nodesNav;
    UILabel *_bannerLabel;
}
@end

@implementation KMAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    (void)launchOptions;

    SSL_library_init();

    // Initialize shared store before building controllers so cached snapshots load immediately
    KMClusterStore *store = [KMClusterStore sharedStore];
    application.idleTimerDisabled = store.settings.dockAlwaysOn;

    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.backgroundColor = [KMTheme current].canvasColor;

    KMOverviewViewController *overview = [[KMOverviewViewController alloc] init];
    KMNodesViewController *nodes = [[KMNodesViewController alloc] init];
    KMAdminHubViewController *admin = [[KMAdminHubViewController alloc] init];
    KMSettingsViewController *settings = [[KMSettingsViewController alloc] init];

    NSArray *vcs = @[overview, nodes, admin, settings];
    NSArray *titles = @[@"总览", @"节点", @"运维", @"设置"];
    NSArray *icons = @[@"tab_overview", @"tab_nodes", @"tab_admin", @"tab_settings"];
    NSMutableArray *navs = [NSMutableArray arrayWithCapacity:4];

    for (NSUInteger i = 0; i < vcs.count; i++) {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vcs[i]];
        [[KMTheme current] applyToNavigationBar:nav.navigationBar];
        nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:titles[i]
                                                       image:[UIImage imageNamed:icons[i]]
                                                         tag:(NSInteger)i];
        if (i == 1) _nodesNav = nav;
        [navs addObject:nav];
    }

    _tabController = [[UITabBarController alloc] init];
    _tabController.viewControllers = navs;
    [[KMTheme current] applyToTabBar:_tabController.tabBar];

    self.window.rootViewController = _tabController;
    [self.window makeKeyAndVisible];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applySettingsAndTheme)
                                                 name:KMSettingsDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(updateBadges)
                                                 name:KMClusterStateDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(showForegroundAlert:)
                                                 name:@"KMForegroundAlertNotification"
                                               object:nil];

    [self updateBadges];
    [store setAppForeground:YES];
    return YES;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applySettingsAndTheme {
    KMClusterStore *store = [KMClusterStore sharedStore];
    [UIApplication sharedApplication].idleTimerDisabled = store.settings.dockAlwaysOn;

    KMTheme *theme = [KMTheme current];
    self.window.backgroundColor = theme.canvasColor;
    [theme applyToTabBar:_tabController.tabBar];
    for (UINavigationController *nav in _tabController.viewControllers) {
        [theme applyToNavigationBar:nav.navigationBar];
    }
}

- (void)updateBadges {
    NSInteger off = [KMClusterStore sharedStore].offlineCount;
    _nodesNav.tabBarItem.badgeValue = (off > 0) ? [NSString stringWithFormat:@"%ld", (long)off] : nil;
}

- (void)showForegroundAlert:(NSNotification *)note {
    NSString *title = note.userInfo[@"title"];
    if (title.length == 0 || !self.window) return;
    [_bannerLabel removeFromSuperview];
    CGFloat w = self.window.bounds.size.width;
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 24, w - 24, 34)];
    lbl.backgroundColor = [UIColor colorWithRed:0.68f green:0.12f blue:0.18f alpha:0.94f];
    lbl.textColor = [UIColor whiteColor];
    lbl.font = [KMTheme boldFont:12.0f];
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.text = [@"⚠ " stringByAppendingString:title];
    lbl.layer.cornerRadius = 7.0f;
    lbl.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.35f].CGColor;
    lbl.layer.borderWidth = 1.0f;
    lbl.layer.masksToBounds = YES;
    _bannerLabel = lbl;
    [self.window addSubview:lbl];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self->_bannerLabel == lbl) {
            [UIView animateWithDuration:0.25 animations:^{
                lbl.alpha = 0.0f;
            } completion:^(BOOL finished) {
                [lbl removeFromSuperview];
                if (self->_bannerLabel == lbl) self->_bannerLabel = nil;
            }];
        }
    });
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    (void)application;
    [[KMClusterStore sharedStore] setAppForeground:NO];
}

- (void)applicationWillEnterForeground:(UIApplication *)application {
    (void)application;
    [self applySettingsAndTheme];
    [[KMClusterStore sharedStore] setAppForeground:YES];
}

@end
