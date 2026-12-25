#import "KMOverviewSheets.h"
#import "KMNodeDetailViewController.h"
#import "KMClusterStore.h"
#import "KMExRateService.h"
#import "KMFormatters.h"
#import "KMFlagBadge.h"
#import "KMTheme.h"

#pragma mark - Expiring Nodes Sheet

@interface KMExpiringNodesViewController ()
@property (nonatomic, strong) NSArray *nodes;
@end

@implementation KMExpiringNodesViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"临期与到期主机";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    _nodes = [[KMClusterStore sharedStore] expiringNodes];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _nodes.count > 0 ? (NSInteger)_nodes.count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    if (_nodes.count == 0) {
        cell.textLabel.text = @"近期无即将到期节点";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    KMNodeBundle *b = _nodes[(NSUInteger)indexPath.row];
    KMNodeInfo *n = b.info;
    NSInteger days = b.expiryDays;
    cell.imageView.image = [KMFlagBadge flagImageForRegion:n.regionCode size:CGSizeMake(22, 15)];
    cell.textLabel.text = n.name.length ? n.name : n.uuid;
    cell.textLabel.font = [KMTheme boldFont:14.0f];
    cell.detailTextLabel.text = [KMFormatters formatExpiryLabel:n.expiredAt autoRenewal:n.autoRenewal];
    cell.detailTextLabel.font = [KMTheme boldFont:12.5f];
    cell.detailTextLabel.textColor = (days <= 0) ? theme.redColor : theme.amberColor;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (_nodes.count == 0) return;
    KMNodeBundle *b = _nodes[(NSUInteger)indexPath.row];
    if (!b.info.uuid.length) return;
    KMNodeDetailViewController *dvc = [[KMNodeDetailViewController alloc] initWithNodeUuid:b.info.uuid];
    [self.navigationController pushViewController:dvc animated:YES];
}

@end

#pragma mark - Asset Breakdown Sheet

@interface KMAssetBreakdownViewController ()
@property (nonatomic, strong) NSArray *pricedNodes;
@property (nonatomic, strong) NSDictionary *currencySums;
@property (nonatomic, assign) double totalConvertedMonthly;
@end

@implementation KMAssetBreakdownViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"集群资产与汇率折算";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"更新汇率"
                                         style:UIBarButtonItemStyleBordered
                                        target:self
                                        action:@selector(refreshFx)];
    [self recompute];
}

- (void)refreshFx {
    self.navigationItem.rightBarButtonItem.enabled = NO;
    [[KMExRateService sharedService] refreshForce:YES completion:^(NSDictionary *rates) {
        self.navigationItem.rightBarButtonItem.enabled = YES;
        [self recompute];
        [self.tableView reloadData];
    }];
}

- (void)recompute {
    KMClusterStore *store = [KMClusterStore sharedStore];
    NSString *targetCurr = store.settings.displayCurrency ?: @"CNY";
    NSDictionary *rates = [[KMExRateService sharedService] currentRates];
    NSMutableArray *list = [NSMutableArray array];
    NSMutableDictionary *byCurr = [NSMutableDictionary dictionary];
    double sum = 0.0;

    for (KMNodeInfo *n in store.nodes) {
        double mc = n.monthlyCost;
        if (mc <= 0) continue;
        double conv = [KMExRateService convertAmount:mc fromRaw:n.currency toCode:targetCurr usdRates:rates];
        sum += conv;
        NSString *code = [KMFormatters normalizeCurrencyCode:n.currency];
        byCurr[code] = @([byCurr[code] doubleValue] + mc);
        [list addObject:@{@"node": n, @"monthlyConverted": @(conv), @"monthlyOrig": @(mc), @"currency": code}];
    }

    [list sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"monthlyConverted"] compare:a[@"monthlyConverted"]];
    }];

    _pricedNodes = list;
    _currencySums = byCurr;
    _totalConvertedMonthly = sum;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"折算汇总与分币种合计" : @"节点月度成本排行";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2 + (NSInteger)_currencySums.count;
    return _pricedNodes.count > 0 ? (NSInteger)_pricedNodes.count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    NSString *targetCurr = [KMClusterStore sharedStore].settings.displayCurrency ?: @"CNY";
    NSString *sym = [KMFormatters currencySymbol:targetCurr];

    if (indexPath.section == 0) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (indexPath.row == 0) {
            cell.textLabel.text = [NSString stringWithFormat:@"月度总支出 (%@)", targetCurr];
            cell.textLabel.font = [KMTheme boldFont:14.0f];
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%.2f", sym, _totalConvertedMonthly];
            cell.detailTextLabel.font = [KMTheme monoBoldFont:14.0f];
            cell.detailTextLabel.textColor = theme.greenColor;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"年化估算支出";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%.2f / 年", sym, _totalConvertedMonthly * 12.0];
            cell.detailTextLabel.font = [KMTheme monoBoldFont:13.0f];
        } else {
            NSArray *keys = [[_currencySums allKeys] sortedArrayUsingSelector:@selector(compare:)];
            NSString *c = keys[(NSUInteger)(indexPath.row - 2)];
            cell.textLabel.text = [NSString stringWithFormat:@"原币种小计 (%@)", c];
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%.2f / 月", [KMFormatters currencySymbol:c], [_currencySums[c] doubleValue]];
            cell.detailTextLabel.font = [KMTheme monoFont:13.0f];
        }
        return cell;
    }

    if (_pricedNodes.count == 0) {
        cell.textLabel.text = @"暂无设置价格的主机";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    NSDictionary *item = _pricedNodes[(NSUInteger)indexPath.row];
    KMNodeInfo *n = item[@"node"];
    cell.imageView.image = [KMFlagBadge flagImageForRegion:n.regionCode size:CGSizeMake(22, 15)];
    cell.textLabel.text = n.name.length ? n.name : n.uuid;
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    cell.detailTextLabel.font = [KMTheme monoBoldFont:12.5f];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%.2f/月 (%@%.1f)",
                                 sym, [item[@"monthlyConverted"] doubleValue],
                                 [KMFormatters currencySymbol:item[@"currency"]], [item[@"monthlyOrig"] doubleValue]];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1 || _pricedNodes.count == 0) return;
    KMNodeInfo *n = _pricedNodes[(NSUInteger)indexPath.row][@"node"];
    KMNodeDetailViewController *dvc = [[KMNodeDetailViewController alloc] initWithNodeUuid:n.uuid];
    [self.navigationController pushViewController:dvc animated:YES];
}

@end

#pragma mark - Stability Leaderboard Sheet

@interface KMStabilityLeaderboardViewController ()
@property (nonatomic, strong) NSArray *ranked;
@end

@implementation KMStabilityLeaderboardViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"节点稳定度排行榜";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    [self buildRanking];
}

- (void)buildRanking {
    NSArray *bundles = [KMClusterStore sharedStore].bundles;
    NSMutableArray *rows = [NSMutableArray arrayWithCapacity:bundles.count];
    for (KMNodeBundle *b in bundles) {
        double avgLoss = 0.0, avgTail = 0.0;
        if (b.status && b.status.ping.count > 0) {
            for (KMPingStat *ps in [b.status.ping allValues]) {
                avgLoss += ps.loss;
                avgTail += ps.tail;
            }
            avgLoss /= (double)b.status.ping.count;
            avgTail /= (double)b.status.ping.count;
        }
        double score = [KMFormatters computeStabilityScoreWithOnlineRatio:(b.isOnline ? 1.0 : 0.0)
                                                               avgLossPct:avgLoss
                                                                avgCpuPct:b.cpu
                                                                  avgTail:avgTail];
        [rows addObject:@{@"bundle": b, @"score": @(score), @"loss": @(avgLoss)}];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"score"] compare:a[@"score"]];
    }];
    _ranked = rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _ranked.count > 0 ? (NSInteger)_ranked.count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    if (_ranked.count == 0) {
        cell.textLabel.text = @"暂无监控节点";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    NSDictionary *item = _ranked[(NSUInteger)indexPath.row];
    KMNodeBundle *b = item[@"bundle"];
    double score = [item[@"score"] doubleValue];
    NSString *grade = score >= 97 ? @"SSS" : (score >= 93 ? @"SS" : (score >= 88 ? @"S" : (score >= 80 ? @"A" : (score >= 70 ? @"B" : @"C"))));

    cell.imageView.image = [KMFlagBadge flagImageForRegion:b.info.regionCode size:CGSizeMake(22, 15)];
    cell.textLabel.text = [NSString stringWithFormat:@"#%ld %@", (long)(indexPath.row + 1), b.info.name.length ? b.info.name : b.info.uuid];
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %.1f分", grade, score];
    cell.detailTextLabel.font = [KMTheme monoBoldFont:12.5f];
    cell.detailTextLabel.textColor = !b.isOnline ? theme.redColor : (score >= 90 ? theme.greenColor : theme.amberColor);
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (_ranked.count == 0) return;
    KMNodeBundle *b = _ranked[(NSUInteger)indexPath.row][@"bundle"];
    KMNodeDetailViewController *dvc = [[KMNodeDetailViewController alloc] initWithNodeUuid:b.info.uuid];
    [self.navigationController pushViewController:dvc animated:YES];
}

@end
