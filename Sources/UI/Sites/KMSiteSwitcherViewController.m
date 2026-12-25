#import "KMSiteSwitcherViewController.h"
#import "KMSiteEditorViewController.h"
#import "KMClusterStore.h"
#import "KMTheme.h"
#import "KMChromeViews.h"

@implementation KMSiteSwitcherViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"切换面板站点";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];

    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithTitle:@"关闭"
                                             style:UIBarButtonItemStyleBordered
                                            target:self
                                            action:@selector(closeTapped)];
    }
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(addTapped)];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reloadSites)
                                                 name:KMServersDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    [self.tableView reloadData];
}

- (void)reloadSites {
    [self.tableView reloadData];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)addTapped {
    KMSiteEditorViewController *editor = [[KMSiteEditorViewController alloc] initWithProfile:nil];
    [self.navigationController pushViewController:editor animated:YES];
}

#pragma mark - Table DataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSUInteger count = [KMClusterStore sharedStore].servers.count;
    return count > 0 ? (NSInteger)count : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"已保存的 Komari 面板";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"点按站点立即切换监控面板；点按右侧蓝色箭头可编辑认证信息，左滑可删除站点。";
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return [KMClusterStore sharedStore].servers.count > 0 ? 58.0f : 64.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    NSArray *servers = [KMClusterStore sharedStore].servers;
    if (servers.count == 0) {
        static NSString *emptyId = @"KMEmptySiteCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:emptyId];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:emptyId];
        }
        [theme styleGroupedCell:cell];
        cell.textLabel.text = @"尚未配置站点 · 点按这里新增面板";
        cell.textLabel.textColor = theme.accentColor;
        cell.textLabel.font = [KMTheme boldFont:14.0f];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    static NSString *cellId = @"KMSiteCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
    }
    [theme styleGroupedCell:cell];

    KMServerProfile *profile = servers[(NSUInteger)indexPath.row];
    BOOL isActive = [profile.serverId isEqualToString:[KMClusterStore sharedStore].activeServerId];

    cell.textLabel.text = [NSString stringWithFormat:@"%@%@",
                           isActive ? @"● " : @"",
                           [profile displayTitle]];
    cell.textLabel.font = [KMTheme boldFont:15.0f];
    cell.textLabel.textColor = isActive ? theme.accentColor : theme.textPrimary;

    NSString *verPart = profile.lastServerVersion.length > 0
        ? [NSString stringWithFormat:@" · v%@", profile.lastServerVersion]
        : @"";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@ · %@%@",
                                 [profile hostLabel],
                                 [profile authBadgeLabel],
                                 [KMServerProfile labelForTransportMode:profile.transportMode],
                                 verPart];
    cell.detailTextLabel.font = [KMTheme regularFont:11.5f];
    cell.detailTextLabel.textColor = theme.textSecondary;

    cell.accessoryType = UITableViewCellAccessoryDetailDisclosureButton;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray *servers = [KMClusterStore sharedStore].servers;
    if (servers.count == 0) {
        [self addTapped];
        return;
    }
    KMServerProfile *profile = servers[(NSUInteger)indexPath.row];
    [[KMClusterStore sharedStore] selectServer:profile.serverId];
    if (self.navigationController.viewControllers.firstObject == self) {
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

- (void)tableView:(UITableView *)tableView accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)indexPath {
    NSArray *servers = [KMClusterStore sharedStore].servers;
    if (indexPath.row >= (NSInteger)servers.count) return;
    KMServerProfile *profile = servers[(NSUInteger)indexPath.row];
    KMSiteEditorViewController *editor = [[KMSiteEditorViewController alloc] initWithProfile:profile];
    [self.navigationController pushViewController:editor animated:YES];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return [KMClusterStore sharedStore].servers.count > 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return @"删除";
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSArray *servers = [KMClusterStore sharedStore].servers;
    if (indexPath.row < (NSInteger)servers.count) {
        KMServerProfile *profile = servers[(NSUInteger)indexPath.row];
        [[KMClusterStore sharedStore] deleteServer:profile.serverId];
    }
}

@end
