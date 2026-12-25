#import "KMNodesViewController.h"
#import "KMServerCardCell.h"
#import "KMCompactServerCell.h"
#import "KMTodayTrafficViewController.h"
#import "KMNodeDetailViewController.h"
#import "KMSiteSwitcherViewController.h"
#import "KMClusterStore.h"
#import "KMTheme.h"
#import "KMChromeViews.h"

@interface KMNodesViewController () <UISearchBarDelegate, UIActionSheetDelegate>
@property (nonatomic, strong) KMNavTitleView *navTitleView;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) KMRegionFilterStrip *regionStrip;
@property (nonatomic, strong) UIBarButtonItem *compactBtn;
@property (nonatomic, strong) UIBarButtonItem *sortBtn;

@property (nonatomic, copy) NSString *selectedRegion;
@property (nonatomic, assign) BOOL offlineOnly;
@property (nonatomic, copy) NSString *searchQuery;
@property (nonatomic, assign) KMNodeSortField sortField;
@property (nonatomic, assign) BOOL sortAscending;
@property (nonatomic, strong) NSArray *filteredBundles;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation KMNodesViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"节点";
        _sortField = KMNodeSortWeight;
        _sortAscending = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;

    _navTitleView = [[KMNavTitleView alloc] initWithFrame:CGRectMake(0, 0, 175, 36)];
    [_navTitleView addTarget:self action:@selector(openSiteSwitcher) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = _navTitleView;

    _compactBtn = [[UIBarButtonItem alloc] initWithTitle:@"紧凑"
                                                   style:UIBarButtonItemStyleBordered
                                                  target:self
                                                  action:@selector(toggleCompactTapped)];
    _sortBtn = [[UIBarButtonItem alloc] initWithTitle:@"排序"
                                                style:UIBarButtonItemStyleBordered
                                               target:self
                                               action:@selector(sortTapped)];
    self.navigationItem.rightBarButtonItems = @[_sortBtn, _compactBtn];

    // Header: UISearchBar + Region Filter Strip
    CGFloat w = self.tableView.bounds.size.width;
    UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 82)];
    hdr.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    hdr.backgroundColor = [UIColor clearColor];

    _searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, w, 44)];
    _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _searchBar.placeholder = @"搜索名称、地域、系统、标签或 IP";
    _searchBar.delegate = self;
    [[KMTheme current] applyToSearchBar:_searchBar];
    [hdr addSubview:_searchBar];

    _regionStrip = [[KMRegionFilterStrip alloc] initWithFrame:CGRectMake(0, 46, w, 34)];
    _regionStrip.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    __weak typeof(self) weakSelf = self;
    _regionStrip.onSelectFilter = ^(NSString *regionCode, BOOL offlineOnly) {
        weakSelf.selectedRegion = regionCode;
        weakSelf.offlineOnly = offlineOnly;
        [weakSelf rebuildList];
    };
    [hdr addSubview:_regionStrip];
    self.tableView.tableHeaderView = hdr;

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(manualRefresh) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(stateChanged)
                                                 name:KMClusterStateDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(settingsChanged)
                                                 name:KMSettingsDidChangeNotification
                                               object:nil];
    [self rebuildList];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self settingsChanged];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.tableView.bounds.size.width;
    if (fabs(w - _lastLayoutWidth) > 0.5f) {
        _lastLayoutWidth = w;
        [self.tableView reloadData];
    }
}

- (void)settingsChanged {
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];
    [theme applyToSearchBar:_searchBar];
    BOOL compact = [KMClusterStore sharedStore].settings.compactCards;
    _compactBtn.title = compact ? @"详情" : @"紧凑";
    [self.tableView reloadData];
}

- (void)stateChanged {
    [self.refreshControl endRefreshing];
    [self rebuildList];
}

- (void)manualRefresh {
    [[KMClusterStore sharedStore] refreshAll:YES];
}

- (void)openSiteSwitcher {
    KMSiteSwitcherViewController *svc = [[KMSiteSwitcherViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:svc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)toggleCompactTapped {
    [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) {
        s.compactCards = !s.compactCards;
    }];
}

- (void)sortTapped {
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"节点排序方式 (再次点击当前项切换升降序)"
                                                       delegate:self
                                              cancelButtonTitle:nil
                                         destructiveButtonTitle:nil
                                              otherButtonTitles:nil];
    for (NSInteger i = 0; i <= KMNodeSortExpiry; i++) {
        NSString *lbl = [KMClusterStore labelForSortField:(KMNodeSortField)i];
        if (i == _sortField) {
            lbl = [lbl stringByAppendingString:(_sortAscending ? @" ↑" : @" ↓")];
        }
        [sheet addButtonWithTitle:lbl];
    }
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:@"取消"];
    [sheet showFromBarButtonItem:_sortBtn animated:YES];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    if (buttonIndex >= 0 && buttonIndex <= KMNodeSortExpiry) {
        KMNodeSortField chosen = (KMNodeSortField)buttonIndex;
        if (chosen == _sortField) {
            _sortAscending = !_sortAscending;
        } else {
            _sortField = chosen;
            _sortAscending = (chosen == KMNodeSortWeight || chosen == KMNodeSortName || chosen == KMNodeSortLatency || chosen == KMNodeSortExpiry);
        }
        [self rebuildList];
    }
}

- (void)rebuildList {
    KMClusterStore *store = [KMClusterStore sharedStore];
    KMTheme *theme = [KMTheme current];
    KMServerProfile *srv = store.activeServer;
    NSString *title = store.publicInfo.sitename.length ? store.publicInfo.sitename : (srv ? [srv displayTitle] : @"节点列表");
    NSString *sub = [NSString stringWithFormat:@"%ld/%ld 在线 · %@",
                     (long)store.onlineCount, (long)store.totalCount,
                     [KMClusterStore labelForSortField:_sortField]];
    [_navTitleView updateWithTitle:title subtitle:sub dotColor:(store.offlineCount > 0 ? theme.amberColor : theme.greenColor)];

    [_regionStrip updateWithRegions:store.sortedRegions
                         totalCount:store.totalCount
                       offlineCount:store.offlineCount
                     selectedRegion:_selectedRegion
                        offlineOnly:_offlineOnly];

    _filteredBundles = [store bundlesFilteredByRegion:_selectedRegion
                                         onlineFilter:_offlineOnly ? KMOnlineFilterOffline : KMOnlineFilterAll
                                               search:_searchQuery
                                            sortField:_sortField
                                            ascending:_sortAscending];
    [self.tableView reloadData];
}

#pragma mark - Search Bar

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    _searchQuery = searchText;
    [self rebuildList];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [_searchBar resignFirstResponder];
}

#pragma mark - Table DataSource

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 0.0f;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _filteredBundles.count > 0 ? (NSInteger)_filteredBundles.count : 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_filteredBundles.count == 0) return 120.0f;
    if ([KMClusterStore sharedStore].settings.compactCards) {
        return [KMCompactServerCell rowHeight];
    }
    KMNodeBundle *b = _filteredBundles[(NSUInteger)indexPath.row];
    KMNodeDailyTraffic *tt = [KMClusterStore sharedStore].todayTraffic[b.info.uuid];
    return [KMServerCardCell heightForBundle:b todayTraffic:tt width:tableView.bounds.size.width];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_filteredBundles.count == 0) {
        UITableViewCell *empty = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        empty.selectionStyle = UITableViewCellSelectionStyleNone;
        empty.backgroundColor = [UIColor clearColor];
        empty.textLabel.text = [KMClusterStore sharedStore].activeServer ? @"没有符合筛选条件的节点" : @"尚未连接 Komari 站点";
        empty.textLabel.textAlignment = NSTextAlignmentCenter;
        empty.textLabel.textColor = [KMTheme current].textSecondary;
        empty.textLabel.font = [KMTheme regularFont:13.5f];
        return empty;
    }

    KMNodeBundle *b = _filteredBundles[(NSUInteger)indexPath.row];
    if ([KMClusterStore sharedStore].settings.compactCards) {
        KMCompactServerCell *cc = [tableView dequeueReusableCellWithIdentifier:@"KMCompactCell"];
        if (!cc) {
            cc = [[KMCompactServerCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"KMCompactCell"];
        }
        [cc configureWithBundle:b];
        return cc;
    }

    KMServerCardCell *cell = [tableView dequeueReusableCellWithIdentifier:@"KMNodesCardCell"];
    if (!cell) {
        cell = [[KMServerCardCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"KMNodesCardCell"];
    }
    KMNodeDailyTraffic *tt = [KMClusterStore sharedStore].todayTraffic[b.info.uuid];
    [cell configureWithBundle:b todayTraffic:tt];
    __weak typeof(self) weakSelf = self;
    cell.onTodayTrafficTapped = ^(KMNodeInfo *node) {
        [KMTodayTrafficViewController presentFrom:weakSelf forNode:node];
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [_searchBar resignFirstResponder];
    if (_filteredBundles.count == 0) return;
    KMNodeBundle *b = _filteredBundles[(NSUInteger)indexPath.row];
    if (b.info.uuid.length > 0) {
        KMNodeDetailViewController *dvc = [[KMNodeDetailViewController alloc] initWithNodeUuid:b.info.uuid];
        [self.navigationController pushViewController:dvc animated:YES];
    }
}

@end
