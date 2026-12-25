#import "KMSiteEditorViewController.h"
#import "KMClusterStore.h"
#import "KMRpcClient.h"
#import "KMVault.h"
#import "KMCompat.h"
#import "KMTheme.h"
#import "KMChromeViews.h"

typedef NS_ENUM(NSInteger, KMEditorSection) {
    KMEditorSectionEndpoint = 0,
    KMEditorSectionAuth = 1,
    KMEditorSectionTransport = 2,
    KMEditorSectionActions = 3
};

@interface KMSiteEditorViewController () <UITextFieldDelegate>
@property (nonatomic, strong) KMServerProfile *editingProfile;
@property (nonatomic, copy) NSString *urlText;
@property (nonatomic, copy) NSString *nameText;
@property (nonatomic, assign) BOOL allowInsecureTLS;
@property (nonatomic, assign) KMAuthMode authMode;
@property (nonatomic, copy) NSString *usernameText;
@property (nonatomic, copy) NSString *passwordText;
@property (nonatomic, copy) NSString *twoFaText;
@property (nonatomic, copy) NSString *apiKeyText;
@property (nonatomic, assign) KMTransportMode transportMode;

@property (nonatomic, assign) BOOL showTwoFaProminent;
@property (nonatomic, assign) BOOL testing;
@property (nonatomic, assign) BOOL saving;
@property (nonatomic, assign) BOOL probeSuccess;
@property (nonatomic, copy) NSString *statusMessage;

@property (nonatomic, strong) UITextField *urlField;
@property (nonatomic, strong) UITextField *nameField;
@property (nonatomic, strong) UISwitch *tlsSwitch;
@property (nonatomic, strong) UISegmentedControl *authSeg;
@property (nonatomic, strong) UITextField *userField;
@property (nonatomic, strong) UITextField *passField;
@property (nonatomic, strong) UITextField *twoFaField;
@property (nonatomic, strong) UITextField *apiKeyField;
@property (nonatomic, strong) UISegmentedControl *transportSeg;
@end

@implementation KMSiteEditorViewController

- (instancetype)initWithProfile:(KMServerProfile *)profile {
    return [self initWithProfile:profile preferredAuthMode:(profile ? profile.authMode : KMAuthModeGuest)];
}

- (instancetype)initWithProfile:(KMServerProfile *)profile preferredAuthMode:(KMAuthMode)authMode {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (!self) return nil;
    _editingProfile = [profile copy];
    if (profile) {
        _urlText = profile.baseUrl ?: @"";
        _nameText = profile.name ?: @"";
        _allowInsecureTLS = profile.allowInsecureTLS;
        _authMode = (authMode != profile.authMode && authMode != KMAuthModeGuest) ? authMode : profile.authMode;
        _usernameText = profile.username ?: @"";
        _transportMode = profile.transportMode;
        self.title = @"编辑监控站点";
    } else {
        _urlText = @"";
        _nameText = @"";
        _allowInsecureTLS = NO;
        _authMode = authMode;
        _usernameText = @"";
        _transportMode = KMTransportModeAuto;
        self.title = @"新增监控站点";
    }
    _passwordText = @"";
    _twoFaText = @"";
    _apiKeyText = @"";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];

    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithTitle:@"取消"
                                             style:UIBarButtonItemStyleBordered
                                            target:self
                                            action:@selector(cancelTapped)];
    }

    [self buildControls];
    self.tableView.tableFooterView = [self buildFooterActionsView];
}

- (void)buildControls {
    KMTheme *theme = [KMTheme current];

    _urlField = [self makeTextFieldWithPlaceholder:@"https://komari.example.com"
                                              text:_urlText
                                              kb:UIKeyboardTypeURL
                                            secure:NO];
    _nameField = [self makeTextFieldWithPlaceholder:@"留空自动使用站点名称"
                                               text:_nameText
                                               kb:UIKeyboardTypeDefault
                                             secure:NO];
    _tlsSwitch = [[UISwitch alloc] initWithFrame:CGRectZero];
    _tlsSwitch.on = _allowInsecureTLS;
    [_tlsSwitch addTarget:self action:@selector(tlsSwitchChanged:) forControlEvents:UIControlEventValueChanged];

    _authSeg = [[UISegmentedControl alloc] initWithItems:@[@"访客", @"账号密码", @"API Key"]];
    _authSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    _authSeg.tintColor = theme.navTintColor;
    _authSeg.selectedSegmentIndex = (NSInteger)_authMode;
    [_authSeg addTarget:self action:@selector(authModeChanged:) forControlEvents:UIControlEventValueChanged];

    _userField = [self makeTextFieldWithPlaceholder:@"admin"
                                               text:_usernameText
                                               kb:UIKeyboardTypeDefault
                                             secure:NO];
    _passField = [self makeTextFieldWithPlaceholder:(_editingProfile ? @"留空保留当前登录态" : @"登录密码")
                                               text:_passwordText
                                               kb:UIKeyboardTypeDefault
                                             secure:YES];
    _twoFaField = [self makeTextFieldWithPlaceholder:@"若账号已开启 2FA 则输入 6 位数字"
                                                text:_twoFaText
                                                kb:UIKeyboardTypeNumberPad
                                              secure:NO];
    _apiKeyField = [self makeTextFieldWithPlaceholder:(_editingProfile && _editingProfile.authMode == KMAuthModeApiKey) ? @"留空保留已保存 Key" : @"输入 Komari API Token"
                                                 text:_apiKeyText
                                                 kb:UIKeyboardTypeDefault
                                               secure:YES];

    _transportSeg = [[UISegmentedControl alloc] initWithItems:@[@"自动", @"RPC2", @"WebSocket"]];
    _transportSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    _transportSeg.tintColor = theme.navTintColor;
    _transportSeg.selectedSegmentIndex = (NSInteger)_transportMode;
    [_transportSeg addTarget:self action:@selector(transportChanged:) forControlEvents:UIControlEventValueChanged];
}

- (UITextField *)makeTextFieldWithPlaceholder:(NSString *)ph text:(NSString *)text kb:(UIKeyboardType)kb secure:(BOOL)secure {
    KMTheme *theme = [KMTheme current];
    UITextField *tf = [theme themedTextFieldWithPlaceholder:ph
                                                      text:text
                                              keyboardType:kb
                                                    secure:secure
                                             textAlignment:NSTextAlignmentLeft];
    tf.delegate = self;
    [tf addTarget:self action:@selector(textFieldChanged:) forControlEvents:UIControlEventEditingChanged];
    return tf;
}

- (UIView *)buildFooterActionsView {
    CGFloat w = MAX(320.0f, self.tableView.bounds.size.width);
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 128.0f)];
    footer.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    footer.backgroundColor = [UIColor clearColor];

    CGFloat btnW = (w - 30.0f) * 0.5f;
    KMGlossyButton *testBtn = [KMGlossyButton buttonWithTitle:_testing ? @"正在测试..." : @"测试连接"
                                                        style:KMGlossyButtonStyleSilver];
    testBtn.frame = CGRectMake(10.0f, 8.0f, btnW, 42.0f);
    testBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleRightMargin;
    [testBtn addTarget:self action:@selector(testConnectionTapped) forControlEvents:UIControlEventTouchUpInside];
    testBtn.enabled = (!_testing && !_saving);
    [footer addSubview:testBtn];

    NSString *saveTitle = _saving ? @"正在保存..." :
                          (_authMode == KMAuthModePassword && KMTrim(_passField.text).length > 0 ? @"登录并保存" : @"保存并启用");
    KMGlossyButton *saveBtn = [KMGlossyButton buttonWithTitle:saveTitle style:KMGlossyButtonStyleEmerald];
    saveBtn.frame = CGRectMake(20.0f + btnW, 8.0f, btnW, 42.0f);
    saveBtn.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin;
    [saveBtn addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    saveBtn.enabled = (!_testing && !_saving);
    [footer addSubview:saveBtn];

    if (_statusMessage.length > 0) {
        KMTheme *theme = [KMTheme current];
        UILabel *msgLbl = [[UILabel alloc] initWithFrame:CGRectMake(14.0f, 58.0f, w - 28.0f, 60.0f)];
        msgLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        msgLbl.backgroundColor = [UIColor clearColor];
        msgLbl.numberOfLines = 3;
        msgLbl.font = [KMTheme regularFont:12.5f];
        msgLbl.textColor = _probeSuccess ? theme.greenColor : theme.redColor;
        msgLbl.text = _statusMessage;
        [footer addSubview:msgLbl];
    }

    return footer;
}

- (void)refreshFooter {
    self.tableView.tableFooterView = [self buildFooterActionsView];
}

- (void)cancelTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)syncFieldsToState {
    _urlText = _urlField.text ?: @"";
    _nameText = _nameField.text ?: @"";
    _usernameText = _userField.text ?: @"";
    _passwordText = _passField.text ?: @"";
    _twoFaText = _twoFaField.text ?: @"";
    _apiKeyText = _apiKeyField.text ?: @"";
}

- (void)textFieldChanged:(UITextField *)tf {
    [self syncFieldsToState];
    if (tf == _passField) {
        [self refreshFooter];
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [self.view endEditing:YES];
}

- (void)tlsSwitchChanged:(UISwitch *)sender {
    _allowInsecureTLS = sender.on;
}

- (void)authModeChanged:(UISegmentedControl *)sender {
    [self syncFieldsToState];
    _authMode = (KMAuthMode)sender.selectedSegmentIndex;
    _statusMessage = nil;
    [self.tableView reloadData];
    [self refreshFooter];
}

- (void)transportChanged:(UISegmentedControl *)sender {
    _transportMode = (KMTransportMode)sender.selectedSegmentIndex;
}

- (KMServerProfile *)buildDraftProfileWithNormalizedUrl:(NSString *)normalizedUrl {
    KMServerProfile *draft = [_editingProfile copy] ?: [[KMServerProfile alloc] init];
    if (draft.serverId.length == 0) draft.serverId = KMRandomUUID();
    draft.baseUrl = normalizedUrl;
    draft.name = KMTrim(_nameText);
    draft.allowInsecureTLS = _allowInsecureTLS;
    draft.authMode = _authMode;
    draft.username = KMTrim(_usernameText);
    draft.transportMode = _transportMode;
    return draft;
}

- (void)testConnectionTapped {
    [self.view endEditing:YES];
    [self syncFieldsToState];
    NSString *normUrl = KMNormalizeBaseUrl(_urlText);
    if (normUrl.length == 0) {
        _probeSuccess = NO;
        _statusMessage = @"请输入有效的 Komari 服务器地址（例如 https://status.example.com）。";
        [self refreshFooter];
        return;
    }

    _testing = YES;
    _statusMessage = @"正在探测站点接口与身份状态...";
    _probeSuccess = YES;
    [self refreshFooter];

    KMServerProfile *draft = [self buildDraftProfileWithNormalizedUrl:normUrl];
    NSString *ephemeral = (_authMode == KMAuthModeApiKey) ? KMTrim(_apiKeyText) : nil;
    if (_authMode == KMAuthModeApiKey && ephemeral.length == 0 && _editingProfile) {
        ephemeral = [[KMVault sharedVault] readApiKeyForServer:_editingProfile.serverId];
    }
    KMRpcClient *client = [[KMRpcClient alloc] initWithProfile:draft ephemeralSecret:ephemeral];

    void (^runProbe)(void) = ^{
        [client getPublicInfo:^(KMPublicSiteInfo *pub, NSError *pubErr) {
            [client getVersion:^(KMServerVersion *ver, NSError *verErr) {
                [client getMe:^(KMUserMe *me, NSError *meErr) {
                    self.testing = NO;
                    if (!pub && pubErr && !me) {
                        self.probeSuccess = NO;
                        self.statusMessage = [NSString stringWithFormat:@"连接失败：%@", pubErr.localizedDescription ?: @"网络异常"];
                    } else {
                        self.probeSuccess = YES;
                        NSString *siteTitle = pub.sitename.length > 0 ? pub.sitename : [draft hostLabel];
                        NSString *verStr = ver.version.length > 0 ? ver.version : @"未知版本";
                        NSString *role = me.isAdmin ? [NSString stringWithFormat:@"管理员 (%@)", me.username.length ? me.username : @"API Key"] : @"访客只读";
                        NSString *priv = pub.privateSite ? @" · 私有站点" : @"";
                        self.statusMessage = [NSString stringWithFormat:@"连接成功：%@ (v%@)%@ · %@", siteTitle, verStr, priv, role];
                        if (KMTrim(self.nameText).length == 0 && pub.sitename.length > 0) {
                            self.nameText = pub.sitename;
                            self.nameField.text = pub.sitename;
                        }
                    }
                    [self refreshFooter];
                }];
            }];
        }];
    };

    if (_authMode == KMAuthModePassword && KMTrim(_usernameText).length > 0 && _passwordText.length > 0) {
        KMRpcClient *probeLoginClient = [[KMRpcClient alloc] initWithProfile:draft ephemeralSecret:@"__probe__"];
        [probeLoginClient loginWithUsername:KMTrim(_usernameText)
                                   password:_passwordText
                              twoFactorCode:KMTrim(_twoFaText)
                                 completion:^(NSString *sessionToken, NSError *loginErr) {
            if (loginErr) {
                self.testing = NO;
                self.probeSuccess = NO;
                if (KMErrorNeeds2FA(loginErr)) {
                    self.showTwoFaProminent = YES;
                    self.statusMessage = @"该账号已启用两步验证（2FA），请输入 6 位动态验证码后再试。";
                    [self.tableView reloadData];
                } else {
                    self.statusMessage = [NSString stringWithFormat:@"登录验证失败：%@", loginErr.localizedDescription ?: @"请检查账号密码"];
                }
                [self refreshFooter];
                return;
            }
            if (sessionToken.length > 0) {
                // Temporarily use returned session token via vault lookup by constructing a temp client?
                // Actually KMRpcClient falls back to vault for session token, so test probe with ephemeral session isn't needed if Cookie/token isn't saved yet.
                // Let's write temporary only if editing same profile? Better: create draft with ephemeral token!
                KMRpcClient *authed = [[KMRpcClient alloc] initWithProfile:draft ephemeralSecret:sessionToken];
                [authed getPublicInfo:^(KMPublicSiteInfo *pub, NSError *pubErr) {
                    [authed getVersion:^(KMServerVersion *ver, NSError *verErr) {
                        [authed getMe:^(KMUserMe *me, NSError *meErr) {
                            self.testing = NO;
                            self.probeSuccess = YES;
                            NSString *siteTitle = pub.sitename.length > 0 ? pub.sitename : [draft hostLabel];
                            NSString *verStr = ver.version.length > 0 ? ver.version : @"未知";
                            self.statusMessage = [NSString stringWithFormat:@"登录并探测成功：%@ (v%@) · %@", siteTitle, verStr, me.isAdmin ? @"管理员已就绪" : @"已认证"];
                            [self refreshFooter];
                        }];
                    }];
                }];
                return;
            }
            runProbe();
        }];
    } else {
        runProbe();
    }
}

- (void)saveTapped {
    [self.view endEditing:YES];
    [self syncFieldsToState];
    NSString *normUrl = KMNormalizeBaseUrl(_urlText);
    if (normUrl.length == 0) {
        _probeSuccess = NO;
        _statusMessage = @"请输入有效的 Komari 服务器地址。";
        [self refreshFooter];
        return;
    }

    if (_authMode == KMAuthModeApiKey && KMTrim(_apiKeyText).length == 0 && (!_editingProfile || _editingProfile.authMode != KMAuthModeApiKey)) {
        _probeSuccess = NO;
        _statusMessage = @"API Key 模式下请填写 API Token。";
        [self refreshFooter];
        return;
    }

    if (_authMode == KMAuthModePassword && KMTrim(_usernameText).length == 0) {
        _probeSuccess = NO;
        _statusMessage = @"请输入管理员用户名。";
        [self refreshFooter];
        return;
    }

    _saving = YES;
    _statusMessage = nil;
    [self refreshFooter];

    KMServerProfile *draft = [self buildDraftProfileWithNormalizedUrl:normUrl];
    KMClusterStore *store = [KMClusterStore sharedStore];

    void (^commitAndClose)(KMServerProfile *finalProfile, NSString *sessionToken) = ^(KMServerProfile *finalProfile, NSString *sessionToken) {
        KMServerProfile *saved = nil;
        if (self.editingProfile) {
            if (sessionToken.length > 0 && finalProfile.serverId.length > 0) {
                [[KMVault sharedVault] writeSessionToken:sessionToken forServer:finalProfile.serverId];
            }
            BOOL clearSecrets = (self.authMode == KMAuthModeGuest);
            [store updateServer:finalProfile
                      newApiKey:(self.authMode == KMAuthModeApiKey ? KMTrim(self.apiKeyText) : nil)
                   clearSecrets:clearSecrets];
            saved = finalProfile;
            [store selectServer:saved.serverId];
        } else {
            // Preserve finalProfile.serverId and write credentials BEFORE activating & bootstrapping
            saved = [store addServerProfile:finalProfile
                                     apiKey:(self.authMode == KMAuthModeApiKey ? KMTrim(self.apiKeyText) : nil)
                               sessionToken:sessionToken
                                   activate:YES];
        }
        self.saving = NO;
        if (self.onCompleted) self.onCompleted(saved);
        if (self.navigationController.viewControllers.firstObject == self) {
            [self dismissViewControllerAnimated:YES completion:nil];
        } else {
            [self.navigationController popViewControllerAnimated:YES];
        }
    };

    if (_authMode == KMAuthModePassword && _passwordText.length > 0) {
        KMRpcClient *client = [[KMRpcClient alloc] initWithProfile:draft];
        [client loginWithUsername:KMTrim(_usernameText)
                         password:_passwordText
                    twoFactorCode:KMTrim(_twoFaText)
                       completion:^(NSString *sessionToken, NSError *error) {
            if (error) {
                self.saving = NO;
                self.probeSuccess = NO;
                if (KMErrorNeeds2FA(error)) {
                    self.showTwoFaProminent = YES;
                    self.statusMessage = @"需要 2FA 动态验证码才能完成登录，请在上方输入后重按保存。";
                    [self.tableView reloadData];
                } else {
                    self.statusMessage = [NSString stringWithFormat:@"登录失败：%@", error.localizedDescription ?: @"请核对地址或凭据"];
                }
                [self refreshFooter];
                return;
            }
            commitAndClose(draft, sessionToken);
        }];
    } else {
        commitAndClose(draft, nil);
    }
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case KMEditorSectionEndpoint: return @"服务器地址与 TLS 安全";
        case KMEditorSectionAuth: return @"身份认证方式";
        case KMEditorSectionTransport: return @"实时数据通道";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == KMEditorSectionAuth && _authMode == KMAuthModePassword) {
        return @"密码不会以明文保存在本地，仅以系统钥匙串/保护文件存放服务端下发的会话 Token。";
    }
    if (section == KMEditorSectionTransport) {
        return @"“自动”模式下优先建立 RPC2 轮询，同时兼容 WebSocket 实时推送与冷启动快照缓存。";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == KMEditorSectionEndpoint) return 3;
    if (section == KMEditorSectionAuth) {
        if (_authMode == KMAuthModeGuest) return 1;
        if (_authMode == KMAuthModePassword) return 4;
        return 2;
    }
    return 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KMTheme *theme = [KMTheme current];
    if (indexPath.section == KMEditorSectionEndpoint) {
        if (indexPath.row == 0) {
            return [KMTheme formInputCellWithLabel:@"地址" textField:_urlField labelWidth:66.0f theme:theme];
        } else if (indexPath.row == 1) {
            return [KMTheme formInputCellWithLabel:@"别名" textField:_nameField labelWidth:66.0f theme:theme];
        } else {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            [theme styleGroupedCell:cell];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.font = [KMTheme boldFont:14.0f];
            cell.textLabel.text = @"跳过 TLS 证书校验";
            cell.accessoryView = _tlsSwitch;
            return cell;
        }
    } else if (indexPath.section == KMEditorSectionAuth) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            [theme styleGroupedCell:cell];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            _authSeg.frame = CGRectMake(12.0f, 7.0f, cell.contentView.bounds.size.width - 24.0f, 30.0f);
            _authSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [cell.contentView addSubview:_authSeg];
            return cell;
        } else if (_authMode == KMAuthModePassword) {
            if (indexPath.row == 1) {
                return [KMTheme formInputCellWithLabel:@"用户名" textField:_userField labelWidth:66.0f theme:theme];
            } else if (indexPath.row == 2) {
                return [KMTheme formInputCellWithLabel:@"密码" textField:_passField labelWidth:66.0f theme:theme];
            } else {
                UITableViewCell *cell = [KMTheme formInputCellWithLabel:@"2FA 码" textField:_twoFaField labelWidth:66.0f theme:theme];
                if (_showTwoFaProminent && cell.contentView.subviews.count > 0 && [cell.contentView.subviews[0] isKindOfClass:[UILabel class]]) {
                    ((UILabel *)cell.contentView.subviews[0]).textColor = theme.amberColor;
                }
                return cell;
            }
        } else {
            return [KMTheme formInputCellWithLabel:@"API Key" textField:_apiKeyField labelWidth:66.0f theme:theme];
        }
    } else {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        [theme styleGroupedCell:cell];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        _transportSeg.frame = CGRectMake(12.0f, 7.0f, cell.contentView.bounds.size.width - 24.0f, 30.0f);
        _transportSeg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [cell.contentView addSubview:_transportSeg];
        return cell;
    }
}

@end
