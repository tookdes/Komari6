#import "KMSettingsViewController.h"
#import "KMSiteSwitcherViewController.h"
#import "KMSiteEditorViewController.h"
#import "KMClusterStore.h"
#import "KMExRateService.h"
#import "KMProviderService.h"
#import "KMSnapshotCache.h"
#import "KMTheme.h"

@interface KMSettingsViewController () <UIActionSheetDelegate, UIAlertViewDelegate>
@property (nonatomic, assign) NSInteger activeActionSheetTag;
@property (nonatomic, assign) NSInteger activeAlertTag;
@end

@implementation KMSettingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"设置";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshAppearance)
                                                 name:KMSettingsDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshAppearance)
                                                 name:KMServersDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshAppearance];
}

- (void)refreshAppearance {
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];
    [self.tableView reloadData];
}

#pragma mark - Table DataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 5;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"站点面板与连接";
        case 1: return @"iOS 6 拟物化皮肤与底座模式";
        case 2: return @"监控采样、资产汇率与 IPGeo";
        case 3: return @"本地阈值告警规则";
        default: return @"缓存维护与版本信息";
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return @"开启“桌面底座常亮监控”后将禁用自动锁屏（idleTimerDisabled），适合将老设备插上电源作为桌面实时机柜监控屏幕。";
    }
    if (section == 4) {
        return @"Komari Monitor for iOS 6 (ARMv7) · 底层使用自研 OpenSSL 1.1.1w 传输栈支持 TLS 1.3 与 SNI。";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 2;
        case 1: return 3;
        case 2: return 5;
        case 3: return 6;
        default: return 3;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    KMClusterStore *store = [KMClusterStore sharedStore];
    KMAppSettings *st = store.settings;

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.textLabel.font = [KMTheme boldFont:14.0f];
    cell.detailTextLabel.font = [KMTheme regularFont:13.0f];

    if (indexPath.section == 0) {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"切换或管理监控站点";
            cell.detailTextLabel.text = store.activeServer ? [store.activeServer displayTitle] : @"未选择";
        } else {
            cell.textLabel.text = @"新增 Komari 监控面板";
            cell.textLabel.textColor = theme.accentColor;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"共 %ld 个", (long)store.servers.count];
        }
        return cell;
    }

    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"视觉皮肤主题";
            cell.detailTextLabel.text = [KMAppSettings displayNameForSkin:st.skin];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 1) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"紧凑主机列表卡片";
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
            sw.on = st.compactCards;
            [sw addTarget:self action:@selector(toggleCompact:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        } else {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"桌面底座常亮监控 (防锁屏)";
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
            sw.on = st.dockAlwaysOn;
            [sw addTarget:self action:@selector(toggleDockAlwaysOn:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        }
        return cell;
    }

    if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"实时采样刷新频率";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"每 %ld 秒", (long)st.refreshSeconds];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"资产成本折算币种";
            cell.detailTextLabel.text = st.displayCurrency ?: @"CNY";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"主机到期提前预警";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld 天内", (long)st.expiryWarningDays];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 3) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"启用 IPGeo / ASN 在线查询";
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
            sw.on = st.enableIpGeoLookup;
            [sw addTarget:self action:@selector(toggleIpGeo:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        } else {
            cell.textLabel.text = @"立即在线刷新汇率表";
            cell.textLabel.textColor = theme.blueColor;
            cell.detailTextLabel.text = @"Frankfurter/FX";
        }
        return cell;
    }

    if (indexPath.section == 3) {
        if (indexPath.row == 0) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"启用本地告警提醒";
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
            sw.on = st.alertsEnabled;
            [sw addTarget:self action:@selector(toggleAlertsEnabled:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        } else if (indexPath.row == 1) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"节点掉线/恢复提醒";
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
            sw.on = st.alertOnOffline;
            [sw addTarget:self action:@selector(toggleAlertOffline:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        } else if (indexPath.row == 2) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"主机到期本地推送提醒";
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
            sw.on = st.alertOnExpiry;
            [sw addTarget:self action:@selector(toggleAlertExpiry:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"CPU 告警阈值";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%", (long)st.alertCpuThreshold];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 4) {
            cell.textLabel.text = @"内存 告警阈值";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%", (long)st.alertRamThreshold];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"流量配额告警阈值";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%", (long)st.alertTrafficThreshold];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }

    // Section 4
    if (indexPath.row == 0) {
        cell.textLabel.text = @"清理 IP 地理位置本地缓存";
        cell.textLabel.textColor = theme.amberColor;
    } else if (indexPath.row == 1) {
        cell.textLabel.text = @"清理站点冷启动快照缓存";
        cell.textLabel.textColor = theme.amberColor;
    } else {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"客户端版本";
        cell.detailTextLabel.text = @"1.3.3-ios6 (OpenSSL 1.1.1w)";
    }
    return cell;
}

#pragma mark - Switch Handlers

- (void)toggleCompact:(UISwitch *)sw {
    [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.compactCards = sw.on; }];
}

- (void)toggleDockAlwaysOn:(UISwitch *)sw {
    [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.dockAlwaysOn = sw.on; }];
}

- (void)toggleIpGeo:(UISwitch *)sw {
    [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.enableIpGeoLookup = sw.on; }];
}

- (void)toggleAlertsEnabled:(UISwitch *)sw {
    [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.alertsEnabled = sw.on; }];
}

- (void)toggleAlertOffline:(UISwitch *)sw {
    [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.alertOnOffline = sw.on; }];
}

- (void)toggleAlertExpiry:(UISwitch *)sw {
    [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.alertOnExpiry = sw.on; }];
}

#pragma mark - Row Selection

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            KMSiteSwitcherViewController *svc = [[KMSiteSwitcherViewController alloc] init];
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:svc];
            [self presentViewController:nav animated:YES completion:nil];
        } else {
            KMSiteEditorViewController *evc = [[KMSiteEditorViewController alloc] initWithProfile:nil];
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:evc];
            [self presentViewController:nav animated:YES completion:nil];
        }
        return;
    }

    if (indexPath.section == 1 && indexPath.row == 0) {
        _activeActionSheetTag = 101;
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"选择 iOS 6 拟物化皮肤"
                                                           delegate:self
                                                  cancelButtonTitle:@"取消"
                                             destructiveButtonTitle:nil
                                                  otherButtonTitles:@"经典拉丝银蓝", @"翡翠机房亚麻", @"深邃机架底座", nil];
        [sheet showInView:self.tabBarController.view ?: self.view];
        return;
    }

    if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            _activeActionSheetTag = 201;
            UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"实时轮询/重采样频率"
                                                               delegate:self
                                                      cancelButtonTitle:@"取消"
                                                 destructiveButtonTitle:nil
                                                      otherButtonTitles:@"2 秒", @"3 秒", @"5 秒", @"10 秒", @"30 秒", nil];
            [sheet showInView:self.tabBarController.view ?: self.view];
        } else if (indexPath.row == 1) {
            _activeActionSheetTag = 202;
            UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"选择资产计价显示币种"
                                                               delegate:self
                                                      cancelButtonTitle:@"取消"
                                                 destructiveButtonTitle:nil
                                                      otherButtonTitles:@"CNY (人民币)", @"USD (美元)", @"EUR (欧元)", @"GBP (英镑)", @"HKD (港币)", @"JPY (日元)", nil];
            [sheet showInView:self.tabBarController.view ?: self.view];
        } else if (indexPath.row == 2) {
            _activeActionSheetTag = 203;
            UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"主机到期提前预警天数"
                                                               delegate:self
                                                      cancelButtonTitle:@"取消"
                                                 destructiveButtonTitle:nil
                                                      otherButtonTitles:@"3 天", @"7 天", @"14 天", @"30 天", nil];
            [sheet showInView:self.tabBarController.view ?: self.view];
        } else if (indexPath.row == 4) {
            [[KMExRateService sharedService] refreshForce:YES completion:^(NSDictionary *rates) {
                UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"汇率表已更新"
                                                            message:[NSString stringWithFormat:@"USD/CNY ≈ %.4f", [rates[@"CNY"] doubleValue]]
                                                           delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
                [av show];
            }];
        }
        return;
    }

    if (indexPath.section == 3 && indexPath.row >= 3) {
        _activeAlertTag = 300 + indexPath.row;
        KMAppSettings *st = [KMClusterStore sharedStore].settings;
        NSInteger cur = (indexPath.row == 3) ? st.alertCpuThreshold : (indexPath.row == 4 ? st.alertRamThreshold : st.alertTrafficThreshold);
        NSString *title = (indexPath.row == 3) ? @"CPU 告警百分比 (1-100)" : (indexPath.row == 4 ? @"内存 告警百分比 (1-100)" : @"流量 告警百分比 (1-100)");
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:title message:nil delegate:self cancelButtonTitle:@"取消" otherButtonTitles:@"确定", nil];
        av.alertViewStyle = UIAlertViewStylePlainTextInput;
        [av textFieldAtIndex:0].keyboardType = UIKeyboardTypeNumberPad;
        [av textFieldAtIndex:0].text = [NSString stringWithFormat:@"%ld", (long)cur];
        [av show];
        return;
    }

    if (indexPath.section == 4) {
        if (indexPath.row == 0) {
            NSInteger cnt = [[KMProviderService sharedService] clearCache];
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"已清理 GeoIP 缓存"
                                                        message:[NSString stringWithFormat:@"共清理 %ld 条记录", (long)cnt]
                                                       delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
        } else if (indexPath.row == 1) {
            [[KMSnapshotCache sharedCache] clearAllSnapshots];
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"已清理快照缓存"
                                                        message:@"下次切换将重新从服务器全量拉取"
                                                       delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
        }
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    KMClusterStore *store = [KMClusterStore sharedStore];
    if (_activeActionSheetTag == 101 && buttonIndex >= 0 && buttonIndex <= 2) {
        [store updateSettings:^(KMAppSettings *s) {
            s.skin = (KMSkinType)buttonIndex;
        }];
    } else if (_activeActionSheetTag == 201) {
        NSInteger secs[] = {2, 3, 5, 10, 30};
        if (buttonIndex >= 0 && buttonIndex < 5) {
            NSInteger val = secs[buttonIndex];
            [store updateSettings:^(KMAppSettings *s) { s.refreshSeconds = val; }];
        }
    } else if (_activeActionSheetTag == 202) {
        NSArray *codes = @[@"CNY", @"USD", @"EUR", @"GBP", @"HKD", @"JPY"];
        if (buttonIndex >= 0 && buttonIndex < (NSInteger)codes.count) {
            NSString *code = codes[(NSUInteger)buttonIndex];
            [store updateSettings:^(KMAppSettings *s) { s.displayCurrency = code; }];
        }
    } else if (_activeActionSheetTag == 203) {
        NSInteger days[] = {3, 7, 14, 30};
        if (buttonIndex >= 0 && buttonIndex < 4) {
            NSInteger val = days[buttonIndex];
            [store updateSettings:^(KMAppSettings *s) { s.expiryWarningDays = val; }];
        }
    }
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == alertView.cancelButtonIndex) return;
    NSInteger val = MAX(10, MIN(100, [[alertView textFieldAtIndex:0].text integerValue]));
    if (_activeAlertTag == 303) {
        [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.alertCpuThreshold = val; }];
    } else if (_activeAlertTag == 304) {
        [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.alertRamThreshold = val; }];
    } else if (_activeAlertTag == 305) {
        [[KMClusterStore sharedStore] updateSettings:^(KMAppSettings *s) { s.alertTrafficThreshold = val; }];
    }
}

@end
