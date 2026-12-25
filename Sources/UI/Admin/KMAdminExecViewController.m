#import "KMAdminExecViewController.h"
#import "KMGroupedTableViewController.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMKomariModels.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"
#import "KMChromeViews.h"

@interface KMExecNodeSelectVC : KMGroupedTableViewController
@property (nonatomic, strong) NSMutableSet *selected;
@property (nonatomic, copy) void (^onDone)(NSSet *selected);
@end

@implementation KMExecNodeSelectVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"选择执行目标";
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"确定" style:UIBarButtonItemStyleDone target:self action:@selector(done)];
}

- (void)done {
    if (self.onDone) self.onDone(_selected);
    [self.navigationController popViewControllerAnimated:YES];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[KMClusterStore sharedStore].nodes.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    KMNodeInfo *n = [KMClusterStore sharedStore].nodes[(NSUInteger)indexPath.row];
    cell.imageView.image = [KMFlagBadge flagImageForRegion:n.regionCode size:CGSizeMake(20, 14)];
    cell.textLabel.text = n.name.length ? n.name : n.uuid;
    cell.textLabel.font = [KMTheme boldFont:14.0f];
    cell.accessoryType = [_selected containsObject:n.uuid] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    KMNodeInfo *n = [KMClusterStore sharedStore].nodes[(NSUInteger)indexPath.row];
    if ([_selected containsObject:n.uuid]) [_selected removeObject:n.uuid];
    else [_selected addObject:n.uuid];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

@end

@interface KMExecTaskDetailVC : KMGroupedTableViewController
@property (nonatomic, strong) KMExecTask *task;
@end

@implementation KMExecTaskDetailVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"执行输出回执";
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
}

- (NSString *)nameForUuid:(NSString *)uuid {
    for (KMNodeInfo *n in [KMClusterStore sharedStore].nodes) {
        if ([n.uuid isEqualToString:uuid]) return n.name.length ? n.name : uuid;
    }
    return uuid ?: @"未知主机";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _task.results.count > 0 ? (NSInteger)_task.results.count : 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_task.results.count == 0) return 54.0f;
    return 116.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    if (_task.results.count == 0) {
        cell.textLabel.text = @"任务正在节点上执行或暂无回执";
        return cell;
    }

    KMExecTaskResult *r = _task.results[(NSUInteger)indexPath.row];
    CGFloat w = cell.contentView.bounds.size.width;

    UILabel *hdr = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, w - 90, 18)];
    hdr.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    hdr.backgroundColor = [UIColor clearColor];
    hdr.font = [KMTheme boldFont:13.0f];
    hdr.textColor = theme.textPrimary;
    hdr.text = [self nameForUuid:r.client];
    [cell.contentView addSubview:hdr];

    UILabel *code = [[UILabel alloc] initWithFrame:CGRectMake(w - 76, 8, 64, 18)];
    code.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    code.backgroundColor = [UIColor clearColor];
    code.font = [KMTheme monoBoldFont:11.5f];
    code.textAlignment = NSTextAlignmentRight;
    if (r.exitCode) {
        NSInteger ec = [r.exitCode integerValue];
        code.text = [NSString stringWithFormat:@"Exit %ld", (long)ec];
        code.textColor = (ec == 0) ? theme.greenColor : theme.redColor;
    } else {
        code.text = @"执行中";
        code.textColor = theme.amberColor;
    }
    [cell.contentView addSubview:code];

    UITextView *tv = [[UITextView alloc] initWithFrame:CGRectMake(10, 30, w - 20, 76)];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    tv.editable = NO;
    tv.font = [KMTheme monoFont:10.5f];
    tv.backgroundColor = [UIColor colorWithRed:0.08f green:0.10f blue:0.14f alpha:1.0f];
    tv.textColor = [UIColor colorWithWhite:0.90f alpha:1.0f];
    tv.text = r.result.length ? r.result : @"(无 stdout/stderr 输出)";
    tv.layer.cornerRadius = 5.0f;
    [cell.contentView addSubview:tv];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (_task.results.count == 0) return;
    KMExecTaskResult *r = _task.results[(NSUInteger)indexPath.row];
    if (r.result.length > 0) {
        [UIPasteboard generalPasteboard].string = r.result;
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"已复制输出日志" message:nil delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
    }
}

@end

@interface KMAdminExecViewController () <UIAlertViewDelegate>
@property (nonatomic, strong) NSMutableSet *selectedClients;
@property (nonatomic, strong) UITextView *cmdView;
@property (nonatomic, strong) NSArray *tasks;
@property (nonatomic, assign) BOOL executing;
@end

@implementation KMAdminExecViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"批量远程命令";
        _selectedClients = [NSMutableSet set];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];

    _cmdView = [[UITextView alloc] initWithFrame:CGRectMake(10, 8, 280, 74)];
    _cmdView.font = [KMTheme monoFont:12.5f];
    _cmdView.backgroundColor = [UIColor colorWithRed:0.08f green:0.11f blue:0.15f alpha:1.0f];
    _cmdView.textColor = [UIColor colorWithRed:0.35f green:0.95f blue:0.70f alpha:1.0f];
    _cmdView.text = @"uptime";
    _cmdView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _cmdView.autocorrectionType = UITextAutocorrectionTypeNo;
    _cmdView.layer.cornerRadius = 6.0f;

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(reloadTasks) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [self reloadTasks];
}

- (void)reloadTasks {
    [[KMClusterStore sharedStore].activeClient adminGetTasks:^(NSArray *tasks, NSError *error) {
        [self.refreshControl endRefreshing];
        if (!error) {
            self.tasks = tasks ?: @[];
            [self.tableView reloadData];
        }
    }];
}

- (void)runCommandWith2FA:(NSString *)twoFa {
    [self.view endEditing:YES];
    NSString *cmd = KMTrim(_cmdView.text);
    if (cmd.length == 0 || _selectedClients.count == 0) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"请先勾选目标节点并输入 Shell 命令"
                                                    message:nil delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
        return;
    }

    _executing = YES;
    [self.tableView reloadData];
    [[KMClusterStore sharedStore].activeClient adminExecCommand:cmd
                                                       clients:[_selectedClients allObjects]
                                                 twoFactorCode:twoFa
                                                    completion:^(NSString *taskId, NSError *error) {
        self.executing = NO;
        if (error) {
            if (KMErrorNeeds2FA(error)) {
                UIAlertView *prompt = [[UIAlertView alloc] initWithTitle:@"需要两步验证 (2FA)"
                                                                 message:@"执行高危批量指令前请输入 6 位动态验证码："
                                                                delegate:self
                                                       cancelButtonTitle:@"取消"
                                                       otherButtonTitles:@"校验并执行", nil];
                prompt.alertViewStyle = UIAlertViewStylePlainTextInput;
                prompt.tag = 2001;
                [prompt textFieldAtIndex:0].keyboardType = UIKeyboardTypeNumberPad;
                [prompt show];
            } else {
                UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"下发失败" message:error.localizedDescription delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
                [av show];
            }
            [self.tableView reloadData];
            return;
        }
        [self reloadTasks];
    }];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag == 2001 && buttonIndex != alertView.cancelButtonIndex) {
        [self runCommandWith2FA:KMTrim([alertView textFieldAtIndex:0].text)];
    }
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [self.view endEditing:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"新建批量指令" : @"最近执行记录";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    return _tasks.count > 0 ? (NSInteger)_tasks.count : 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 && indexPath.row == 1) return 90.0f;
    if (indexPath.section == 0 && indexPath.row == 2) return 54.0f;
    return 48.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        [theme styleGroupedCell:cell];
        if (indexPath.row == 0) {
            cell.textLabel.text = @"目标服务器";
            cell.textLabel.font = [KMTheme boldFont:13.5f];
            cell.detailTextLabel.text = [NSString stringWithFormat:@"已选 %ld / %ld 台",
                                         (long)_selectedClients.count,
                                         (long)[KMClusterStore sharedStore].nodes.count];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 1) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            _cmdView.frame = CGRectMake(10, 8, cell.contentView.bounds.size.width - 20, 74);
            _cmdView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [cell.contentView addSubview:_cmdView];
        } else {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            KMGlossyButton *btn = [KMGlossyButton buttonWithTitle:(_executing ? @"正在下发..." : @"立即下发执行")
                                                            style:KMGlossyButtonStyleCobalt];
            btn.frame = CGRectMake(12, 6, cell.contentView.bounds.size.width - 24, 42);
            btn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            btn.enabled = !_executing;
            [btn addTarget:self action:@selector(execTapped) forControlEvents:UIControlEventTouchUpInside];
            [cell.contentView addSubview:btn];
        }
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    if (_tasks.count == 0) {
        cell.textLabel.text = @"暂无批量执行任务记录";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    KMExecTask *t = _tasks[(NSUInteger)indexPath.row];
    cell.textLabel.text = t.command.length ? t.command : t.taskId;
    cell.textLabel.font = [KMTheme monoBoldFont:13.0f];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"目标 %ld 台 · 回执 %ld 条 · ID %@",
                                 (long)t.clients.count, (long)t.results.count, t.taskId ?: @""];
    cell.detailTextLabel.font = [KMTheme regularFont:11.0f];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)execTapped {
    [self runCommandWith2FA:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 0) {
        KMExecNodeSelectVC *nvc = [[KMExecNodeSelectVC alloc] initWithStyle:UITableViewStyleGrouped];
        nvc.selected = [_selectedClients mutableCopy];
        __weak typeof(self) weakSelf = self;
        nvc.onDone = ^(NSSet *sel) {
            weakSelf.selectedClients = [sel mutableCopy];
            [weakSelf.tableView reloadData];
        };
        [self.navigationController pushViewController:nvc animated:YES];
    } else if (indexPath.section == 1 && _tasks.count > 0) {
        KMExecTask *t = _tasks[(NSUInteger)indexPath.row];
        KMExecTaskDetailVC *dvc = [[KMExecTaskDetailVC alloc] initWithStyle:UITableViewStyleGrouped];
        dvc.task = t;
        [self.navigationController pushViewController:dvc animated:YES];
    }
}

@end
