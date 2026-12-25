#import "KMAdminNodesViewController.h"
#import "KMGroupedTableViewController.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMKomariModels.h"
#import "KMFormatters.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"
#import "KMQRCodeView.h"
#import "KMChromeViews.h"

#pragma mark - Install Script & QR Code VC

@interface KMAdminInstallSheetVC : UIViewController
@property (nonatomic, copy) NSString *nodeName;
@property (nonatomic, copy) NSString *installCmd;
- (instancetype)initWithNodeName:(NSString *)name command:(NSString *)cmd;
@end

@implementation KMAdminInstallSheetVC

- (instancetype)initWithNodeName:(NSString *)name command:(NSString *)cmd {
    self = [super init];
    if (self) {
        _nodeName = [name copy];
        _installCmd = [cmd copy];
        self.title = @"Agent 安装脚本与二维码";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    self.view.backgroundColor = theme.canvasColor;

    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.rightBarButtonItem =
            [[UIBarButtonItem alloc] initWithTitle:@"完成"
                                             style:UIBarButtonItemStyleDone
                                            target:self
                                            action:@selector(closeSelf)];
    }

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:sv];

    CGFloat w = MAX(320.0f, self.view.bounds.size.width);
    UILabel *hdr = [[UILabel alloc] initWithFrame:CGRectMake(14, 14, w - 28, 22)];
    hdr.backgroundColor = [UIColor clearColor];
    hdr.font = [KMTheme boldFont:15.0f];
    hdr.textColor = theme.textPrimary;
    hdr.textAlignment = NSTextAlignmentCenter;
    hdr.text = _nodeName.length ? _nodeName : @"新节点探针接入";
    hdr.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [sv addSubview:hdr];

    CGFloat qrSize = MIN(220.0f, w - 80.0f);
    KMQRCodeView *qr = [[KMQRCodeView alloc] initWithFrame:CGRectMake(floorf((w - qrSize) * 0.5f), 44, qrSize, qrSize)];
    qr.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    qr.text = _installCmd;
    [sv addSubview:qr];

    UITextView *cmdBox = [[UITextView alloc] initWithFrame:CGRectMake(14, 44 + qrSize + 14, w - 28, 92)];
    cmdBox.editable = NO;
    cmdBox.font = [KMTheme monoFont:11.0f];
    cmdBox.backgroundColor = [UIColor colorWithRed:0.08f green:0.11f blue:0.15f alpha:1.0f];
    cmdBox.textColor = [UIColor colorWithRed:0.35f green:0.95f blue:0.70f alpha:1.0f];
    cmdBox.layer.cornerRadius = 8.0f;
    cmdBox.layer.borderColor = theme.cardBorderColor.CGColor;
    cmdBox.layer.borderWidth = 1.0f;
    cmdBox.text = _installCmd;
    cmdBox.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [sv addSubview:cmdBox];

    KMGlossyButton *copyBtn = [KMGlossyButton buttonWithTitle:@"复制一键安装脚本到剪贴板" style:KMGlossyButtonStyleEmerald];
    copyBtn.frame = CGRectMake(14, 44 + qrSize + 116, w - 28, 44);
    copyBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [copyBtn addTarget:self action:@selector(copyCmd) forControlEvents:UIControlEventTouchUpInside];
    [sv addSubview:copyBtn];

    sv.contentSize = CGSizeMake(w, 44 + qrSize + 178);
}

- (void)closeSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)copyCmd {
    [UIPasteboard generalPasteboard].string = _installCmd ?: @"";
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"已复制安装命令"
                                                message:@"请在目标 Linux/VPS 终端以 root 运行"
                                               delegate:nil
                                      cancelButtonTitle:@"好"
                                      otherButtonTitles:nil];
    [av show];
}

@end

#pragma mark - Date Picker Helper

@interface KMDatePickVC : UIViewController
@property (nonatomic, assign) NSTimeInterval initialTs;
@property (nonatomic, copy) void (^onPick)(NSTimeInterval ts);
@property (nonatomic, strong) UIDatePicker *picker;
@end

@implementation KMDatePickVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"选择到期日期";
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    self.view.backgroundColor = theme.canvasColor;

    _picker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0, 12, self.view.bounds.size.width, 216)];
    _picker.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _picker.datePickerMode = UIDatePickerModeDate;
    if ([KMFormatters hasExpiryDate:_initialTs]) {
        _picker.date = [NSDate dateWithTimeIntervalSince1970:_initialTs];
    } else {
        _picker.date = [NSDate dateWithTimeIntervalSinceNow:30 * 86400];
    }
    [self.view addSubview:_picker];

    CGFloat w = MAX(320.0f, self.view.bounds.size.width);
    KMGlossyButton *okBtn = [KMGlossyButton buttonWithTitle:@"确认设定到期日" style:KMGlossyButtonStyleCobalt];
    okBtn.frame = CGRectMake(14, 240, w - 28, 42);
    okBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [okBtn addTarget:self action:@selector(confirmDate) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:okBtn];

    KMGlossyButton *clrBtn = [KMGlossyButton buttonWithTitle:@"清除到期日 (设为空)" style:KMGlossyButtonStyleRuby];
    clrBtn.frame = CGRectMake(14, 292, w - 28, 40);
    clrBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [clrBtn addTarget:self action:@selector(clearDate) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:clrBtn];
}

- (void)confirmDate {
    if (self.onPick) self.onPick([_picker.date timeIntervalSince1970]);
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)clearDate {
    if (self.onPick) self.onPick(0);
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - Traffic Billing Config & Calibration (Komari v1.6+)

@interface KMAdminTrafficCalibrateVC : KMGroupedTableViewController <UITextFieldDelegate>
@property (nonatomic, strong) KMNodeInfo *node;
@property (nonatomic, strong) KMAdminClientTraffic *traffic;
@property (nonatomic, strong) UISegmentedControl *modeSeg;
@property (nonatomic, strong) UITextField *resetDayField;
@property (nonatomic, strong) UITextField *intervalField;
@property (nonatomic, strong) UITextField *tzField;
@property (nonatomic, strong) UITextField *calUpField;
@property (nonatomic, strong) UITextField *calDownField;
@property (nonatomic, strong) UITextField *noteField;
@end

@implementation KMAdminTrafficCalibrateVC

- (instancetype)initWithNode:(KMNodeInfo *)node {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _node = node;
        self.title = @"流量周期与校准";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];

    _modeSeg = [[UISegmentedControl alloc] initWithItems:@[@"跟随Agent", @"按月重置", @"固定天数"]];
    _modeSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    _modeSeg.tintColor = theme.navTintColor;
    _modeSeg.selectedSegmentIndex = 0;

    _resetDayField = [self makeField:@"1" kb:UIKeyboardTypeNumberPad];
    _intervalField = [self makeField:@"30" kb:UIKeyboardTypeNumberPad];
    _tzField = [self makeField:@"Asia/Shanghai" kb:UIKeyboardTypeDefault];
    _calUpField = [self makeField:@"留空不修改" kb:UIKeyboardTypeDecimalPad];
    _calDownField = [self makeField:@"留空不修改" kb:UIKeyboardTypeDecimalPad];
    _noteField = [self makeField:@"iOS6 客户端手动校准" kb:UIKeyboardTypeDefault];

    [self loadTraffic];
}

- (UITextField *)makeField:(NSString *)ph kb:(UIKeyboardType)kb {
    UITextField *tf = [[KMTheme current] themedTextFieldWithPlaceholder:ph
                                                                   text:@""
                                                           keyboardType:kb
                                                                 secure:NO
                                                          textAlignment:NSTextAlignmentRight];
    tf.frame = CGRectMake(0, 0, 150, 30);
    tf.font = [KMTheme monoFont:13.0f];
    tf.delegate = self;
    return tf;
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    return YES;
}

- (void)loadTraffic {
    [[KMClusterStore sharedStore].activeClient adminGetClientTraffic:_node.uuid completion:^(KMAdminClientTraffic *t, NSError *err) {
        if (err) {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"获取流量配置失败"
                                                        message:err.localizedDescription
                                                       delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
            return;
        }
        self.traffic = t;
        if ([t.mode isEqualToString:@"monthly"]) self.modeSeg.selectedSegmentIndex = 1;
        else if ([t.mode isEqualToString:@"fixed_days"]) self.modeSeg.selectedSegmentIndex = 2;
        else self.modeSeg.selectedSegmentIndex = 0;

        self.resetDayField.text = [NSString stringWithFormat:@"%ld", (long)t.resetDay];
        self.intervalField.text = [NSString stringWithFormat:@"%ld", (long)t.intervalDays];
        self.tzField.text = t.timezone.length ? t.timezone : @"Asia/Shanghai";
        [self.tableView reloadData];
    }];
}

- (void)saveConfigTapped {
    [self.view endEditing:YES];
    NSArray *modes = @[@"agent", @"monthly", @"fixed_days"];
    NSString *mode = modes[(NSUInteger)_modeSeg.selectedSegmentIndex];
    NSInteger rd = MAX(1, MIN(31, [_resetDayField.text integerValue] ?: 1));
    NSInteger idays = MAX(1, [_intervalField.text integerValue] ?: 30);
    NSString *tz = KMTrim(_tzField.text).length ? KMTrim(_tzField.text) : @"UTC";

    [[KMClusterStore sharedStore].activeClient adminUpdateTrafficConfigForUuid:_node.uuid
                                                                           mode:mode
                                                                       resetDay:rd
                                                                   intervalDays:idays
                                                                       timezone:tz
                                                                     completion:^(NSError *err) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:(err ? @"保存失败" : @"周期配置已更新")
                                                    message:(err ? err.localizedDescription : @"新计费周期已生效")
                                                   delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
        if (!err) [self loadTraffic];
    }];
}

- (void)calibrateTapped {
    [self.view endEditing:YES];
    double gb = 1024.0 * 1024.0 * 1024.0;
    NSString *upStr = KMTrim(_calUpField.text);
    NSString *dnStr = KMTrim(_calDownField.text);
    NSNumber *upBytes = upStr.length ? @((long long)([upStr doubleValue] * gb)) : nil;
    NSNumber *dnBytes = dnStr.length ? @((long long)([dnStr doubleValue] * gb)) : nil;
    if (!upBytes && !dnBytes) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"请填写上行或下行数值 (GB)"
                                                    message:nil delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
        return;
    }
    [[KMClusterStore sharedStore].activeClient adminCalibrateTrafficForUuid:_node.uuid
                                                                   targetUp:upBytes
                                                                 targetDown:dnBytes
                                                                       note:KMTrim(_noteField.text)
                                                                 completion:^(NSError *err) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:(err ? @"校准失败" : @"流量已校准")
                                                    message:err.localizedDescription
                                                   delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
        if (!err) [self loadTraffic];
    }];
}

- (void)resetCycleTapped {
    [self.view endEditing:YES];
    [[KMClusterStore sharedStore].activeClient adminResetTrafficCycleForUuid:_node.uuid
                                                                        note:@"iOS6 手动重置"
                                                                  completion:^(NSError *err) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:(err ? @"重置失败" : @"当前周期已重置清零")
                                                    message:err.localizedDescription
                                                   delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
        [av show];
        if (!err) [self loadTraffic];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"当前有效用量";
    if (section == 1) return @"计费周期设置";
    return @"手动校准用量 (单位 GB)";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    if (section == 1) return 5;
    return 5;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    cell.detailTextLabel.font = [KMTheme monoFont:12.5f];

    if (indexPath.section == 0) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"周期有效上行 / 下行";
            cell.detailTextLabel.text = _traffic
                ? [NSString stringWithFormat:@"↑%@ / ↓%@", [KMFormatters formatBytes:(double)_traffic.effectiveUp decimals:1], [KMFormatters formatBytes:(double)_traffic.effectiveDown decimals:1]]
                : @"加载中...";
        } else {
            cell.textLabel.text = @"统计窗口";
            cell.detailTextLabel.text = (_traffic && _traffic.cycleStartAt > 0)
                ? [NSString stringWithFormat:@"%@ ~ %@", KMFormatLocalTime(_traffic.cycleStartAt, @"MM-dd"), KMFormatLocalTime(_traffic.cycleEndAt, @"MM-dd")]
                : @"—";
        }
        return cell;
    }

    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            _modeSeg.frame = CGRectMake(12, 7, cell.contentView.bounds.size.width - 24, 30);
            _modeSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [cell.contentView addSubview:_modeSeg];
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"每月重置日 (1-31)";
            cell.accessoryView = _resetDayField;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"间隔天数";
            cell.accessoryView = _intervalField;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"时区";
            cell.accessoryView = _tzField;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"保存周期配置";
            cell.textLabel.textColor = theme.blueColor;
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
        }
        return cell;
    }

    if (indexPath.row == 0) {
        cell.textLabel.text = @"目标上行 (GB)";
        cell.accessoryView = _calUpField;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.row == 1) {
        cell.textLabel.text = @"目标下行 (GB)";
        cell.accessoryView = _calDownField;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.row == 2) {
        cell.textLabel.text = @"校准备注";
        cell.accessoryView = _noteField;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.row == 3) {
        cell.textLabel.text = @"提交校准数值";
        cell.textLabel.textColor = theme.greenColor;
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    } else {
        cell.textLabel.text = @"清零重置当前周期流量";
        cell.textLabel.textColor = theme.redColor;
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == 4) [self saveConfigTapped];
    else if (indexPath.section == 2 && indexPath.row == 3) [self calibrateTapped];
    else if (indexPath.section == 2 && indexPath.row == 4) [self resetCycleTapped];
}

@end

#pragma mark - Node Editor VC

@interface KMAdminNodeEditorVC : KMGroupedTableViewController <UITextFieldDelegate>
@property (nonatomic, strong) KMNodeInfo *node;
@property (nonatomic, copy) void (^onSaved)(void);

@property (nonatomic, strong) UITextField *nameF;
@property (nonatomic, strong) UITextField *regionF;
@property (nonatomic, strong) UITextField *groupF;
@property (nonatomic, strong) UITextField *tagsF;
@property (nonatomic, strong) UITextField *weightF;
@property (nonatomic, strong) UITextField *pubRemarkF;
@property (nonatomic, strong) UITextField *remarkF;
@property (nonatomic, strong) UITextField *priceF;
@property (nonatomic, strong) UITextField *currencyF;
@property (nonatomic, strong) UITextField *cycleF;
@property (nonatomic, strong) UITextField *limitGbF;
@property (nonatomic, strong) UISegmentedControl *limitTypeSeg;
@property (nonatomic, strong) UISwitch *autoRenewSw;
@property (nonatomic, strong) UISwitch *hiddenSw;
@property (nonatomic, assign) NSTimeInterval expiredAt;
@end

@implementation KMAdminNodeEditorVC

- (instancetype)initWithNode:(KMNodeInfo *)node {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _node = node;
        _expiredAt = node.expiredAt;
        self.title = node.name.length ? node.name : @"编辑节点";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    KMTheme *theme = [KMTheme current];
    [theme applyToNavigationBar:self.navigationController.navigationBar];
    [theme applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"保存"
                                         style:UIBarButtonItemStyleDone
                                        target:self
                                        action:@selector(saveNode)];

    _nameF = [self tf:_node.name kb:UIKeyboardTypeDefault];
    _regionF = [self tf:_node.region kb:UIKeyboardTypeDefault];
    _groupF = [self tf:_node.group kb:UIKeyboardTypeDefault];
    _tagsF = [self tf:_node.tags kb:UIKeyboardTypeDefault];
    _weightF = [self tf:[NSString stringWithFormat:@"%ld", (long)_node.weight] kb:UIKeyboardTypeNumberPad];
    _pubRemarkF = [self tf:_node.publicRemark kb:UIKeyboardTypeDefault];
    _remarkF = [self tf:_node.remark kb:UIKeyboardTypeDefault];
    _priceF = [self tf:[NSString stringWithFormat:@"%.2f", _node.price] kb:UIKeyboardTypeDecimalPad];
    _currencyF = [self tf:_node.currency.length ? _node.currency : @"$" kb:UIKeyboardTypeDefault];
    _cycleF = [self tf:[NSString stringWithFormat:@"%ld", (long)_node.billingCycle] kb:UIKeyboardTypeNumberPad];

    double gb = 1024.0 * 1024.0 * 1024.0;
    _limitGbF = [self tf:[NSString stringWithFormat:@"%.0f", _node.trafficLimit > 0 ? (_node.trafficLimit / gb) : 0.0] kb:UIKeyboardTypeDecimalPad];

    _limitTypeSeg = [[UISegmentedControl alloc] initWithItems:@[@"取大", @"求和", @"取小", @"上行", @"下行"]];
    _limitTypeSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    _limitTypeSeg.tintColor = theme.navTintColor;
    NSString *lt = [_node.trafficLimitType lowercaseString];
    if ([lt isEqualToString:@"sum"]) _limitTypeSeg.selectedSegmentIndex = 1;
    else if ([lt isEqualToString:@"min"]) _limitTypeSeg.selectedSegmentIndex = 2;
    else if ([lt isEqualToString:@"up"]) _limitTypeSeg.selectedSegmentIndex = 3;
    else if ([lt isEqualToString:@"down"]) _limitTypeSeg.selectedSegmentIndex = 4;
    else _limitTypeSeg.selectedSegmentIndex = 0;

    _autoRenewSw = [[UISwitch alloc] initWithFrame:CGRectZero];
    _autoRenewSw.on = _node.autoRenewal;
    _hiddenSw = [[UISwitch alloc] initWithFrame:CGRectZero];
    _hiddenSw.on = _node.hidden;
}

- (UITextField *)tf:(NSString *)text kb:(UIKeyboardType)kb {
    UITextField *tf = [[KMTheme current] themedTextFieldWithPlaceholder:nil
                                                                   text:text
                                                           keyboardType:kb
                                                                 secure:NO
                                                          textAlignment:NSTextAlignmentRight];
    tf.frame = CGRectMake(0, 0, 170, 30);
    tf.font = [KMTheme regularFont:13.5f];
    tf.delegate = self;
    return tf;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)saveNode {
    [self.view endEditing:YES];
    NSArray *ltCodes = @[@"max", @"sum", @"min", @"up", @"down"];
    NSString *lt = ltCodes[(NSUInteger)_limitTypeSeg.selectedSegmentIndex];
    long long limitBytes = (long long)(MAX(0.0, [_limitGbF.text doubleValue]) * 1024.0 * 1024.0 * 1024.0);

    NSMutableDictionary *fields = [@{
        @"name": KMTrim(_nameF.text),
        @"region": KMTrim(_regionF.text),
        @"group": KMTrim(_groupF.text),
        @"tags": KMTrim(_tagsF.text),
        @"weight": @([_weightF.text integerValue]),
        @"public_remark": KMTrim(_pubRemarkF.text),
        @"remark": KMTrim(_remarkF.text),
        @"price": @([_priceF.text doubleValue]),
        @"currency": KMTrim(_currencyF.text).length ? KMTrim(_currencyF.text) : @"$",
        @"billing_cycle": @(MAX(0, [_cycleF.text integerValue])),
        @"traffic_limit": @(limitBytes),
        @"traffic_limit_type": lt,
        @"auto_renewal": @(_autoRenewSw.on),
        @"hidden": @(_hiddenSw.on)
    } mutableCopy];
    fields[@"expired_at"] = [KMFormatters hasExpiryDate:_expiredAt] ? KMFormatRFC3339UTC(_expiredAt) : [NSNull null];

    self.navigationItem.rightBarButtonItem.enabled = NO;
    [[KMClusterStore sharedStore].activeClient adminEditClient:_node.uuid fields:fields completion:^(NSError *error) {
        self.navigationItem.rightBarButtonItem.enabled = YES;
        if (error) {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"保存失败" message:error.localizedDescription delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
            return;
        }
        if (self.onSaved) self.onSaved();
        [[KMClusterStore sharedStore] refreshNodesMetadata];
        [self.navigationController popViewControllerAnimated:YES];
    }];
}

- (void)openInstallScript {
    [[KMClusterStore sharedStore].activeClient adminGetClientToken:_node.uuid completion:^(NSString *token, NSError *error) {
        if (error || token.length == 0) {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"获取 Token 失败" message:error.localizedDescription delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
            return;
        }
        NSString *cmd = [[KMClusterStore sharedStore].activeClient buildAgentInstallCommandForToken:token];
        KMAdminInstallSheetVC *ivc = [[KMAdminInstallSheetVC alloc] initWithNodeName:self.node.name command:cmd];
        [self.navigationController pushViewController:ivc animated:YES];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"基础信息与可见性";
        case 1: return @"费用与到期提醒";
        case 2: return @"月流量配额 (GB, 0=无限)";
        default: return @"高级接入与运维";
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 8;
    if (section == 1) return 5;
    if (section == 2) return 2;
    return 2;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.textLabel.font = [KMTheme boldFont:13.5f];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    if (indexPath.section == 0) {
        NSArray *labels = @[@"名称", @"地区 (如 US / HK)", @"分组", @"标签 (; 分号隔开)", @"排序权重", @"公开备注", @"管理员备注", @"在前端列表中隐藏"];
        cell.textLabel.text = labels[(NSUInteger)indexPath.row];
        NSArray *views = @[_nameF, _regionF, _groupF, _tagsF, _weightF, _pubRemarkF, _remarkF, _hiddenSw];
        cell.accessoryView = views[(NSUInteger)indexPath.row];
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) { cell.textLabel.text = @"周期价格"; cell.accessoryView = _priceF; }
        else if (indexPath.row == 1) { cell.textLabel.text = @"币种 (如 $, CNY)"; cell.accessoryView = _currencyF; }
        else if (indexPath.row == 2) { cell.textLabel.text = @"计费周期 (天)"; cell.accessoryView = _cycleF; }
        else if (indexPath.row == 3) {
            cell.selectionStyle = UITableViewCellSelectionStyleBlue;
            cell.textLabel.text = @"到期日期";
            cell.detailTextLabel.text = [KMFormatters hasExpiryDate:_expiredAt]
                ? KMFormatLocalTime(_expiredAt, @"yyyy-MM-dd")
                : @"未设置";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"自动续费";
            cell.accessoryView = _autoRenewSw;
        }
    } else if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"流量限额 (GB)";
            cell.accessoryView = _limitGbF;
        } else {
            _limitTypeSeg.frame = CGRectMake(12, 7, cell.contentView.bounds.size.width - 24, 30);
            _limitTypeSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [cell.contentView addSubview:_limitTypeSeg];
        }
    } else {
        cell.selectionStyle = UITableViewCellSelectionStyleBlue;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"生成安装脚本与离线二维码";
            cell.textLabel.textColor = theme.greenColor;
        } else {
            cell.textLabel.text = @"流量计费周期配置与校准 (v1.6+)";
            cell.textLabel.textColor = theme.blueColor;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == 3) {
        KMDatePickVC *dp = [[KMDatePickVC alloc] init];
        dp.initialTs = _expiredAt;
        __weak typeof(self) weakSelf = self;
        dp.onPick = ^(NSTimeInterval ts) {
            weakSelf.expiredAt = ts;
            [weakSelf.tableView reloadData];
        };
        [self.navigationController pushViewController:dp animated:YES];
    } else if (indexPath.section == 3 && indexPath.row == 0) {
        [self openInstallScript];
    } else if (indexPath.section == 3 && indexPath.row == 1) {
        KMAdminTrafficCalibrateVC *tvc = [[KMAdminTrafficCalibrateVC alloc] initWithNode:_node];
        [self.navigationController pushViewController:tvc animated:YES];
    }
}

@end

#pragma mark - Admin Nodes List VC

@interface KMAdminNodesViewController () <UIAlertViewDelegate>
@property (nonatomic, strong) NSArray *nodes;
@property (nonatomic, copy) NSString *pendingDeleteUuid;
@end

@implementation KMAdminNodesViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"节点管理";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(addNodeTapped)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(reloadNodes) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    _nodes = [KMClusterStore sharedStore].nodes;
    [self reloadNodes];
}

- (void)reloadNodes {
    [[KMClusterStore sharedStore].activeClient adminListClients:^(NSArray *nodes, NSError *error) {
        [self.refreshControl endRefreshing];
        if (!error && nodes) {
            self.nodes = nodes;
            [self.tableView reloadData];
        }
    }];
}

- (void)addNodeTapped {
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"新增监控节点"
                                                message:@"输入新服务器显示名称"
                                               delegate:self
                                      cancelButtonTitle:@"取消"
                                      otherButtonTitles:@"创建并生成脚本", nil];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = 1001;
    [av textFieldAtIndex:0].placeholder = @"例如 HK-BGP-01";
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag == 1001 && buttonIndex != alertView.cancelButtonIndex) {
        NSString *name = KMTrim([alertView textFieldAtIndex:0].text);
        if (name.length == 0) name = @"New Node";
        [[KMClusterStore sharedStore].activeClient adminAddClientWithName:name completion:^(NSString *uuid, NSString *token, NSError *error) {
            if (error) {
                UIAlertView *e = [[UIAlertView alloc] initWithTitle:@"创建失败" message:error.localizedDescription delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
                [e show];
                return;
            }
            [self reloadNodes];
            [[KMClusterStore sharedStore] refreshNodesMetadata];
            if (token.length > 0) {
                NSString *cmd = [[KMClusterStore sharedStore].activeClient buildAgentInstallCommandForToken:token];
                KMAdminInstallSheetVC *ivc = [[KMAdminInstallSheetVC alloc] initWithNodeName:name command:cmd];
                UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:ivc];
                [self presentViewController:nav animated:YES completion:nil];
            }
        }];
    } else if (alertView.tag == 1002 && buttonIndex != alertView.cancelButtonIndex) {
        NSString *uuid = _pendingDeleteUuid;
        _pendingDeleteUuid = nil;
        if (uuid.length > 0) {
            [[KMClusterStore sharedStore].activeClient adminRemoveClient:uuid completion:^(NSError *error) {
                if (error) {
                    UIAlertView *e = [[UIAlertView alloc] initWithTitle:@"删除失败" message:error.localizedDescription delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
                    [e show];
                } else {
                    [self reloadNodes];
                    [[KMClusterStore sharedStore] refreshNodesMetadata];
                }
            }];
        }
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _nodes.count > 0 ? (NSInteger)_nodes.count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    if (_nodes.count == 0) {
        cell.textLabel.text = @"暂无节点 · 点击右上角 + 添加";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    KMNodeInfo *n = _nodes[(NSUInteger)indexPath.row];
    cell.imageView.image = [KMFlagBadge flagImageForRegion:n.regionCode size:CGSizeMake(22, 15)];
    cell.textLabel.text = [NSString stringWithFormat:@"%@%@", n.name.length ? n.name : n.uuid, n.hidden ? @" [隐藏]" : @""];
    cell.textLabel.font = [KMTheme boldFont:14.0f];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"权重 %ld · %@ · %@",
                                 (long)n.weight,
                                 n.group.length ? n.group : @"未分组",
                                 [KMFormatters formatExpiryLabel:n.expiredAt autoRenewal:n.autoRenewal]];
    cell.detailTextLabel.font = [KMTheme regularFont:11.5f];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (_nodes.count == 0) return;
    KMNodeInfo *n = _nodes[(NSUInteger)indexPath.row];
    KMAdminNodeEditorVC *evc = [[KMAdminNodeEditorVC alloc] initWithNode:n];
    evc.onSaved = ^{ [self reloadNodes]; };
    [self.navigationController pushViewController:evc animated:YES];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return _nodes.count > 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return @"删除";
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete || indexPath.row >= (NSInteger)_nodes.count) return;
    KMNodeInfo *n = _nodes[(NSUInteger)indexPath.row];
    _pendingDeleteUuid = n.uuid;
    UIAlertView *confirm = [[UIAlertView alloc] initWithTitle:@"确认删除节点？"
                                                     message:[NSString stringWithFormat:@"将永久移除「%@」及其历史监控数据。", n.name.length ? n.name : n.uuid]
                                                    delegate:self
                                           cancelButtonTitle:@"取消"
                                           otherButtonTitles:@"确认删除", nil];
    confirm.tag = 1002;
    [confirm show];
}

@end
