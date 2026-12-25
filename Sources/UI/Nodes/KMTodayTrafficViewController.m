#import "KMTodayTrafficViewController.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMFormatters.h"
#import "KMCompat.h"
#import "KMTheme.h"

@interface KMTodayTrafficViewController ()
@property (nonatomic, strong) KMNodeInfo *node;
@property (nonatomic, strong) KMNodeDailyTraffic *traffic;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, copy) NSString *errorText;
@end

@implementation KMTodayTrafficViewController

+ (void)presentFrom:(UIViewController *)host forNode:(KMNodeInfo *)node {
    if (!host || !node) return;
    KMTodayTrafficViewController *vc = [[KMTodayTrafficViewController alloc] initWithNode:node];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [host presentViewController:nav animated:YES completion:nil];
}

- (instancetype)initWithNode:(KMNodeInfo *)node {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _node = node;
        self.title = @"今日流量与峰值";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"完成"
                                         style:UIBarButtonItemStyleDone
                                        target:self
                                        action:@selector(closeTapped)];
    _traffic = [KMClusterStore sharedStore].todayTraffic[_node.uuid];
    [self fetchLatest];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)fetchLatest {
    KMRpcClient *client = [KMClusterStore sharedStore].activeClient;
    if (!client) return;
    _loading = YES;
    [client getTodayTrafficSummaryForUuid:_node.uuid completion:^(NSDictionary *summaryMap, NSError *error) {
        self.loading = NO;
        if (error) {
            self.errorText = error.localizedDescription;
        } else {
            self.errorText = nil;
            if (summaryMap[self.node.uuid]) {
                self.traffic = summaryMap[self.node.uuid];
            }
        }
        [self.tableView reloadData];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return _node.name.length > 0 ? _node.name : _node.uuid;
    return @"今日峰值速率";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 3 : 2;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.font = [KMTheme boldFont:14.0f];
    cell.detailTextLabel.font = [KMTheme monoBoldFont:13.0f];

    if (_loading && !_traffic) {
        cell.textLabel.text = @"正在读取今日统计...";
        cell.detailTextLabel.text = @"";
        return cell;
    }

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"今日上行";
            cell.detailTextLabel.text = [KMFormatters formatBytes:(double)_traffic.upBytes decimals:2];
            cell.detailTextLabel.textColor = theme.greenColor;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"今日下行";
            cell.detailTextLabel.text = [KMFormatters formatBytes:(double)_traffic.downBytes decimals:2];
            cell.detailTextLabel.textColor = theme.amberColor;
        } else {
            cell.textLabel.text = @"今日合计";
            cell.detailTextLabel.text = [KMFormatters formatBytes:(double)_traffic.totalBytes decimals:2];
            cell.detailTextLabel.textColor = theme.blueColor;
        }
    } else {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"最高上行";
            NSString *timeStr = _traffic.peakUpAt > 0 ? [NSString stringWithFormat:@" (%@)", KMFormatLocalTime(_traffic.peakUpAt, @"HH:mm")] : @"";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%@", [KMFormatters formatSpeed:(double)_traffic.peakUpSpeed], timeStr];
            cell.detailTextLabel.textColor = theme.greenColor;
        } else {
            cell.textLabel.text = @"最高下行";
            NSString *timeStr = _traffic.peakDownAt > 0 ? [NSString stringWithFormat:@" (%@)", KMFormatLocalTime(_traffic.peakDownAt, @"HH:mm")] : @"";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%@", [KMFormatters formatSpeed:(double)_traffic.peakDownSpeed], timeStr];
            cell.detailTextLabel.textColor = theme.amberColor;
        }
    }
    return cell;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1 && _errorText.length > 0) {
        return [NSString stringWithFormat:@"提示：%@", _errorText];
    }
    return section == 1 ? @"统计自本地自然日 00:00 起根据实时负载上报积分计算。" : nil;
}

@end
