#import "KMAdminPingViewController.h"
#import "KMGroupedTableViewController.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMKomariModels.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"

@interface KMPingNodeMultiPickerVC : KMGroupedTableViewController
@property (nonatomic, strong) NSMutableSet *selectedUuids;
@property (nonatomic, copy) void (^onDone)(NSArray *uuids);
@end

@implementation KMPingNodeMultiPickerVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"选择绑定节点";
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"确定" style:UIBarButtonItemStyleDone target:self action:@selector(done)];
}

- (void)done {
    if (self.onDone) self.onDone([_selectedUuids allObjects]);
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
    cell.accessoryType = [_selectedUuids containsObject:n.uuid] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    KMNodeInfo *n = [KMClusterStore sharedStore].nodes[(NSUInteger)indexPath.row];
    if ([_selectedUuids containsObject:n.uuid]) [_selectedUuids removeObject:n.uuid];
    else [_selectedUuids addObject:n.uuid];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

@end

@interface KMAdminPingEditorVC : KMGroupedTableViewController <UITextFieldDelegate>
@property (nonatomic, strong) KMAdminPingTask *task;
@property (nonatomic, copy) void (^onSaved)(void);
@property (nonatomic, strong) UITextField *nameF;
@property (nonatomic, strong) UITextField *targetF;
@property (nonatomic, strong) UITextField *intervalF;
@property (nonatomic, strong) UISegmentedControl *typeSeg;
@property (nonatomic, strong) UISwitch *defaultOnSw;
@property (nonatomic, strong) NSMutableSet *clientsSet;
@end

@implementation KMAdminPingEditorVC

- (instancetype)initWithTask:(KMAdminPingTask *)task {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _task = task;
        _clientsSet = task.clients ? [NSMutableSet setWithArray:task.clients] : [NSMutableSet set];
        self.title = task ? @"编辑 Ping 任务" : @"新建 Ping 任务";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"保存" style:UIBarButtonItemStyleDone target:self action:@selector(saveTask)];

    _nameF = [self tf:_task.name ?: @"" ph:@"例如 上海电信" kb:UIKeyboardTypeDefault];
    _targetF = [self tf:_task.target ?: @"" ph:@"IP 或域名 (或 URL)" kb:UIKeyboardTypeURL];
    _intervalF = [self tf:[NSString stringWithFormat:@"%ld", (long)(_task ? _task.interval : 60)] ph:@"60" kb:UIKeyboardTypeNumberPad];

    _typeSeg = [[UISegmentedControl alloc] initWithItems:@[@"ICMP", @"TCP", @"HTTP"]];
    _typeSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    _typeSeg.tintColor = theme.navTintColor;
    NSString *tp = [_task.type lowercaseString];
    if ([tp isEqualToString:@"tcp"]) _typeSeg.selectedSegmentIndex = 1;
    else if ([tp isEqualToString:@"http"]) _typeSeg.selectedSegmentIndex = 2;
    else _typeSeg.selectedSegmentIndex = 0;

    _defaultOnSw = [[UISwitch alloc] initWithFrame:CGRectZero];
    _defaultOnSw.on = _task ? _task.defaultOn : YES;
}

- (UITextField *)tf:(NSString *)t ph:(NSString *)ph kb:(UIKeyboardType)kb {
    UITextField *tf = [[KMTheme current] themedTextFieldWithPlaceholder:ph
                                                                   text:t
                                                           keyboardType:kb
                                                                 secure:NO
                                                          textAlignment:NSTextAlignmentRight];
    tf.frame = CGRectMake(0, 0, 175, 30);
    tf.font = [KMTheme regularFont:13.5f];
    tf.delegate = self;
    return tf;
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    return YES;
}

- (void)saveTask {
    [self.view endEditing:YES];
    NSString *name = KMTrim(_nameF.text);
    NSString *target = KMTrim(_targetF.text);
    NSInteger interval = MAX(10, [_intervalF.text integerValue] ?: 60);
    NSArray *types = @[@"icmp", @"tcp", @"http"];
    NSString *tp = types[(NSUInteger)_typeSeg.selectedSegmentIndex];
    if (name.length == 0 || target.length == 0) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"请填写名称和目标地址" message:nil delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
        return;
    }

    KMRpcClient *client = [KMClusterStore sharedStore].activeClient;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    void (^done)(NSError *) = ^(NSError *error) {
        self.navigationItem.rightBarButtonItem.enabled = YES;
        if (error) {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"保存失败" message:error.localizedDescription delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
            return;
        }
        if (self.onSaved) self.onSaved();
        [self.navigationController popViewControllerAnimated:YES];
    };

    if (_task) {
        _task.name = name;
        _task.target = target;
        _task.type = tp;
        _task.interval = interval;
        _task.defaultOn = _defaultOnSw.on;
        _task.clients = [_clientsSet allObjects];
        [client adminEditPingTask:_task completion:done];
    } else {
        [client adminAddPingTaskWithName:name target:target type:tp interval:interval clients:[_clientsSet allObjects] defaultOn:_defaultOnSw.on completion:done];
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 6;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    if (indexPath.row == 0) {
        cell.textLabel.text = @"任务名称";
        cell.accessoryView = _nameF;
    } else if (indexPath.row == 1) {
        _typeSeg.frame = CGRectMake(12, 7, cell.contentView.bounds.size.width - 24, 30);
        _typeSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [cell.contentView addSubview:_typeSeg];
    } else if (indexPath.row == 2) {
        cell.textLabel.text = @"目标地址";
        cell.accessoryView = _targetF;
    } else if (indexPath.row == 3) {
        cell.textLabel.text = @"探测间隔 (秒)";
        cell.accessoryView = _intervalF;
    } else if (indexPath.row == 4) {
        cell.textLabel.text = @"新增节点默认开启";
        cell.accessoryView = _defaultOnSw;
    } else {
        cell.selectionStyle = UITableViewCellSelectionStyleBlue;
        cell.textLabel.text = @"应用目标节点";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld 台", (long)_clientsSet.count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row == 5) {
        KMPingNodeMultiPickerVC *pvc = [[KMPingNodeMultiPickerVC alloc] initWithStyle:UITableViewStyleGrouped];
        pvc.selectedUuids = [_clientsSet mutableCopy];
        __weak typeof(self) weakSelf = self;
        pvc.onDone = ^(NSArray *uuids) {
            weakSelf.clientsSet = [NSMutableSet setWithArray:uuids];
            [weakSelf.tableView reloadData];
        };
        [self.navigationController pushViewController:pvc animated:YES];
    }
}

@end

@interface KMAdminPingViewController ()
@property (nonatomic, strong) NSArray *tasks;
@end

@implementation KMAdminPingViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"Ping 拨测任务";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addTapped)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(reloadTasks) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    [self reloadTasks];
}

- (void)reloadTasks {
    [[KMClusterStore sharedStore].activeClient adminGetAllPingTasks:^(NSArray *tasks, NSError *error) {
        [self.refreshControl endRefreshing];
        if (!error) {
            self.tasks = tasks ?: @[];
            [self.tableView reloadData];
        }
    }];
}

- (void)addTapped {
    KMAdminPingEditorVC *evc = [[KMAdminPingEditorVC alloc] initWithTask:nil];
    evc.onSaved = ^{ [self reloadTasks]; };
    [self.navigationController pushViewController:evc animated:YES];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _tasks.count > 0 ? (NSInteger)_tasks.count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    if (_tasks.count == 0) {
        cell.textLabel.text = @"暂无 Ping 任务 · 点击右上角 + 新增";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    KMAdminPingTask *t = _tasks[(NSUInteger)indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%@ [%@]", t.name, [t.type uppercaseString]];
    cell.textLabel.font = [KMTheme boldFont:14.0f];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %lds · %ld 台节点",
                                 t.target, (long)t.interval, (long)t.clients.count];
    cell.detailTextLabel.font = [KMTheme monoFont:11.5f];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (_tasks.count == 0) return;
    KMAdminPingTask *t = _tasks[(NSUInteger)indexPath.row];
    KMAdminPingEditorVC *evc = [[KMAdminPingEditorVC alloc] initWithTask:t];
    evc.onSaved = ^{ [self reloadTasks]; };
    [self.navigationController pushViewController:evc animated:YES];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return _tasks.count > 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return @"删除";
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete || indexPath.row >= (NSInteger)_tasks.count) return;
    KMAdminPingTask *t = _tasks[(NSUInteger)indexPath.row];
    [[KMClusterStore sharedStore].activeClient adminDeletePingTasks:@[@(t.taskId)] completion:^(NSError *error) {
        if (!error) [self reloadTasks];
    }];
}

@end
