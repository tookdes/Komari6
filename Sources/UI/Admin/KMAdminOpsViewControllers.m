#import "KMAdminOpsViewControllers.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMKomariModels.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"

#pragma mark - 1. Offline Notifications

@interface KMAdminOfflineNotifVC () <UIAlertViewDelegate>
@property (nonatomic, strong) NSDictionary *rulesByUuid;
@property (nonatomic, strong) KMOfflineNotificationRule *editingRule;
@end

@implementation KMAdminOfflineNotifVC

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"离线通知告警";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"测试推送"
                                         style:UIBarButtonItemStyleBordered
                                        target:self
                                        action:@selector(testPushTapped)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(reloadRules) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [self reloadRules];
}

- (void)reloadRules {
    [[KMClusterStore sharedStore].activeClient adminListOfflineNotifications:^(NSArray *rules, NSError *error) {
        [self.refreshControl endRefreshing];
        if (!error) {
            NSMutableDictionary *map = [NSMutableDictionary dictionary];
            for (KMOfflineNotificationRule *r in rules) {
                if (r.client.length > 0) map[r.client] = r;
            }
            self.rulesByUuid = map;
            [self.tableView reloadData];
        }
    }];
}

- (void)testPushTapped {
    [[KMClusterStore sharedStore].activeClient adminTestSendMessage:^(NSError *error) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:(error ? @"发送失败" : @"测试通知已发送")
                                                    message:(error ? error.localizedDescription : @"请检查配置的通知渠道（Telegram/Email/Webhook）")
                                                   delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
    }];
}

- (void)toggleRuleSwitch:(UISwitch *)sw {
    NSArray *nodes = [KMClusterStore sharedStore].nodes;
    if (sw.tag < 0 || sw.tag >= (NSInteger)nodes.count) return;
    KMNodeInfo *n = nodes[(NSUInteger)sw.tag];
    KMOfflineNotificationRule *rule = _rulesByUuid[n.uuid];
    if (!rule) {
        rule = [[KMOfflineNotificationRule alloc] init];
        rule.client = n.uuid;
        rule.gracePeriod = 180;
    }
    rule.enable = sw.on;
    [[KMClusterStore sharedStore].activeClient adminSaveOfflineNotification:rule completion:^(NSError *error) {
        if (error) {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"保存失败" message:error.localizedDescription delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
        }
        [self reloadRules];
    }];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == alertView.cancelButtonIndex || !_editingRule) return;
    NSInteger gp = MAX(0, [[alertView textFieldAtIndex:0].text integerValue]);
    _editingRule.gracePeriod = gp;
    KMOfflineNotificationRule *r = _editingRule;
    _editingRule = nil;
    [[KMClusterStore sharedStore].activeClient adminSaveOfflineNotification:r completion:^(NSError *error) {
        if (!error) [self reloadRules];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSArray *nodes = [KMClusterStore sharedStore].nodes;
    return nodes.count > 0 ? (NSInteger)nodes.count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    NSArray *nodes = [KMClusterStore sharedStore].nodes;
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    if (nodes.count == 0) {
        cell.textLabel.text = @"暂无节点";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    KMNodeInfo *n = nodes[(NSUInteger)indexPath.row];
    KMOfflineNotificationRule *rule = _rulesByUuid[n.uuid];
    cell.imageView.image = [KMFlagBadge flagImageForRegion:n.regionCode size:CGSizeMake(20, 14)];
    cell.textLabel.text = n.name.length ? n.name : n.uuid;
    cell.textLabel.font = [KMTheme boldFont:14.0f];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"宽限期 %ld 秒 · 点按修改宽限时间",
                                 (long)(rule ? rule.gracePeriod : 180)];
    cell.detailTextLabel.font = [KMTheme regularFont:11.5f];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
    sw.on = rule ? rule.enable : NO;
    sw.tag = indexPath.row;
    [sw addTarget:self action:@selector(toggleRuleSwitch:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray *nodes = [KMClusterStore sharedStore].nodes;
    if (indexPath.row >= (NSInteger)nodes.count) return;
    KMNodeInfo *n = nodes[(NSUInteger)indexPath.row];
    KMOfflineNotificationRule *rule = _rulesByUuid[n.uuid];
    if (!rule) {
        rule = [[KMOfflineNotificationRule alloc] init];
        rule.client = n.uuid;
        rule.enable = NO;
        rule.gracePeriod = 180;
    }
    _editingRule = rule;
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:[NSString stringWithFormat:@"%@ 宽限期 (秒)", n.name]
                                                message:@"节点掉线超过多少秒后触发告警"
                                               delegate:self
                                      cancelButtonTitle:@"取消"
                                      otherButtonTitles:@"保存", nil];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    [av textFieldAtIndex:0].keyboardType = UIKeyboardTypeNumberPad;
    [av textFieldAtIndex:0].text = [NSString stringWithFormat:@"%ld", (long)rule.gracePeriod];
    [av show];
}

@end

#pragma mark - 2. Audit Logs

@interface KMAdminLogsVC () <UISearchBarDelegate>
@property (nonatomic, strong) NSMutableArray *logs;
@property (nonatomic, assign) NSInteger page;
@property (nonatomic, assign) NSInteger total;
@property (nonatomic, copy) NSString *msgTypeFilter;
@property (nonatomic, copy) NSString *searchText;
@property (nonatomic, strong) UISegmentedControl *typeSeg;
@property (nonatomic, strong) UISearchBar *searchBar;
@end

@implementation KMAdminLogsVC

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"安全审计日志";
        _logs = [NSMutableArray array];
        _page = 1;
        _msgTypeFilter = @"";
        _searchText = @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];

    CGFloat w = self.tableView.bounds.size.width;
    UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 84)];
    hdr.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    _searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, w, 44)];
    _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _searchBar.placeholder = @"搜索日志消息、IP 或 UUID";
    _searchBar.delegate = self;
    [theme applyToSearchBar:_searchBar];
    [hdr addSubview:_searchBar];

    _typeSeg = [[UISegmentedControl alloc] initWithItems:@[@"全部", @"login", @"warn", @"error", @"exec"]];
    _typeSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    _typeSeg.tintColor = theme.navTintColor;
    _typeSeg.selectedSegmentIndex = 0;
    _typeSeg.frame = CGRectMake(10, 48, w - 20, 29);
    _typeSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_typeSeg addTarget:self action:@selector(filterChanged) forControlEvents:UIControlEventValueChanged];
    [hdr addSubview:_typeSeg];
    self.tableView.tableHeaderView = hdr;

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(resetAndLoad) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [self resetAndLoad];
}

- (void)filterChanged {
    NSArray *types = @[@"", @"login", @"warn", @"error", @"exec"];
    _msgTypeFilter = types[(NSUInteger)_typeSeg.selectedSegmentIndex];
    [self resetAndLoad];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    _searchText = KMTrim(searchBar.text);
    [self resetAndLoad];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    if (searchText.length == 0 && _searchText.length > 0) {
        _searchText = @"";
        [self resetAndLoad];
    }
}

- (void)resetAndLoad {
    _page = 1;
    [_logs removeAllObjects];
    [self fetchPage:1];
}

- (void)fetchPage:(NSInteger)page {
    [[KMClusterStore sharedStore].activeClient adminGetLogsPage:page
                                                          limit:25
                                                        msgType:_msgTypeFilter
                                                          query:_searchText
                                                     completion:^(NSArray *logs, NSInteger total, NSError *error) {
        [self.refreshControl endRefreshing];
        if (!error && logs) {
            if (page == 1) [self.logs removeAllObjects];
            [self.logs addObjectsFromArray:logs];
            self.page = page;
            self.total = total;
            [self.tableView reloadData];
        }
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (_logs.count == 0) return 1;
    return (NSInteger)_logs.count + ((NSInteger)_logs.count < _total ? 1 : 0);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [theme styleGroupedCell:cell];

    if (_logs.count == 0) {
        cell.textLabel.text = @"暂无审计日志记录";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    if (indexPath.row >= (NSInteger)_logs.count) {
        cell.textLabel.text = [NSString stringWithFormat:@"加载更多 (%ld / %ld)", (long)_logs.count, (long)_total];
        cell.textLabel.textColor = theme.accentColor;
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        return cell;
    }

    KMAuditLogEntry *e = _logs[(NSUInteger)indexPath.row];
    cell.textLabel.text = e.message.length ? e.message : [NSString stringWithFormat:@"[%@]", e.msgType];
    cell.textLabel.font = [KMTheme boldFont:13.0f];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@ · %@",
                                 e.msgType.length ? [e.msgType uppercaseString] : @"INFO",
                                 e.ip.length ? e.ip : @"—",
                                 KMFormatLocalTime(e.time, @"MM-dd HH:mm:ss")];
    cell.detailTextLabel.font = [KMTheme monoFont:11.0f];
    if (KMStringContainsCI(e.msgType, @"err") || KMStringContainsCI(e.msgType, @"warn")) {
        cell.textLabel.textColor = theme.amberColor;
    }
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 0.0f;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [_searchBar resignFirstResponder];
    if (_logs.count == 0) return;
    if (indexPath.row >= (NSInteger)_logs.count) {
        [self fetchPage:_page + 1];
        return;
    }
    KMAuditLogEntry *e = _logs[(NSUInteger)indexPath.row];
    NSString *msg = [NSString stringWithFormat:@"类型: %@\n时间: %@\nIP: %@\nUUID: %@\n\n%@",
                     e.msgType ?: @"-",
                     KMFormatLocalTime(e.time, @"yyyy-MM-dd HH:mm:ss"),
                     e.ip ?: @"-",
                     e.uuid ?: @"-",
                     e.message ?: @""];
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:[NSString stringWithFormat:@"日志 #%ld", (long)e.logId]
                                                message:msg delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
    [av show];
}

@end

#pragma mark - 3. Active Sessions

@interface KMAdminSessionsVC () <UIAlertViewDelegate>
@property (nonatomic, copy) NSString *currentToken;
@property (nonatomic, strong) NSArray *sessions;
@end

@implementation KMAdminSessionsVC

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"在线登录会话";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"全部注销"
                                         style:UIBarButtonItemStyleBordered
                                        target:self
                                        action:@selector(revokeAllTapped)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(reloadSessions) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [self reloadSessions];
}

- (void)reloadSessions {
    [[KMClusterStore sharedStore].activeClient adminGetSessions:^(NSString *currentSession, NSArray *sessions, NSError *error) {
        [self.refreshControl endRefreshing];
        if (!error) {
            self.currentToken = currentSession;
            self.sessions = sessions ?: @[];
            [self.tableView reloadData];
        }
    }];
}

- (void)revokeAllTapped {
    UIAlertView *confirm = [[UIAlertView alloc] initWithTitle:@"全部下线确认"
                                                     message:@"将注销当前账户下的所有在线会话（含当前客户端），需要重新登录。"
                                                    delegate:self
                                           cancelButtonTitle:@"取消"
                                           otherButtonTitles:@"全部注销", nil];
    [confirm show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == alertView.cancelButtonIndex) return;
    [[KMClusterStore sharedStore].activeClient adminDeleteAllSessions:^(NSError *error) {
        if (!error) {
            [self reloadSessions];
            [[KMClusterStore sharedStore] refreshAll:NO];
        }
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _sessions.count > 0 ? (NSInteger)_sessions.count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (_sessions.count == 0) {
        cell.textLabel.text = @"暂无活跃会话";
        return cell;
    }

    KMAdminSession *s = _sessions[(NSUInteger)indexPath.row];
    BOOL isCurrent = _currentToken.length > 0 && [s.session isEqualToString:_currentToken];
    cell.textLabel.text = [NSString stringWithFormat:@"%@%@ (%@)",
                           isCurrent ? @"★ 当前 · " : @"",
                           s.loginMethod.length ? s.loginMethod : @"Session",
                           s.maskedToken];
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    if (isCurrent) cell.textLabel.textColor = theme.greenColor;

    cell.detailTextLabel.text = [NSString stringWithFormat:@"IP %@ · %@ · UA %@",
                                 s.latestIp.length ? s.latestIp : (s.ip ?: @"—"),
                                 KMFormatLocalTime(s.latestOnline > 0 ? s.latestOnline : s.createdAt, @"MM-dd HH:mm"),
                                 s.userAgent ?: @"-"];
    cell.detailTextLabel.font = [KMTheme regularFont:11.0f];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return _sessions.count > 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return @"注销";
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete || indexPath.row >= (NSInteger)_sessions.count) return;
    KMAdminSession *s = _sessions[(NSUInteger)indexPath.row];
    [[KMClusterStore sharedStore].activeClient adminDeleteSession:s.session completion:^(NSError *error) {
        if (!error) [self reloadSessions];
    }];
}

@end
