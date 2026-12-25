#import "KMAdminHubViewController.h"
#import "KMAdminNodesViewController.h"
#import "KMAdminPingViewController.h"
#import "KMAdminExecViewController.h"
#import "KMAdminOpsViewControllers.h"
#import "KMSiteEditorViewController.h"
#import "KMSiteSwitcherViewController.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMVault.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMChromeViews.h"

@implementation KMAdminHubViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"运维";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"站点"
                                         style:UIBarButtonItemStyleBordered
                                        target:self
                                        action:@selector(openSites)];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(stateChanged)
                                                 name:KMClusterStateDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(stateChanged)
                                                 name:KMSettingsDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self stateChanged];
}

- (void)stateChanged {
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];
    [self.tableView reloadData];
}

- (void)openSites {
    KMSiteSwitcherViewController *svc = [[KMSiteSwitcherViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:svc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)openLoginWithMode:(KMAuthMode)mode {
    KMServerProfile *srv = [KMClusterStore sharedStore].activeServer;
    KMSiteEditorViewController *evc = [[KMSiteEditorViewController alloc] initWithProfile:srv preferredAuthMode:mode];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:evc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)logoutToGuest {
    KMClusterStore *store = [KMClusterStore sharedStore];
    KMServerProfile *srv = [store.activeServer copy];
    KMRpcClient *client = store.activeClient;
    if (!srv) return;
    [client logoutWithCompletion:^{
        srv.authMode = KMAuthModeGuest;
        srv.username = @"";
        [store updateServer:srv newApiKey:nil clearSecrets:YES];
        [store refreshAll:YES];
    }];
}

#pragma mark - Table DataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    KMClusterStore *store = [KMClusterStore sharedStore];
    if (!store.activeServer || !store.me.isAdmin) return 1;
    return 3; // Profile + 6 Ops Tools + Web Console
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    KMClusterStore *store = [KMClusterStore sharedStore];
    if (!store.activeServer) return @"后台运维中心";
    if (!store.me.isAdmin) return [NSString stringWithFormat:@"当前站点：%@", [store.activeServer displayTitle]];
    if (section == 0) return @"管理员会话状态";
    if (section == 1) return @"核心运维工作台";
    return @"外部辅助工具";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    KMClusterStore *store = [KMClusterStore sharedStore];
    if (!store.me.isAdmin) {
        return @"需要管理员密码（支持 2FA 两步验证）或 API Key 鉴权后方可执行节点编辑、流量校准、远程命令与审计操作。";
    }
    if (section == 1) return @"全部后台操作均直连面板 JSON-RPC / Admin REST 接口并附带会话 Cookie 与 2FA 校验。";
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    KMClusterStore *store = [KMClusterStore sharedStore];
    if (!store.activeServer || !store.me.isAdmin) return 2;
    if (section == 0) return 2;
    if (section == 1) return 6;
    return 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    KMClusterStore *store = [KMClusterStore sharedStore];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.textLabel.font = [KMTheme boldFont:14.5f];
    cell.detailTextLabel.font = [KMTheme regularFont:11.5f];

    if (!store.activeServer) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"尚未配置监控面板";
            cell.detailTextLabel.text = @"请先添加服务器地址再管理节点";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"添加 Komari 面板 (管理员)";
            cell.textLabel.textColor = theme.accentColor;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }

    if (!store.me.isAdmin) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"使用管理员账号密码登录 (含 2FA)";
            cell.detailTextLabel.text = @"获取完整节点增删、下发脚本与批量指令权限";
            cell.textLabel.textColor = theme.accentColor;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"配置 API Key 密钥登录";
            cell.detailTextLabel.text = @"通过 Bearer Token 免密直连管理接口";
            cell.textLabel.textColor = theme.greenColor;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            NSString *who = store.me.isApiKey ? @"API Key 已认证" : (store.me.username.length ? store.me.username : @"管理员");
            cell.textLabel.text = [NSString stringWithFormat:@"● %@ (%@)", who, [store.activeServer hostLabel]];
            cell.detailTextLabel.text = [NSString stringWithFormat:@"服务端 v%@ · 2FA %@",
                                         store.serverVersion.version.length ? store.serverVersion.version : @"—",
                                         store.me.twoFaEnabled ? @"已开启" : @"未开启"];
            cell.textLabel.textColor = theme.greenColor;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"退出登录并切换回访客模式";
            cell.textLabel.textColor = theme.redColor;
            cell.detailTextLabel.text = @"销毁服务端 Session 并清理本地凭证";
        }
        return cell;
    }

    if (indexPath.section == 1) {
        NSArray *items = @[
            @[@"节点管理与安装", @"增删节点、生成安装命令/二维码、流量校准/重置"],
            @[@"Ping 延迟探测任务", @"创建编辑 ICMP/TCP/HTTP 拨测与绑定目标节点"],
            @[@"批量远程命令执行", @"向多台服务器统一下发 Shell 并回传退出码"],
            @[@"离线告警与通知规则", @"开启离线通知、调整宽限期及测试通道推送"],
            @[@"系统安全审计日志", @"检索登录、命令执行及监控告警事件记录"],
            @[@"在线登录会话管理", @"查看活跃管理终端设备、单端踢下线或全部注销"]
        ];
        NSArray *pair = items[(NSUInteger)indexPath.row];
        cell.textLabel.text = pair[0];
        cell.detailTextLabel.text = pair[1];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    cell.textLabel.text = @"在 Safari 中打开 Web 后台";
    cell.detailTextLabel.text = [store.activeServer.baseUrl stringByAppendingString:@"/admin"];
    cell.textLabel.textColor = theme.blueColor;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    KMClusterStore *store = [KMClusterStore sharedStore];

    if (!store.activeServer) {
        if (indexPath.row == 1) [self openLoginWithMode:KMAuthModePassword];
        return;
    }
    if (!store.me.isAdmin) {
        [self openLoginWithMode:(indexPath.row == 0 ? KMAuthModePassword : KMAuthModeApiKey)];
        return;
    }

    if (indexPath.section == 0) {
        if (indexPath.row == 1) [self logoutToGuest];
        return;
    }
    if (indexPath.section == 2) {
        NSString *uStr = [store.activeServer.baseUrl stringByAppendingString:@"/admin"];
        NSURL *u = [NSURL URLWithString:uStr];
        if (u) [[UIApplication sharedApplication] openURL:u];
        return;
    }

    UIViewController *nextVC = nil;
    switch (indexPath.row) {
        case 0: nextVC = [[KMAdminNodesViewController alloc] init]; break;
        case 1: nextVC = [[KMAdminPingViewController alloc] init]; break;
        case 2: nextVC = [[KMAdminExecViewController alloc] init]; break;
        case 3: nextVC = [[KMAdminOfflineNotifVC alloc] init]; break;
        case 4: nextVC = [[KMAdminLogsVC alloc] init]; break;
        case 5: nextVC = [[KMAdminSessionsVC alloc] init]; break;
        default: break;
    }
    if (nextVC) [self.navigationController pushViewController:nextVC animated:YES];
}

@end
