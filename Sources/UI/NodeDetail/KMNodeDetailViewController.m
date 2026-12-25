#import "KMNodeDetailViewController.h"
#import "KMNodeHeroCell.h"
#import "KMStocksChartView.h"
#import "KMProviderDetailViewController.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMProviderService.h"
#import "KMPingProcessor.h"
#import "KMFormatters.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMChromeViews.h"

@interface KMNodeDetailViewController () <UIActionSheetDelegate>
@property (nonatomic, copy) NSString *nodeUuid;
@property (nonatomic, assign) NSInteger selectedTab;   // 0=Load, 1=Ping
@property (nonatomic, assign) NSInteger selectedRange; // 0=Live, 1=1h, 2=4h, 3=1d, 4=7d
@property (nonatomic, assign) BOOL loadingCharts;
@property (nonatomic, copy) NSString *chartError;

@property (nonatomic, strong) NSArray *loadRecords;
@property (nonatomic, strong) KMPingRecordsResponse *pingResp;
@property (nonatomic, strong) NSMutableSet *disabledTaskIds;
@property (nonatomic, assign) BOOL smoothSpikes;
@property (nonatomic, assign) BOOL connectGaps;
@property (nonatomic, strong) KMNodeProviderMetadata *providerMeta;
@property (nonatomic, strong) NSTimer *liveTimer;

@property (nonatomic, strong) UIButton *titlePickerBtn;
@end

@implementation KMNodeDetailViewController

- (instancetype)initWithNodeUuid:(NSString *)uuid {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _nodeUuid = [uuid copy];
        _selectedTab = 0;
        _selectedRange = 0;
        _smoothSpikes = YES;
        _connectGaps = NO;
        _disabledTaskIds = [NSMutableSet set];
    }
    return self;
}

- (void)dealloc {
    [self stopLiveTimer];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (KMNodeBundle *)currentBundle {
    for (KMNodeBundle *b in [KMClusterStore sharedStore].bundles) {
        if ([b.info.uuid isEqualToString:self.nodeUuid]) return b;
    }
    return nil;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;

    _titlePickerBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _titlePickerBtn.frame = CGRectMake(0, 0, 190, 32);
    _titlePickerBtn.titleLabel.font = [KMTheme boldFont:15.5f];
    _titlePickerBtn.titleLabel.shadowOffset = CGSizeMake(0, -1);
    [_titlePickerBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_titlePickerBtn setTitleShadowColor:[UIColor colorWithWhite:0 alpha:0.6f] forState:UIControlStateNormal];
    [_titlePickerBtn addTarget:self action:@selector(pickNodeTapped) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = _titlePickerBtn;

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                      target:self
                                                      action:@selector(refreshTapped)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(refreshTapped) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(clusterStateUpdated)
                                                 name:KMClusterStateDidChangeNotification
                                               object:nil];

    [self updateTitleAndProviderMeta];
    [self loadChartData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    [self restartLiveTimerIfNeeded];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopLiveTimer];
}

- (void)updateTitleAndProviderMeta {
    KMNodeBundle *b = [self currentBundle];
    NSString *name = b.info.name.length > 0 ? b.info.name : (self.nodeUuid ?: @"节点详情");
    [_titlePickerBtn setTitle:[name stringByAppendingString:@" ▾"] forState:UIControlStateNormal];

    if (b.info) {
        BOOL allowGeo = [KMClusterStore sharedStore].settings.enableIpGeoLookup;
        _providerMeta = [[KMProviderService sharedService] buildInstantMetadataForNode:b.info allowGeoLookup:allowGeo];
        [[KMProviderService sharedService] resolveNode:b.info
                                        allowGeoLookup:allowGeo
                                          forceRefresh:NO
                                            completion:^(KMNodeProviderMetadata *meta) {
            self.providerMeta = meta;
            [self.tableView reloadData];
        }];
    }
}

- (BOOL)isAnyChartTrackingTouch {
    if (self.tableView.isTracking || self.tableView.isDragging || self.tableView.isDecelerating) {
        return YES;
    }
    for (UITableViewCell *cell in [self.tableView visibleCells]) {
        KMStocksChartView *chart = (KMStocksChartView *)[cell.contentView viewWithTag:9001];
        if ([chart isKindOfClass:[KMStocksChartView class]] && chart.isTrackingTouch) {
            return YES;
        }
    }
    return NO;
}

- (void)clusterStateUpdated {
    if ([self isAnyChartTrackingTouch]) return;
    [self.tableView reloadData];
}

- (void)stopLiveTimer {
    if (_liveTimer) {
        [_liveTimer invalidate];
        _liveTimer = nil;
    }
}

- (void)restartLiveTimerIfNeeded {
    [self stopLiveTimer];
    if (_selectedTab == 0 && _selectedRange == 0) {
        _liveTimer = [NSTimer scheduledTimerWithTimeInterval:4.0
                                                      target:self
                                                    selector:@selector(pollLiveOnly)
                                                    userInfo:nil
                                                     repeats:YES];
    }
}

- (void)pollLiveOnly {
    if (_selectedTab != 0 || _selectedRange != 0) return;
    KMRpcClient *client = [KMClusterStore sharedStore].activeClient;
    if (!client) return;
    [client getNodeRecentStatus:self.nodeUuid completion:^(NSArray *records, NSError *error) {
        if (!error && records.count > 0) {
            self.loadRecords = records;
            if (![self isAnyChartTrackingTouch]) {
                [self.tableView reloadData];
            }
        }
    }];
}

- (void)refreshTapped {
    [[KMClusterStore sharedStore] refreshAll:YES];
    [self loadChartData];
}

- (NSInteger)hoursForRange:(NSInteger)range {
    switch (range) {
        case 1: return 1;
        case 2: return 4;
        case 3: return 24;
        case 4: return 168;
        default: return 1;
    }
}

- (void)loadChartData {
    KMRpcClient *client = [KMClusterStore sharedStore].activeClient;
    if (!client || self.nodeUuid.length == 0) {
        [self.refreshControl endRefreshing];
        return;
    }

    _loadingCharts = YES;
    _chartError = nil;
    [self.tableView reloadData];

    NSInteger range = _selectedRange;
    NSInteger tab = _selectedTab;
    NSInteger hours = [self hoursForRange:range];

    if (tab == 0) {
        if (range == 0) {
            [client getNodeRecentStatus:self.nodeUuid completion:^(NSArray *records, NSError *error) {
                self.loadingCharts = NO;
                [self.refreshControl endRefreshing];
                if (error) {
                    self.chartError = error.localizedDescription;
                } else {
                    self.loadRecords = records ?: @[];
                }
                [self.tableView reloadData];
            }];
        } else {
            [client getLoadRecordsForUuid:self.nodeUuid hours:hours maxCount:240 completion:^(NSArray *records, NSError *error) {
                self.loadingCharts = NO;
                [self.refreshControl endRefreshing];
                if (error) {
                    self.chartError = error.localizedDescription;
                } else {
                    self.loadRecords = records ?: @[];
                }
                [self.tableView reloadData];
            }];
        }
    } else {
        [client getPingRecordsForUuid:self.nodeUuid hours:hours taskId:-1 maxCount:400 completion:^(KMPingRecordsResponse *resp, NSError *error) {
            self.loadingCharts = NO;
            [self.refreshControl endRefreshing];
            if (error) {
                self.chartError = error.localizedDescription;
            } else {
                self.pingResp = resp;
            }
            [self.tableView reloadData];
        }];
    }
}

- (void)pickNodeTapped {
    NSArray *bundles = [KMClusterStore sharedStore].bundles;
    if (bundles.count == 0) return;
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"切换节点"
                                                       delegate:self
                                              cancelButtonTitle:nil
                                         destructiveButtonTitle:nil
                                              otherButtonTitles:nil];
    NSInteger cap = MIN(16, (NSInteger)bundles.count);
    for (NSInteger i = 0; i < cap; i++) {
        KMNodeBundle *b = bundles[(NSUInteger)i];
        NSString *prefix = b.isOnline ? @"● " : @"○ ";
        [sheet addButtonWithTitle:[prefix stringByAppendingString:(b.info.name.length ? b.info.name : b.info.uuid)]];
    }
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:@"取消"];
    [sheet showInView:self.view.window ?: self.view];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    NSArray *bundles = [KMClusterStore sharedStore].bundles;
    if (buttonIndex >= 0 && buttonIndex < (NSInteger)bundles.count) {
        KMNodeBundle *b = bundles[(NSUInteger)buttonIndex];
        self.nodeUuid = b.info.uuid;
        self.loadRecords = nil;
        self.pingResp = nil;
        [self updateTitleAndProviderMeta];
        [self loadChartData];
    }
}

- (void)tabSegChanged:(UISegmentedControl *)seg {
    _selectedTab = seg.selectedSegmentIndex;
    [self restartLiveTimerIfNeeded];
    [self loadChartData];
}

- (void)rangeSegChanged:(UISegmentedControl *)seg {
    _selectedRange = seg.selectedSegmentIndex;
    [self restartLiveTimerIfNeeded];
    [self loadChartData];
}

- (void)smoothSwitchChanged:(UISwitch *)sw {
    _smoothSpikes = sw.on;
    [self.tableView reloadData];
}

- (void)gapsSwitchChanged:(UISwitch *)sw {
    _connectGaps = sw.on;
    [self.tableView reloadData];
}

- (void)toggleTaskButton:(UIButton *)btn {
    NSNumber *tid = @(btn.tag);
    if ([_disabledTaskIds containsObject:tid]) {
        [_disabledTaskIds removeObject:tid];
    } else {
        [_disabledTaskIds addObject:tid];
    }
    [self.tableView reloadData];
}

- (void)toggleAllTasksTapped {
    if (_disabledTaskIds.count > 0) {
        [_disabledTaskIds removeAllObjects];
    } else {
        for (KMPingTaskSummary *t in _pingResp.tasks) {
            [_disabledTaskIds addObject:@(t.taskId)];
        }
    }
    [self.tableView reloadData];
}

#pragma mark - Table DataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    // Row 0: Hero & Specs card
    // Row 1: Mode + Time range segmented bar
    if (_selectedTab == 0) {
        // Rows 2..7 = 6 load charts
        return 2 + 6;
    } else {
        // Row 2 = Ping controls + task chips
        // Row 3 = Ping Stocks chart
        // Rows 4.. = Task summary cards
        return 4 + (NSInteger)_pingResp.tasks.count;
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row == 0) {
        KMNodeBundle *b = [self currentBundle];
        return [KMNodeHeroCell heightForNode:b.info status:b.status providerMeta:_providerMeta];
    }
    if (indexPath.row == 1) {
        return 84.0f;
    }
    if (_selectedTab == 0) {
        return 194.0f;
    } else {
        if (indexPath.row == 2) return _pingResp.tasks.count > 0 ? 94.0f : 56.0f;
        if (indexPath.row == 3) return 260.0f;
        return 72.0f;
    }
}

- (KMStocksChartView *)buildChartCellViewInCell:(UITableViewCell *)cell height:(CGFloat)h {
    KMStocksChartView *chart = (KMStocksChartView *)[cell.contentView viewWithTag:9001];
    if (!chart) {
        chart = [[KMStocksChartView alloc] initWithFrame:CGRectMake(10.0f, 4.0f, cell.contentView.bounds.size.width - 20.0f, h - 8.0f)];
        chart.tag = 9001;
        chart.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [cell.contentView addSubview:chart];
    } else {
        chart.frame = CGRectMake(10.0f, 4.0f, cell.contentView.bounds.size.width - 20.0f, h - 8.0f);
    }
    return chart;
}

- (KMChartSeries *)makeSeriesWithName:(NSString *)name
                                color:(UIColor *)color
                                 fill:(BOOL)fill
                              records:(NSArray *)records
                               extractor:(double (^)(KMLoadRecord *r, BOOL *valid))extractor {
    KMChartSeries *s = [[KMChartSeries alloc] init];
    s.name = name;
    s.color = color;
    s.fillArea = fill;
    NSMutableArray *pts = [NSMutableArray arrayWithCapacity:records.count];
    for (KMLoadRecord *r in records) {
        BOOL ok = YES;
        double v = extractor(r, &ok);
        KMChartSeriesPoint *pt = [[KMChartSeriesPoint alloc] init];
        pt.time = r.time;
        pt.valid = ok;
        pt.value = v;
        [pts addObject:pt];
    }
    s.points = pts;
    return s;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    KMNodeBundle *b = [self currentBundle];

    if (indexPath.row == 0) {
        KMNodeHeroCell *hero = [tableView dequeueReusableCellWithIdentifier:@"KMNodeHeroCell"];
        if (!hero) {
            hero = [[KMNodeHeroCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"KMNodeHeroCell"];
        }
        KMNodeDailyTraffic *today = [KMClusterStore sharedStore].todayTraffic[self.nodeUuid];
        [hero configureWithNode:b.info status:b.status todayTraffic:today providerMeta:_providerMeta];
        __weak typeof(self) weakSelf = self;
        hero.onBenchmarkTapped = ^(NSString *urlStr) {
            NSURL *u = [NSURL URLWithString:urlStr];
            if (u) [[UIApplication sharedApplication] openURL:u];
        };
        hero.onProviderTapped = ^{
            if (!b.info) return;
            KMProviderDetailViewController *pvc = [[KMProviderDetailViewController alloc] initWithNode:b.info metadata:weakSelf.providerMeta];
            [weakSelf.navigationController pushViewController:pvc animated:YES];
        };
        return hero;
    }

    if (indexPath.row == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        CGFloat w = tableView.bounds.size.width;
        UISegmentedControl *tabSeg = [[UISegmentedControl alloc] initWithItems:@[@"性能负载走势", @"Ping 网络延迟"]];
        tabSeg.segmentedControlStyle = UISegmentedControlStyleBar;
        tabSeg.tintColor = theme.navTintColor;
        tabSeg.selectedSegmentIndex = _selectedTab;
        tabSeg.frame = CGRectMake(10.0f, 6.0f, w - 20.0f, 30.0f);
        tabSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [tabSeg addTarget:self action:@selector(tabSegChanged:) forControlEvents:UIControlEventValueChanged];
        [cell.contentView addSubview:tabSeg];

        UISegmentedControl *rangeSeg = [[UISegmentedControl alloc] initWithItems:@[@"实时", @"1小时", @"4小时", @"1天", @"7天"]];
        rangeSeg.segmentedControlStyle = UISegmentedControlStyleBar;
        rangeSeg.tintColor = theme.navTintColor;
        rangeSeg.selectedSegmentIndex = _selectedRange;
        rangeSeg.frame = CGRectMake(10.0f, 44.0f, w - 20.0f, 29.0f);
        rangeSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [rangeSeg addTarget:self action:@selector(rangeSegChanged:) forControlEvents:UIControlEventValueChanged];
        [cell.contentView addSubview:rangeSeg];
        return cell;
    }

    if (_selectedTab == 0) {
        static NSString *chartId = @"KMLoadChartCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:chartId];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:chartId];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundColor = [UIColor clearColor];
            cell.contentView.backgroundColor = [UIColor clearColor];
        }
        KMStocksChartView *chart = [self buildChartCellViewInCell:cell height:194.0f];
        chart.minTime = 0;
        chart.maxTime = 0;
        chart.hasForcedMinY = NO;
        chart.hasForcedMaxY = NO;

        NSArray *recs = _loadRecords ?: @[];
        KMLoadRecord *latest = recs.lastObject;
        NSInteger chartIdx = indexPath.row - 2;
        int64_t memDenom = (b.info.memTotal > 0 ? b.info.memTotal : 1);
        int64_t swapDenom = (b.info.swapTotal > 0 ? b.info.swapTotal : 1);
        int64_t diskDenom = (b.info.diskTotal > 0 ? b.info.diskTotal : 1);

        if (chartIdx == 0) {
            chart.titleText = @"CPU 处理器占用";
            chart.subtitleText = latest ? [KMFormatters formatPercent:latest.cpu decimals:1]
                                        : (_loadingCharts ? @"加载中..." : (_chartError.length ? _chartError : @"—"));
            chart.hasForcedMinY = YES; chart.forcedMinY = 0.0;
            chart.hasForcedMaxY = YES; chart.forcedMaxY = 100.0;
            chart.valueFormatter = ^(double v) { return [NSString stringWithFormat:@"%.0f%%", v]; };
            chart.seriesList = @[[self makeSeriesWithName:@"CPU" color:theme.greenColor fill:YES records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                return r.cpu;
            }]];
        } else if (chartIdx == 1) {
            chart.titleText = @"内存 & Swap 使用率";
            double memP = latest ? ((double)latest.ram / (double)(latest.ramTotal > 0 ? latest.ramTotal : memDenom)) * 100.0 : 0.0;
            chart.subtitleText = latest ? [KMFormatters formatPercent:memP decimals:1] : @"—";
            chart.hasForcedMinY = YES; chart.forcedMinY = 0.0;
            chart.hasForcedMaxY = YES; chart.forcedMaxY = 100.0;
            chart.valueFormatter = ^(double v) { return [NSString stringWithFormat:@"%.0f%%", v]; };
            KMChartSeries *ramS = [self makeSeriesWithName:@"物理内存" color:theme.blueColor fill:YES records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                int64_t tot = r.ramTotal > 0 ? r.ramTotal : memDenom;
                return tot > 0 ? ((double)r.ram / (double)tot) * 100.0 : 0.0;
            }];
            KMChartSeries *swpS = [self makeSeriesWithName:@"Swap" color:theme.purpleColor fill:NO records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                int64_t tot = r.swapTotal > 0 ? r.swapTotal : swapDenom;
                return tot > 0 ? ((double)r.swap / (double)tot) * 100.0 : 0.0;
            }];
            chart.seriesList = @[ramS, swpS];
        } else if (chartIdx == 2) {
            chart.titleText = @"实时网络吞吐速率";
            chart.subtitleText = latest ? [NSString stringWithFormat:@"▲%@ ▼%@", [KMFormatters formatCompactSpeed:(double)latest.netOut], [KMFormatters formatCompactSpeed:(double)latest.netIn]] : @"—";
            chart.hasForcedMinY = YES; chart.forcedMinY = 0.0;
            chart.valueFormatter = ^(double v) { return [KMFormatters formatCompactSpeed:v]; };
            KMChartSeries *upS = [self makeSeriesWithName:@"上行 ↑" color:theme.greenColor fill:YES records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                return (double)MAX(0, r.netOut);
            }];
            KMChartSeries *dnS = [self makeSeriesWithName:@"下行 ↓" color:theme.amberColor fill:NO records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                return (double)MAX(0, r.netIn);
            }];
            chart.seriesList = @[upS, dnS];
        } else if (chartIdx == 3) {
            chart.titleText = @"网络活跃连接 (TCP / UDP)";
            chart.subtitleText = latest ? [NSString stringWithFormat:@"TCP %ld · UDP %ld", (long)latest.connectionsTcp, (long)latest.connectionsUdp] : @"—";
            chart.hasForcedMinY = YES; chart.forcedMinY = 0.0;
            chart.valueFormatter = ^(double v) { return [NSString stringWithFormat:@"%.0f", v]; };
            KMChartSeries *tcpS = [self makeSeriesWithName:@"TCP" color:theme.cyanColor fill:YES records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                return (double)MAX(0, r.connectionsTcp);
            }];
            KMChartSeries *udpS = [self makeSeriesWithName:@"UDP" color:theme.amberColor fill:NO records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                return (double)MAX(0, r.connectionsUdp);
            }];
            chart.seriesList = @[tcpS, udpS];
        } else if (chartIdx == 4) {
            chart.titleText = @"系统负载 (Load 1m)";
            chart.subtitleText = latest ? [NSString stringWithFormat:@"%.2f · %ld 进程", latest.load, (long)latest.processCount] : @"—";
            chart.hasForcedMinY = YES; chart.forcedMinY = 0.0;
            chart.valueFormatter = ^(double v) { return [NSString stringWithFormat:@"%.2f", v]; };
            chart.seriesList = @[[self makeSeriesWithName:@"Load" color:theme.purpleColor fill:YES records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                return MAX(0.0, r.load);
            }]];
        } else {
            chart.titleText = @"磁盘空间 & 核心温度";
            double dPct = latest ? ((double)latest.disk / (double)(latest.diskTotal > 0 ? latest.diskTotal : diskDenom)) * 100.0 : 0.0;
            chart.subtitleText = latest ? [NSString stringWithFormat:@"磁盘 %.1f%% · %.1f°C", dPct, latest.temp] : @"—";
            chart.hasForcedMinY = YES; chart.forcedMinY = 0.0;
            chart.hasForcedMaxY = YES; chart.forcedMaxY = 100.0;
            chart.valueFormatter = ^(double v) { return [NSString stringWithFormat:@"%.0f", v]; };
            KMChartSeries *diskS = [self makeSeriesWithName:@"磁盘 %" color:theme.blueColor fill:YES records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                int64_t tot = r.diskTotal > 0 ? r.diskTotal : diskDenom;
                return tot > 0 ? ((double)r.disk / (double)tot) * 100.0 : 0.0;
            }];
            KMChartSeries *tmpS = [self makeSeriesWithName:@"温度 °C" color:theme.redColor fill:NO records:recs extractor:^double(KMLoadRecord *r, BOOL *ok) {
                *ok = (r.temp > 0.1);
                return r.temp;
            }];
            chart.seriesList = @[diskS, tmpS];
        }
        return cell;
    }

    // Ping Tab
    if (indexPath.row == 2) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];

        CGFloat w = tableView.bounds.size.width;
        UILabel *l1 = [[UILabel alloc] initWithFrame:CGRectMake(14, 12, 58, 22)];
        l1.backgroundColor = [UIColor clearColor];
        l1.font = [KMTheme boldFont:12.0f];
        l1.textColor = theme.textPrimary;
        l1.text = @"削峰平滑";
        [cell.contentView addSubview:l1];

        UISwitch *sw1 = [[UISwitch alloc] initWithFrame:CGRectZero];
        sw1.on = _smoothSpikes;
        sw1.center = CGPointMake(112.0f, 23.0f);
        [sw1 addTarget:self action:@selector(smoothSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        [cell.contentView addSubview:sw1];

        UILabel *l2 = [[UILabel alloc] initWithFrame:CGRectMake(164, 12, 58, 22)];
        l2.backgroundColor = [UIColor clearColor];
        l2.font = [KMTheme boldFont:12.0f];
        l2.textColor = theme.textPrimary;
        l2.text = @"断点连线";
        [cell.contentView addSubview:l2];

        UISwitch *sw2 = [[UISwitch alloc] initWithFrame:CGRectZero];
        sw2.on = _connectGaps;
        sw2.center = CGPointMake(262.0f, 23.0f);
        [sw2 addTarget:self action:@selector(gapsSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        [cell.contentView addSubview:sw2];

        if (_pingResp.tasks.count > 0) {
            UIScrollView *sv = [[UIScrollView alloc] initWithFrame:CGRectMake(10, 50, w - 20, 34)];
            sv.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            sv.showsHorizontalScrollIndicator = NO;
            CGFloat px = 0.0f;

            UIButton *allBtn = [UIButton buttonWithType:UIButtonTypeCustom];
            allBtn.frame = CGRectMake(px, 3, 50, 26);
            [allBtn setBackgroundImage:[theme glossyButtonImageWithTopColor:theme.cardTopColor bottomColor:theme.cardBottomColor borderColor:theme.cardBorderColor radius:13.0f]
                              forState:UIControlStateNormal];
            allBtn.titleLabel.font = [KMTheme boldFont:11.0f];
            [allBtn setTitle:(_disabledTaskIds.count > 0 ? @"全选" : @"全关") forState:UIControlStateNormal];
            [allBtn setTitleColor:theme.accentColor forState:UIControlStateNormal];
            [allBtn addTarget:self action:@selector(toggleAllTasksTapped) forControlEvents:UIControlEventTouchUpInside];
            [sv addSubview:allBtn];
            px += 56.0f;

            for (NSInteger i = 0; i < (NSInteger)_pingResp.tasks.count; i++) {
                KMPingTaskSummary *t = _pingResp.tasks[(NSUInteger)i];
                BOOL active = ![_disabledTaskIds containsObject:@(t.taskId)];
                UIColor *tc = [KMTheme pingColorForName:t.name index:i];
                NSString *title = t.name.length > 0 ? t.name : [NSString stringWithFormat:@"#%ld", (long)t.taskId];
                CGSize ts = [title sizeWithFont:[KMTheme boldFont:11.5f]];
                CGFloat bw = ts.width + 24.0f;
                UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
                btn.frame = CGRectMake(px, 3, bw, 26);
                btn.tag = t.taskId;
                [btn setBackgroundImage:[theme glossyButtonImageWithTopColor:(active ? tc : theme.cardTopColor)
                                                                 bottomColor:(active ? theme.navBarBottomColor : theme.cardBottomColor)
                                                                 borderColor:(active ? tc : theme.cardBorderColor)
                                                                      radius:13.0f]
                               forState:UIControlStateNormal];
                btn.titleLabel.font = [KMTheme boldFont:11.5f];
                [btn setTitle:title forState:UIControlStateNormal];
                [btn setTitleColor:(active ? [UIColor whiteColor] : theme.textMuted) forState:UIControlStateNormal];
                [btn addTarget:self action:@selector(toggleTaskButton:) forControlEvents:UIControlEventTouchUpInside];
                [sv addSubview:btn];
                px += bw + 6.0f;
            }
            sv.contentSize = CGSizeMake(px, 34);
            [cell.contentView addSubview:sv];
        }
        return cell;
    }

    if (indexPath.row == 3) {
        static NSString *pingChartId = @"KMPingStocksCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:pingChartId];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:pingChartId];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundColor = [UIColor clearColor];
            cell.contentView.backgroundColor = [UIColor clearColor];
        }
        KMStocksChartView *chart = [self buildChartCellViewInCell:cell height:260.0f];
        chart.titleText = @"多线延迟探测趋势";
        chart.subtitleText = _loadingCharts ? @"查询中..."
                                            : (_chartError.length ? _chartError : [NSString stringWithFormat:@"%ld 条任务", (long)_pingResp.tasks.count]);
        chart.minTime = _pingResp.fromTs;
        chart.maxTime = _pingResp.toTs;
        chart.hasForcedMinY = YES;
        chart.forcedMinY = 0.0;
        chart.hasForcedMaxY = NO;
        chart.valueFormatter = ^(double v) { return [NSString stringWithFormat:@"%.0fms", v]; };

        // Group records by taskId
        NSMutableDictionary *byTask = [NSMutableDictionary dictionary];
        for (KMPingRecord *r in _pingResp.records) {
            NSNumber *k = @(r.taskId);
            NSMutableArray *list = byTask[k];
            if (!list) {
                list = [NSMutableArray array];
                byTask[k] = list;
            }
            [list addObject:r];
        }

        NSMutableArray *seriesArr = [NSMutableArray array];
        for (NSInteger i = 0; i < (NSInteger)_pingResp.tasks.count; i++) {
            KMPingTaskSummary *t = _pingResp.tasks[(NSUInteger)i];
            if ([_disabledTaskIds containsObject:@(t.taskId)]) continue;
            NSArray *taskRecs = byTask[@(t.taskId)] ?: @[];
            NSArray *processed = [KMPingProcessor processRecords:taskRecs
                                                    smoothSpikes:_smoothSpikes
                                                     connectGaps:_connectGaps
                                                    windowRadius:4];
            KMChartSeries *s = [[KMChartSeries alloc] init];
            s.name = t.name.length ? t.name : [NSString stringWithFormat:@"Task %ld", (long)t.taskId];
            s.color = [KMTheme pingColorForName:t.name index:i];
            s.fillArea = (_pingResp.tasks.count - _disabledTaskIds.count <= 2);

            NSMutableArray *pts = [NSMutableArray arrayWithCapacity:processed.count];
            for (KMProcessedPingPoint *pp in processed) {
                KMChartSeriesPoint *pt = [[KMChartSeriesPoint alloc] init];
                pt.time = pp.time;
                pt.valid = pp.hasDisplay;
                pt.value = pp.displayMs;
                pt.clamped = pp.isClamped;
                pt.rawValue = pp.rawMs;
                [pts addObject:pt];
            }
            s.points = pts;
            [seriesArr addObject:s];
        }
        chart.seriesList = seriesArr;
        return cell;
    }

    // Ping Task Stat rows (indexPath.row >= 4)
    NSInteger taskIdx = indexPath.row - 4;
    KMPingTaskSummary *t = _pingResp.tasks[(NSUInteger)taskIdx];
    static NSString *statId = @"KMPingStatRowCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:statId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:statId];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    [theme styleGroupedCell:cell];
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    cell.detailTextLabel.font = [KMTheme monoFont:11.0f];

    UIColor *lineCol = [KMTheme pingColorForName:t.name index:taskIdx];
    cell.textLabel.text = [NSString stringWithFormat:@"● %@ (%@ · %lds)",
                           t.name, t.type.length ? [t.type uppercaseString] : @"ICMP", (long)t.interval];
    cell.textLabel.textColor = lineCol;

    cell.detailTextLabel.text = [NSString stringWithFormat:@"最新 %ldms · 均值 %ldms · P99 %ldms · Min %ld / Max %ld · 丢包 %.1f%%",
                                 (long)t.latest, (long)t.avg, (long)t.p99,
                                 (long)t.minVal, (long)t.maxVal, t.loss];
    cell.detailTextLabel.textColor = t.loss >= 5.0 ? theme.redColor : theme.textSecondary;
    return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_selectedTab == 1 && indexPath.row >= 4) {
        [[KMTheme current] willDisplayGroupedCell:cell];
    } else {
        cell.backgroundColor = [UIColor clearColor];
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 0.0f;
}

@end
