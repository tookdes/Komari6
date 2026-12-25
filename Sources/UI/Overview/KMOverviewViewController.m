#import "KMOverviewViewController.h"
#import "KMKpiGridCell.h"
#import "KMClusterRackCell.h"
#import "KMOverviewSheets.h"
#import "KMServerCardCell.h"
#import "KMTodayTrafficViewController.h"
#import "KMNodeDetailViewController.h"
#import "KMSiteSwitcherViewController.h"
#import "KMSiteEditorViewController.h"
#import "KMClusterStore.h"
#import "KMFormatters.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMChromeViews.h"

typedef NS_ENUM(NSInteger, KMOverviewRowKind) {
    KMOverviewRowOnboarding = 0,
    KMOverviewRowPrivateLock,
    KMOverviewRowGreeting,
    KMOverviewRowExpiryAlert,
    KMOverviewRowErrorBanner,
    KMOverviewRowKpiGrid,
    KMOverviewRowRack,
    KMOverviewRowRegionFilter,
    KMOverviewRowNodeCard,
    KMOverviewRowViewAllBtn
};

@interface KMOverviewViewController ()
@property (nonatomic, strong) KMNavTitleView *navTitleView;
@property (nonatomic, copy) NSString *previewRegion;
@property (nonatomic, assign) BOOL previewOfflineOnly;
@property (nonatomic, strong) NSMutableArray *rowSpecs;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation KMOverviewViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"总览";
        _rowSpecs = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;

    _navTitleView = [[KMNavTitleView alloc] initWithFrame:CGRectMake(0, 0, 200, 36)];
    [_navTitleView addTarget:self action:@selector(openSiteSwitcher) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = _navTitleView;

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                      target:self
                                                      action:@selector(manualRefresh)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(manualRefresh) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(stateChanged)
                                                 name:KMClusterStateDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeChanged)
                                                 name:KMSettingsDidChangeNotification
                                               object:nil];
    [self rebuildRowsAndReload];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self themeChanged];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.tableView.bounds.size.width;
    if (fabs(w - _lastLayoutWidth) > 0.5f) {
        _lastLayoutWidth = w;
        [self.tableView reloadData];
    }
}

- (void)themeChanged {
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];
    [self.tableView reloadData];
}

- (void)stateChanged {
    [self.refreshControl endRefreshing];
    [self rebuildRowsAndReload];
}

- (void)manualRefresh {
    [[KMClusterStore sharedStore] refreshAll:YES];
}

- (void)openSiteSwitcher {
    KMSiteSwitcherViewController *svc = [[KMSiteSwitcherViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:svc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)openAddSiteWithAuth:(KMAuthMode)auth {
    KMServerProfile *active = [KMClusterStore sharedStore].activeServer;
    KMSiteEditorViewController *editor = [[KMSiteEditorViewController alloc] initWithProfile:active preferredAuthMode:auth];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)rebuildRowsAndReload {
    KMClusterStore *store = [KMClusterStore sharedStore];
    KMTheme *theme = [KMTheme current];
    KMServerProfile *srv = store.activeServer;

    // Update top nav title view
    if (!srv) {
        [_navTitleView updateWithTitle:@"Komari 运维面板" subtitle:@"点按添加站点" dotColor:theme.amberColor];
    } else {
        NSString *tName = store.publicInfo.sitename.length > 0 ? store.publicInfo.sitename : [srv displayTitle];
        NSString *tMode = @"待机";
        UIColor *dot = theme.amberColor;
        switch (store.transport) {
            case KMActiveTransportRpc2Polling:
                tMode = store.isFromCache ? @"本地快照" : @"RPC2 实时";
                dot = store.isFromCache ? theme.amberColor : theme.greenColor;
                break;
            case KMActiveTransportRpc2WebSocket:
                tMode = @"WS 实时流";
                dot = theme.cyanColor;
                break;
            case KMActiveTransportReconnecting:
                tMode = @"断线重连中";
                dot = theme.amberColor;
                break;
            default:
                tMode = store.isInitialLoading ? @"正在握手..." : (store.needsAuth ? @"等待认证" : @"就绪");
                dot = store.needsAuth ? theme.redColor : theme.amberColor;
                break;
        }
        NSString *sub = [NSString stringWithFormat:@"%@ · %ld/%ld 在线", tMode, (long)store.onlineCount, (long)store.totalCount];
        [_navTitleView updateWithTitle:tName subtitle:sub dotColor:dot];
    }

    [_rowSpecs removeAllObjects];

    if (!srv) {
        [_rowSpecs addObject:@{@"kind": @(KMOverviewRowOnboarding)}];
        [self.tableView reloadData];
        return;
    }

    [_rowSpecs addObject:@{@"kind": @(KMOverviewRowGreeting)}];

    if (store.errorMessage.length > 0) {
        [_rowSpecs addObject:@{@"kind": @(KMOverviewRowErrorBanner), @"msg": store.errorMessage}];
    }

    if (store.needsAuth && store.nodes.count == 0) {
        [_rowSpecs addObject:@{@"kind": @(KMOverviewRowPrivateLock)}];
        [self.tableView reloadData];
        return;
    }

    NSArray *expNodes = [store expiringNodes];
    if (expNodes.count > 0) {
        [_rowSpecs addObject:@{@"kind": @(KMOverviewRowExpiryAlert), @"count": @(expNodes.count)}];
    }

    [_rowSpecs addObject:@{@"kind": @(KMOverviewRowKpiGrid)}];
    [_rowSpecs addObject:@{@"kind": @(KMOverviewRowRack)}];
    [_rowSpecs addObject:@{@"kind": @(KMOverviewRowRegionFilter)}];

    NSArray *filtered = [store bundlesFilteredByRegion:_previewRegion
                                          onlineFilter:_previewOfflineOnly ? KMOnlineFilterOffline : KMOnlineFilterAll
                                                search:nil
                                             sortField:KMNodeSortWeight
                                             ascending:YES];
    NSInteger previewCap = MIN(6, (NSInteger)filtered.count);
    for (NSInteger i = 0; i < previewCap; i++) {
        [_rowSpecs addObject:@{@"kind": @(KMOverviewRowNodeCard), @"bundle": filtered[(NSUInteger)i]}];
    }
    if ((NSInteger)filtered.count > 0) {
        [_rowSpecs addObject:@{@"kind": @(KMOverviewRowViewAllBtn), @"total": @(store.totalCount)}];
    }

    [self.tableView reloadData];
}

#pragma mark - Table DataSource

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 0.0f;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_rowSpecs.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *spec = _rowSpecs[(NSUInteger)indexPath.row];
    KMOverviewRowKind kind = (KMOverviewRowKind)[spec[@"kind"] integerValue];
    switch (kind) {
        case KMOverviewRowOnboarding: return 270.0f;
        case KMOverviewRowPrivateLock: return 196.0f;
        case KMOverviewRowGreeting: return 54.0f;
        case KMOverviewRowExpiryAlert: return 46.0f;
        case KMOverviewRowErrorBanner: return 48.0f;
        case KMOverviewRowKpiGrid: return [KMKpiGridCell rowHeight];
        case KMOverviewRowRack: return [KMClusterRackCell heightForNodeCount:[KMClusterStore sharedStore].totalCount];
        case KMOverviewRowRegionFilter: return 40.0f;
        case KMOverviewRowNodeCard: {
            KMNodeBundle *b = spec[@"bundle"];
            KMNodeDailyTraffic *tt = [KMClusterStore sharedStore].todayTraffic[b.info.uuid];
            return [KMServerCardCell heightForBundle:b todayTraffic:tt width:tableView.bounds.size.width];
        }
        case KMOverviewRowViewAllBtn: return 62.0f;
    }
    return 44.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *spec = _rowSpecs[(NSUInteger)indexPath.row];
    KMOverviewRowKind kind = (KMOverviewRowKind)[spec[@"kind"] integerValue];
    KMTheme *theme = [KMTheme current];
    KMClusterStore *store = [KMClusterStore sharedStore];
    CGFloat w = tableView.bounds.size.width;

    if (kind == KMOverviewRowOnboarding) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(14, 24, w - 28, 224)];
        card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        card.backgroundColor = theme.isDark ? theme.cardBottomColor : [UIColor whiteColor];
        card.layer.cornerRadius = 10.0f;
        card.layer.borderColor = theme.cardBorderColor.CGColor;
        card.layer.borderWidth = 1.0f;
        card.layer.shadowColor = [UIColor blackColor].CGColor;
        card.layer.shadowOpacity = 0.14f;
        card.layer.shadowOffset = CGSizeMake(0, 2);
        card.layer.shadowRadius = 4.0f;

        UILabel *h1 = [[UILabel alloc] initWithFrame:CGRectMake(16, 18, card.frame.size.width - 32, 26)];
        h1.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        h1.backgroundColor = [UIColor clearColor];
        h1.font = [KMTheme boldFont:18.0f];
        h1.textColor = theme.textPrimary;
        h1.textAlignment = NSTextAlignmentCenter;
        h1.text = @"Komari 经典运维控制台";
        [card addSubview:h1];

        UILabel *desc = [[UILabel alloc] initWithFrame:CGRectMake(18, 52, card.frame.size.width - 36, 86)];
        desc.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        desc.backgroundColor = [UIColor clearColor];
        desc.font = [KMTheme regularFont:13.0f];
        desc.textColor = theme.textSecondary;
        desc.numberOfLines = 4;
        desc.textAlignment = NSTextAlignmentCenter;
        desc.text = @"面向 iOS 6 原生打造的高精度探针集群面板。\n支持多站点切换、访客/管理员+2FA/API Key 鉴权、JSON-RPC 2.0 与 WebSocket 实时监控以及完整后台运维管理。";
        [card addSubview:desc];

        KMGlossyButton *addBtn = [KMGlossyButton buttonWithTitle:@"添加第一台 Komari 面板" style:KMGlossyButtonStyleEmerald];
        addBtn.frame = CGRectMake(24, 156, card.frame.size.width - 48, 44);
        addBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [addBtn addTarget:self action:@selector(openAddGuest) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:addBtn];

        [cell.contentView addSubview:card];
        return cell;
    }

    if (kind == KMOverviewRowPrivateLock) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(14, 12, w - 28, 170)];
        card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        card.backgroundColor = theme.isDark ? theme.cardBottomColor : [UIColor whiteColor];
        card.layer.cornerRadius = 10.0f;
        card.layer.borderColor = theme.cardBorderColor.CGColor;
        card.layer.borderWidth = 1.0f;

        UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(16, 18, card.frame.size.width - 32, 22)];
        t.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        t.backgroundColor = [UIColor clearColor];
        t.font = [KMTheme boldFont:16.0f];
        t.textColor = theme.textPrimary;
        t.textAlignment = NSTextAlignmentCenter;
        t.text = @"私有站点 · 需要认证访问";
        [card addSubview:t];

        UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(16, 48, card.frame.size.width - 32, 42)];
        sub.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        sub.backgroundColor = [UIColor clearColor];
        sub.font = [KMTheme regularFont:12.5f];
        sub.textColor = theme.textSecondary;
        sub.numberOfLines = 2;
        sub.textAlignment = NSTextAlignmentCenter;
        sub.text = @"该 Komari 站点已开启隐私模式，请填写管理员密码或 API Token 解锁监控面板。";
        [card addSubview:sub];

        KMGlossyButton *loginBtn = [KMGlossyButton buttonWithTitle:@"配置账号密码 / API Key" style:KMGlossyButtonStyleCobalt];
        loginBtn.frame = CGRectMake(28, 106, card.frame.size.width - 56, 42);
        loginBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [loginBtn addTarget:self action:@selector(openEditPassword) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:loginBtn];

        [cell.contentView addSubview:card];
        return cell;
    }

    if (kind == KMOverviewRowGreeting) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        NSDateComponents *comps = [[NSCalendar currentCalendar] components:NSHourCalendarUnit fromDate:[NSDate date]];
        NSString *greet = [KMFormatters greetingForHour:comps.hour];
        NSString *who = store.me.isAdmin ? (store.me.username.length ? store.me.username : @"管理员") : @"访客视图";

        UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 6, w - 150, 22)];
        lbl.backgroundColor = [UIColor clearColor];
        lbl.font = [KMTheme boldFont:17.0f];
        lbl.textColor = theme.textPrimary;
        lbl.shadowColor = theme.isDark ? [UIColor blackColor] : [UIColor whiteColor];
        lbl.shadowOffset = CGSizeMake(0, 1);
        lbl.text = [NSString stringWithFormat:@"%@ · %@", greet, who];
        [cell.contentView addSubview:lbl];

        NSString *updated = store.lastUpdatedAt > 0
            ? [NSString stringWithFormat:@"更新于 %@", KMFormatLocalTime(store.lastUpdatedAt, @"HH:mm:ss")]
            : @"等待首次采样";
        UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(14, 29, w - 150, 16)];
        sub.backgroundColor = [UIColor clearColor];
        sub.font = [KMTheme regularFont:11.0f];
        sub.textColor = theme.textSecondary;
        sub.text = [NSString stringWithFormat:@"%@ · %@", updated, [store.activeServer hostLabel]];
        [cell.contentView addSubview:sub];

        KMStatusPillView *pill = [[KMStatusPillView alloc] initWithFrame:CGRectMake(w - 128, 13, 114, 24)];
        pill.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        NSString *roleBadge = store.me.isAdmin ? @"管理员权限" : @"只读模式";
        [pill updateWithText:roleBadge dotColor:(store.me.isAdmin ? theme.greenColor : theme.blueColor)];
        [cell.contentView addSubview:pill];

        return cell;
    }

    if (kind == KMOverviewRowExpiryAlert) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        NSInteger cnt = [spec[@"count"] integerValue];
        KMGlossyButton *btn = [KMGlossyButton buttonWithTitle:[NSString stringWithFormat:@"⚠ 检测到 %ld 台服务器即将或已到期 · 点按查看", (long)cnt]
                                                      style:KMGlossyButtonStyleRuby];
        btn.titleLabel.font = [KMTheme boldFont:12.0f];
        btn.frame = CGRectMake(10, 4, w - 20, 38);
        btn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [btn addTarget:self action:@selector(openExpiringSheet) forControlEvents:UIControlEventTouchUpInside];
        [cell.contentView addSubview:btn];
        return cell;
    }

    if (kind == KMOverviewRowErrorBanner) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        UILabel *errLbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 4, w - 24, 38)];
        errLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        errLbl.backgroundColor = [UIColor colorWithRed:0.85f green:0.18f blue:0.24f alpha:0.14f];
        errLbl.layer.cornerRadius = 6.0f;
        errLbl.layer.borderColor = theme.redColor.CGColor;
        errLbl.layer.borderWidth = 0.8f;
        errLbl.font = [KMTheme boldFont:11.5f];
        errLbl.textColor = theme.redColor;
        errLbl.textAlignment = NSTextAlignmentCenter;
        errLbl.numberOfLines = 2;
        errLbl.text = spec[@"msg"];
        [cell.contentView addSubview:errLbl];
        return cell;
    }

    if (kind == KMOverviewRowKpiGrid) {
        KMKpiGridCell *kpi = [tableView dequeueReusableCellWithIdentifier:@"KMKpiGridCell"];
        if (!kpi) {
            kpi = [[KMKpiGridCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"KMKpiGridCell"];
        }
        [kpi reloadDataFromStore];
        __weak typeof(self) weakSelf = self;
        kpi.onFirstTileTapped = ^{
            if ([KMClusterStore sharedStore].me.isAdmin) {
                KMAssetBreakdownViewController *avc = [[KMAssetBreakdownViewController alloc] init];
                [weakSelf.navigationController pushViewController:avc animated:YES];
            } else {
                [weakSelf openEditPassword];
            }
        };
        kpi.onStabilityTileTapped = ^{
            KMStabilityLeaderboardViewController *lvc = [[KMStabilityLeaderboardViewController alloc] init];
            [weakSelf.navigationController pushViewController:lvc animated:YES];
        };
        return kpi;
    }

    if (kind == KMOverviewRowRack) {
        KMClusterRackCell *rack = [tableView dequeueReusableCellWithIdentifier:@"KMClusterRackCell"];
        if (!rack) {
            rack = [[KMClusterRackCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"KMClusterRackCell"];
        }
        [rack reloadFromStore];
        __weak typeof(self) weakSelf = self;
        rack.onSelectNode = ^(KMNodeInfo *node) {
            KMNodeDetailViewController *dvc = [[KMNodeDetailViewController alloc] initWithNodeUuid:node.uuid];
            [weakSelf.navigationController pushViewController:dvc animated:YES];
        };
        return rack;
    }

    if (kind == KMOverviewRowRegionFilter) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        KMRegionFilterStrip *strip = [[KMRegionFilterStrip alloc] initWithFrame:CGRectMake(0, 3, w, 34)];
        strip.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [strip updateWithRegions:store.sortedRegions
                      totalCount:store.totalCount
                    offlineCount:store.offlineCount
                  selectedRegion:_previewRegion
                     offlineOnly:_previewOfflineOnly];
        __weak typeof(self) weakSelf = self;
        strip.onSelectFilter = ^(NSString *regionCode, BOOL offlineOnly) {
            weakSelf.previewRegion = regionCode;
            weakSelf.previewOfflineOnly = offlineOnly;
            [weakSelf rebuildRowsAndReload];
        };
        [cell.contentView addSubview:strip];
        return cell;
    }

    if (kind == KMOverviewRowNodeCard) {
        KMServerCardCell *cardCell = [tableView dequeueReusableCellWithIdentifier:@"KMOverviewServerCardCell"];
        if (!cardCell) {
            cardCell = [[KMServerCardCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"KMOverviewServerCardCell"];
        }
        KMNodeBundle *b = spec[@"bundle"];
        KMNodeDailyTraffic *tt = store.todayTraffic[b.info.uuid];
        [cardCell configureWithBundle:b todayTraffic:tt];
        __weak typeof(self) weakSelf = self;
        cardCell.onTodayTrafficTapped = ^(KMNodeInfo *node) {
            [KMTodayTrafficViewController presentFrom:weakSelf forNode:node];
        };
        return cardCell;
    }

    // View All button
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = [UIColor clearColor];
    cell.contentView.backgroundColor = [UIColor clearColor];
    KMGlossyButton *allBtn = [KMGlossyButton buttonWithTitle:[NSString stringWithFormat:@"查看全部 %ld 台节点 ▸", (long)store.totalCount]
                                                     style:KMGlossyButtonStyleCobalt];
    allBtn.frame = CGRectMake(12, 8, w - 24, 42);
    allBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [allBtn addTarget:self action:@selector(jumpToNodesTab) forControlEvents:UIControlEventTouchUpInside];
    [cell.contentView addSubview:allBtn];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *spec = _rowSpecs[(NSUInteger)indexPath.row];
    if ([spec[@"kind"] integerValue] == KMOverviewRowNodeCard) {
        KMNodeBundle *b = spec[@"bundle"];
        if (b.info.uuid.length > 0) {
            KMNodeDetailViewController *dvc = [[KMNodeDetailViewController alloc] initWithNodeUuid:b.info.uuid];
            [self.navigationController pushViewController:dvc animated:YES];
        }
    }
}

#pragma mark - Actions

- (void)openAddGuest {
    [self openAddSiteWithAuth:KMAuthModeGuest];
}

- (void)openEditPassword {
    [self openAddSiteWithAuth:KMAuthModePassword];
}

- (void)openExpiringSheet {
    KMExpiringNodesViewController *evc = [[KMExpiringNodesViewController alloc] init];
    [self.navigationController pushViewController:evc animated:YES];
}

- (void)jumpToNodesTab {
    if (self.tabBarController.viewControllers.count > 1) {
        self.tabBarController.selectedIndex = 1;
    }
}

@end
