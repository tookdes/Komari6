#import "KMProviderDetailViewController.h"
#import "KMClusterStore.h"
#import "KMFlagBadge.h"
#import "KMTheme.h"

@interface KMProviderDetailViewController ()
@property (nonatomic, strong) KMNodeInfo *node;
@property (nonatomic, strong) KMNodeProviderMetadata *meta;
@property (nonatomic, assign) BOOL refreshing;
@end

@implementation KMProviderDetailViewController

- (instancetype)initWithNode:(KMNodeInfo *)node metadata:(KMNodeProviderMetadata *)metadata {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _node = node;
        _meta = metadata;
        self.title = @"归属网络与 IP 定位";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"刷新位置"
                                         style:UIBarButtonItemStyleBordered
                                        target:self
                                        action:@selector(forceRefreshGeo)];
}

- (void)forceRefreshGeo {
    if (_refreshing) return;
    _refreshing = YES;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    BOOL allowGeo = [KMClusterStore sharedStore].settings.enableIpGeoLookup;
    [[KMProviderService sharedService] resolveNode:_node
                                    allowGeoLookup:allowGeo
                                      forceRefresh:YES
                                        completion:^(KMNodeProviderMetadata *meta) {
        self.refreshing = NO;
        self.navigationItem.rightBarButtonItem.enabled = YES;
        self.meta = meta;
        [self.tableView reloadData];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"商誉与自治系统";
        case 1: return @"IP 地理位置库结果";
        default: return @"公网地址 (点按复制)";
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    if (section == 1) return 4;
    return 2;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    cell.detailTextLabel.font = [KMTheme regularFont:13.0f];
    cell.selectionStyle = (indexPath.section == 2) ? UITableViewCellSelectionStyleBlue : UITableViewCellSelectionStyleNone;

    if (indexPath.section == 0) {
        KMProviderResolveResult *p = _meta.provider;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"综合识别";
            cell.detailTextLabel.text = p.displayName.length > 0 ? p.displayName : @"未识别";
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"VPS 商家";
            cell.detailTextLabel.text = p.seller.name.length > 0 ? [NSString stringWithFormat:@"%@ (%@)", p.seller.name, [p.seller sourceLabel]] : @"—";
        } else {
            cell.textLabel.text = @"ASN / 上游网络";
            NSString *asn = _meta.geo.asn.length > 0 ? _meta.geo.asn : @"—";
            NSString *net = p.network.name.length > 0 ? [NSString stringWithFormat:@"%@ · %@", p.network.name, asn] : asn;
            cell.detailTextLabel.text = net;
        }
    } else if (indexPath.section == 1) {
        KMIpGeoInfo *geo = _meta.geo;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"城市 / 地区";
            cell.detailTextLabel.text = _meta.cityOrRegion.length > 0 ? _meta.cityOrRegion : @"未知";
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"归属组织 Org";
            cell.detailTextLabel.text = geo.org.length > 0 ? geo.org : @"—";
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"查询数据源";
            cell.detailTextLabel.text = geo.source.length > 0
                ? [NSString stringWithFormat:@"%@%@", geo.source, geo.fromCache ? @" (缓存)" : @""]
                : (_meta.geoEnabled ? @"无结果" : @"已在设置中关闭");
        } else {
            cell.textLabel.text = @"经纬度";
            if (geo.lat && geo.lng) {
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%.3f, %.3f", [geo.lat doubleValue], [geo.lng doubleValue]];
            } else {
                cell.detailTextLabel.text = @"—";
            }
        }
    } else {
        cell.detailTextLabel.font = [KMTheme monoFont:12.0f];
        if (indexPath.row == 0) {
            cell.textLabel.text = @"IPv4";
            cell.detailTextLabel.text = _node.ipv4.length > 0 ? _node.ipv4 : @"无";
        } else {
            cell.textLabel.text = @"IPv6";
            cell.detailTextLabel.text = _node.ipv6.length > 0 ? _node.ipv6 : @"无";
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 2) return;
    NSString *ip = (indexPath.row == 0) ? _node.ipv4 : _node.ipv6;
    if (ip.length == 0) return;
    [UIPasteboard generalPasteboard].string = ip;
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"已复制 IP"
                                                message:ip
                                               delegate:nil
                                      cancelButtonTitle:@"好"
                                      otherButtonTitles:nil];
    [av show];
}

@end
