#import "KMClusterStore.h"
#import "KMCompat.h"
#import "KMFormatters.h"
#import "KMVault.h"
#import "KMSnapshotCache.h"
#import "KMTlsTransport.h"
#import <UIKit/UIKit.h>
#include <math.h>

NSString *const KMClusterStateDidChangeNotification = @"KMClusterStateDidChangeNotification";
NSString *const KMSettingsDidChangeNotification = @"KMSettingsDidChangeNotification";
NSString *const KMServersDidChangeNotification = @"KMServersDidChangeNotification";

static NSString *const kKMSettingsPrefsKey = @"komari_app_settings_v1";
static NSString *const kKMServersPrefsKey = @"komari_servers_v1";
static NSString *const kKMActiveServerPrefsKey = @"komari_active_server_v1";

@interface KMClusterStore () {
    KMAppSettings *_settings;
    NSMutableArray *_servers;
    NSString *_activeServerId;

    KMRealtimeStream *_stream;
    NSInteger _generation;
    NSTimeInterval _lastCacheSave;
    NSTimeInterval _lastTodayFetch;
    NSMutableDictionary *_lastAlertTimeByKey;
    NSMutableDictionary *_lastOnlineByUuid;
}
@property (nonatomic, strong) KMPublicSiteInfo *publicInfo;
@property (nonatomic, strong) KMUserMe *me;
@property (nonatomic, strong) KMServerVersion *serverVersion;
@property (nonatomic, strong) NSArray *nodes;
@property (nonatomic, strong) NSDictionary *statuses;
@property (nonatomic, strong) NSDictionary *todayTraffic;
@property (nonatomic, strong) NSMutableArray *netUpHistoryMut;
@property (nonatomic, strong) NSMutableArray *netDownHistoryMut;
@property (nonatomic, assign) KMActiveTransport transport;
@property (nonatomic, assign) BOOL isInitialLoading;
@property (nonatomic, assign) BOOL isFromCache;
@property (nonatomic, assign) BOOL needsAuth;
@property (nonatomic, copy) NSString *errorMessage;
@property (nonatomic, assign) NSTimeInterval lastUpdatedAt;
@end

@implementation KMClusterStore

+ (instancetype)sharedStore {
    static KMClusterStore *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[KMClusterStore alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lastAlertTimeByKey = [NSMutableDictionary dictionary];
        _lastOnlineByUuid = [NSMutableDictionary dictionary];
        _netUpHistoryMut = [NSMutableArray array];
        _netDownHistoryMut = [NSMutableArray array];
        [self loadSettings];
        [self loadServers];
        [self resetTelemetryState];
        if (self.activeServer) {
            [self loadInstantSnapshotForServer:self.activeServer];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self refreshAll:YES];
            });
        }
        [self applyIdleTimerPreference];
    }
    return self;
}

#pragma mark - Settings & Servers Persistence

- (void)loadSettings {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *raw = [ud stringForKey:kKMSettingsPrefsKey];
    NSDictionary *dict = raw.length > 0 ? KMSafeDict(KMDecodeJSONString(raw)) : nil;
    _settings = dict ? [KMAppSettings fromJSON:dict] : [[KMAppSettings alloc] init];
}

- (void)applyIdleTimerPreference {
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication sharedApplication].idleTimerDisabled = self->_settings.dockAlwaysOn;
    });
}

- (KMAppSettings *)settings {
    return _settings;
}

- (void)updateSettings:(void (^)(KMAppSettings *))transform {
    KMAppSettings *next = [_settings copy];
    if (transform) transform(next);
    BOOL intervalChanged = next.refreshSeconds != _settings.refreshSeconds;
    _settings = next;
    NSData *bytes = KMEncodeJSONObject([next toJSON]);
    if (bytes) {
        NSString *str = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
        [[NSUserDefaults standardUserDefaults] setObject:str forKey:kKMSettingsPrefsKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
    [self applyIdleTimerPreference];
    if (intervalChanged && _stream) {
        [_stream updateInterval:(NSTimeInterval)next.refreshSeconds];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:KMSettingsDidChangeNotification object:self];
}

- (void)loadServers {
    _servers = [NSMutableArray array];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *raw = [ud stringForKey:kKMServersPrefsKey];
    NSArray *arr = raw.length > 0 ? KMSafeArray(KMDecodeJSONString(raw)) : nil;
    for (id item in arr ?: @[]) {
        NSDictionary *d = KMSafeDict(item);
        if (d) [_servers addObject:[KMServerProfile fromJSON:d]];
    }
    NSString *active = [ud stringForKey:kKMActiveServerPrefsKey];
    _activeServerId = active.length > 0 ? active : (_servers.count > 0 ? ((KMServerProfile *)_servers[0]).serverId : nil);
}

- (void)persistServers {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:_servers.count];
    for (KMServerProfile *p in _servers) [arr addObject:[p toJSON]];
    NSData *bytes = KMEncodeJSONObject(arr);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (bytes) {
        [ud setObject:[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] forKey:kKMServersPrefsKey];
    }
    if (_activeServerId.length > 0) [ud setObject:_activeServerId forKey:kKMActiveServerPrefsKey];
    else [ud removeObjectForKey:kKMActiveServerPrefsKey];
    [ud synchronize];
}

- (NSArray *)servers {
    return [_servers copy];
}

- (NSString *)activeServerId {
    return _activeServerId;
}

- (KMServerProfile *)activeServer {
    if (_servers.count == 0) return nil;
    if (_activeServerId.length > 0) {
        for (KMServerProfile *p in _servers) {
            if ([p.serverId isEqualToString:_activeServerId]) return p;
        }
    }
    return _servers[0];
}

- (KMRpcClient *)activeClient {
    KMServerProfile *p = [self activeServer];
    return p ? [[KMRpcClient alloc] initWithProfile:p] : nil;
}

- (KMServerProfile *)addServerWithName:(NSString *)name
                               baseUrl:(NSString *)baseUrl
                              authMode:(KMAuthMode)authMode
                              username:(NSString *)username
                         transportMode:(KMTransportMode)transportMode
                      allowInsecureTLS:(BOOL)allowInsecureTLS
                                apiKey:(NSString *)apiKey
                              activate:(BOOL)activate {
    NSString *norm = KMNormalizeBaseUrl(baseUrl);
    KMServerProfile *p = [[KMServerProfile alloc] init];
    p.serverId = KMRandomUUID();
    NSString *trimmedName = KMTrim(name);
    p.name = trimmedName.length > 0 ? trimmedName : KMHostLabelFromUrl(norm);
    p.baseUrl = norm;
    p.authMode = authMode;
    p.username = KMTrim(username).length > 0 ? KMTrim(username) : nil;
    p.transportMode = transportMode;
    p.allowInsecureTLS = allowInsecureTLS;
    p.createdAt = [[NSDate date] timeIntervalSince1970];

    if (KMTrim(apiKey).length > 0) {
        [[KMVault sharedVault] writeApiKey:apiKey forServer:p.serverId];
    }
    [_servers addObject:p];
    if (activate || _activeServerId.length == 0) {
        _activeServerId = p.serverId;
    }
    [self persistServers];
    [[NSNotificationCenter defaultCenter] postNotificationName:KMServersDidChangeNotification object:self];
    if ([_activeServerId isEqualToString:p.serverId]) {
        [self switchActiveServerResetAndBootstrap];
    }
    return p;
}

- (KMServerProfile *)addServerProfile:(KMServerProfile *)profile
                               apiKey:(NSString *)apiKey
                         sessionToken:(NSString *)sessionToken
                             activate:(BOOL)activate {
    KMServerProfile *p = [profile copy] ?: [[KMServerProfile alloc] init];
    if (p.serverId.length == 0) p.serverId = KMRandomUUID();
    p.baseUrl = KMNormalizeBaseUrl(p.baseUrl);
    NSString *trimmedName = KMTrim(p.name);
    p.name = trimmedName.length > 0 ? trimmedName : KMHostLabelFromUrl(p.baseUrl);
    if (p.createdAt <= 0) p.createdAt = [[NSDate date] timeIntervalSince1970];

    if (KMTrim(apiKey).length > 0) {
        [[KMVault sharedVault] writeApiKey:apiKey forServer:p.serverId];
    }
    if (KMTrim(sessionToken).length > 0) {
        [[KMVault sharedVault] writeSessionToken:sessionToken forServer:p.serverId];
    }
    [_servers addObject:p];
    if (activate || _activeServerId.length == 0) {
        _activeServerId = p.serverId;
    }
    [self persistServers];
    [[NSNotificationCenter defaultCenter] postNotificationName:KMServersDidChangeNotification object:self];
    if ([_activeServerId isEqualToString:p.serverId]) {
        [self switchActiveServerResetAndBootstrap];
    }
    return p;
}

- (void)updateServer:(KMServerProfile *)updated newApiKey:(NSString *)newApiKey clearSecrets:(BOOL)clearSecrets {
    if (clearSecrets) {
        [[KMVault sharedVault] deleteAllForServer:updated.serverId];
    } else if (newApiKey.length > 0) {
        [[KMVault sharedVault] writeApiKey:newApiKey forServer:updated.serverId];
    }
    for (NSUInteger i = 0; i < _servers.count; i++) {
        KMServerProfile *cur = _servers[i];
        if ([cur.serverId isEqualToString:updated.serverId]) {
            _servers[i] = [updated copy];
            break;
        }
    }
    [self persistServers];
    [KMTlsHTTPClient invalidatePooledConnections];
    [[NSNotificationCenter defaultCenter] postNotificationName:KMServersDidChangeNotification object:self];
    if ([_activeServerId isEqualToString:updated.serverId]) {
        [self refreshAll:YES];
    }
}

- (void)selectServer:(NSString *)serverId {
    if ([_activeServerId isEqualToString:serverId]) return;
    _activeServerId = [serverId copy];
    [self persistServers];
    [[NSNotificationCenter defaultCenter] postNotificationName:KMServersDidChangeNotification object:self];
    [self switchActiveServerResetAndBootstrap];
}

- (void)deleteServer:(NSString *)serverId {
    [[KMVault sharedVault] deleteAllForServer:serverId];
    [[KMSnapshotCache sharedCache] clearSnapshotForServer:serverId];
    NSUInteger idx = NSNotFound;
    for (NSUInteger i = 0; i < _servers.count; i++) {
        if ([((KMServerProfile *)_servers[i]).serverId isEqualToString:serverId]) {
            idx = i;
            break;
        }
    }
    if (idx != NSNotFound) [_servers removeObjectAtIndex:idx];
    BOOL changedActive = [_activeServerId isEqualToString:serverId];
    if (changedActive) {
        _activeServerId = _servers.count > 0 ? ((KMServerProfile *)_servers[0]).serverId : nil;
    }
    [self persistServers];
    [[NSNotificationCenter defaultCenter] postNotificationName:KMServersDidChangeNotification object:self];
    if (changedActive) {
        [self switchActiveServerResetAndBootstrap];
    }
}

#pragma mark - Telemetry Bootstrap & Real-time Loop

- (void)resetTelemetryState {
    _publicInfo = nil;
    _me = [KMUserMe guestUser];
    _serverVersion = nil;
    _nodes = @[];
    _statuses = @{};
    _todayTraffic = @{};
    [_netUpHistoryMut removeAllObjects];
    [_netDownHistoryMut removeAllObjects];
    _transport = KMActiveTransportIdle;
    _isInitialLoading = NO;
    _isFromCache = NO;
    _needsAuth = NO;
    _errorMessage = nil;
    _lastUpdatedAt = 0;
    [_lastOnlineByUuid removeAllObjects];
}

- (void)loadInstantSnapshotForServer:(KMServerProfile *)server {
    KMCachedSnapshot *snap = [[KMSnapshotCache sharedCache] loadSnapshotForServer:server.serverId];
    if (snap) {
        _publicInfo = snap.publicInfo;
        if (snap.serverVersion.length > 0) {
            KMServerVersion *v = [[KMServerVersion alloc] init];
            v.version = snap.serverVersion;
            _serverVersion = v;
        }
        _nodes = snap.nodes ?: @[];
        _statuses = snap.statuses ?: @{};
        _isFromCache = YES;
        _isInitialLoading = NO;
        _lastUpdatedAt = snap.savedAt;
    } else {
        _isInitialLoading = YES;
        _isFromCache = NO;
    }
}

- (void)switchActiveServerResetAndBootstrap {
    [_stream stop];
    _stream = nil;
    _generation++;
    [KMTlsHTTPClient invalidatePooledConnections];
    [self resetTelemetryState];
    KMServerProfile *server = [self activeServer];
    if (server) {
        [self loadInstantSnapshotForServer:server];
        [self notifyStateChanged];
        [self refreshAll:YES];
    } else {
        [self notifyStateChanged];
    }
}

- (void)notifyStateChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:KMClusterStateDidChangeNotification object:self];
}

- (void)setAppForeground:(BOOL)foreground {
    if (foreground) {
        [_stream resume];
    } else {
        [_stream pause];
    }
}

- (void)refreshNodesMetadata {
    KMRpcClient *client = [self activeClient];
    if (!client) return;
    NSInteger gen = _generation;
    [client getNodes:^(NSArray *nodes, NSError *error) {
        if (gen != self->_generation || error || !nodes) return;
        self.nodes = nodes;
        self.errorMessage = nil;
        [self notifyStateChanged];
    }];
}

- (void)refreshAll:(BOOL)includeTodayTraffic {
    KMServerProfile *server = [self activeServer];
    if (!server) {
        [_stream stop];
        _stream = nil;
        [self resetTelemetryState];
        [self notifyStateChanged];
        return;
    }

    [_stream stop];
    _stream = nil;
    NSInteger gen = ++_generation;
    NSTimeInterval interval = (NSTimeInterval)MAX(1, MIN(60, _settings.refreshSeconds));
    KMRpcClient *client = [[KMRpcClient alloc] initWithProfile:server];

    if (_nodes.count == 0) {
        _isInitialLoading = YES;
        [self notifyStateChanged];
    }

    [client getPublicInfo:^(KMPublicSiteInfo *pub, NSError *pubErr) {
        if (gen != self->_generation) return;
        if (!pub && pubErr) {
            self.isInitialLoading = NO;
            self.needsAuth = KMErrorIsAuthFailure(pubErr);
            self.errorMessage = pubErr.localizedDescription;
            [self notifyStateChanged];
            return;
        }
        KMPublicSiteInfo *publicInfo = pub ?: [[KMPublicSiteInfo alloc] init];
        [client getMe:^(KMUserMe *me, NSError *meErr) {
            (void)meErr;
            if (gen != self->_generation) return;
            KMUserMe *resolvedMe = me ?: [KMUserMe guestUser];
            [client getVersion:^(KMServerVersion *version, NSError *verErr) {
                (void)verErr;
                if (gen != self->_generation) return;

                // Persist discovered site title/version onto server profile silently
                if (publicInfo.sitename.length > 0 &&
                    (![publicInfo.sitename isEqualToString:server.siteTitle] ||
                     (version.version.length > 0 && ![version.version isEqualToString:server.lastServerVersion]) ||
                     publicInfo.privateSite != server.isPrivateSite)) {
                    for (KMServerProfile *sp in self->_servers) {
                        if ([sp.serverId isEqualToString:server.serverId]) {
                            sp.siteTitle = publicInfo.sitename;
                            if (version.version.length > 0) sp.lastServerVersion = version.version;
                            sp.isPrivateSite = publicInfo.privateSite;
                            break;
                        }
                    }
                    [self persistServers];
                }

                self.publicInfo = publicInfo;
                self.me = resolvedMe;
                self.serverVersion = version;

                if (publicInfo.privateSite && !resolvedMe.loggedIn) {
                    self.isInitialLoading = NO;
                    self.needsAuth = YES;
                    self.errorMessage = @"该站点已开启私有模式，请登录后查看监控数据";
                    [self notifyStateChanged];
                    return;
                }

                [client getNodes:^(NSArray *nodes, NSError *nodesErr) {
                    if (gen != self->_generation) return;
                    if (nodesErr) {
                        self.isInitialLoading = NO;
                        self.needsAuth = KMErrorIsAuthFailure(nodesErr);
                        self.errorMessage = nodesErr.localizedDescription;
                        [self notifyStateChanged];
                        return;
                    }
                    [client getNodesLatestStatus:nil completion:^(NSDictionary *statuses, NSError *stErr) {
                        if (gen != self->_generation) return;
                        if (stErr && KMErrorIsAuthFailure(stErr)) {
                            self.isInitialLoading = NO;
                            self.needsAuth = YES;
                            self.errorMessage = stErr.localizedDescription;
                            [self notifyStateChanged];
                            return;
                        }
                        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
                        self.nodes = nodes ?: @[];
                        if (statuses) self.statuses = statuses;
                        self.isInitialLoading = NO;
                        self.isFromCache = NO;
                        self.needsAuth = NO;
                        self.errorMessage = nil;
                        self.lastUpdatedAt = now;

                        [self saveSnapshotNowForServer:server.serverId];
                        [self scheduleExpiryLocalNotifications];
                        [self notifyStateChanged];

                        if (includeTodayTraffic || (now - self->_lastTodayFetch) > 180.0) {
                            self->_lastTodayFetch = now;
                            [client getTodayTrafficSummaryForUuid:nil completion:^(NSDictionary *summaryMap, NSError *tErr) {
                                (void)tErr;
                                if (gen != self->_generation || summaryMap.count == 0) return;
                                self.todayTraffic = summaryMap;
                                [self notifyStateChanged];
                            }];
                        }

                        [self startRealtimeStreamWithClient:client serverId:server.serverId interval:interval gen:gen];
                    }];
                }];
            }];
        }];
    }];
}

- (void)startRealtimeStreamWithClient:(KMRpcClient *)client serverId:(NSString *)serverId interval:(NSTimeInterval)interval gen:(NSInteger)gen {
    KMRealtimeStream *stream = [[KMRealtimeStream alloc] initWithClient:client interval:interval];
    __weak typeof(self) weakSelf = self;

    stream.onTransportChanged = ^(KMActiveTransport t) {
        __strong typeof(self) s = weakSelf;
        if (!s || gen != s->_generation) return;
        if (s.transport != t) {
            s.transport = t;
            [s notifyStateChanged];
        }
    };

    stream.onData = ^(NSDictionary *nextStatuses) {
        __strong typeof(self) s = weakSelf;
        if (!s || gen != s->_generation) return;
        NSMutableDictionary *merged = [s.statuses mutableCopy] ?: [NSMutableDictionary dictionary];
        [merged addEntriesFromDictionary:nextStatuses];
        s.statuses = merged;

        double upSum = 0, downSum = 0;
        for (KMNodeStatus *st in merged.allValues) {
            if (st.online) {
                upSum += (double)st.netOut;
                downSum += (double)st.netIn;
            }
        }
        [s.netUpHistoryMut addObject:@(upSum)];
        [s.netDownHistoryMut addObject:@(downSum)];
        if (s.netUpHistoryMut.count > 16) [s.netUpHistoryMut removeObjectAtIndex:0];
        if (s.netDownHistoryMut.count > 16) [s.netDownHistoryMut removeObjectAtIndex:0];

        s.isFromCache = NO;
        s.errorMessage = nil;
        s.lastUpdatedAt = [[NSDate date] timeIntervalSince1970];

        [s evaluateForegroundAlerts];
        if ((s.lastUpdatedAt - s->_lastCacheSave) > 20.0) {
            s->_lastCacheSave = s.lastUpdatedAt;
            [s saveSnapshotNowForServer:serverId];
        }
        [s notifyStateChanged];
    };

    stream.onError = ^(NSError *err) {
        __strong typeof(self) s = weakSelf;
        if (!s || gen != s->_generation) return;
        if (KMErrorIsAuthFailure(err)) {
            s.needsAuth = YES;
            s.errorMessage = err.localizedDescription;
        } else {
            s.errorMessage = err.localizedDescription ?: @"实时刷新失败，正在重试…";
        }
        [s notifyStateChanged];
    };

    _stream = stream;
    [stream start];
}

- (void)saveSnapshotNowForServer:(NSString *)serverId {
    [[KMSnapshotCache sharedCache] saveSnapshotForServer:serverId
                                                   nodes:self.nodes
                                                statuses:self.statuses
                                              publicInfo:self.publicInfo
                                           serverVersion:self.serverVersion.version];
}

#pragma mark - Local Alerts & Expiry UILocalNotifications

- (void)fireLocalAlertWithKey:(NSString *)key title:(NSString *)title cooldown:(NSTimeInterval)cooldown {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSNumber *last = _lastAlertTimeByKey[key];
    if (last && (now - [last doubleValue]) < cooldown) return;
    _lastAlertTimeByKey[key] = @(now);

    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) {
        UILocalNotification *notif = [[UILocalNotification alloc] init];
        notif.alertBody = title;
        notif.soundName = UILocalNotificationDefaultSoundName;
        [[UIApplication sharedApplication] presentLocalNotificationNow:notif];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:@"KMForegroundAlertNotification"
                                                              object:nil
                                                            userInfo:@{@"title": title ?: @""}];
        });
    }
}

- (void)evaluateForegroundAlerts {
    if (!_settings.alertsEnabled) return;
    for (KMNodeBundle *b in [self bundles]) {
        NSString *uuid = b.info.uuid;
        NSNumber *prev = _lastOnlineByUuid[uuid];
        BOOL curOnline = b.isOnline;
        if (_settings.alertOnOffline && prev != nil && [prev boolValue] != curOnline) {
            NSString *msg = curOnline
                ? [NSString stringWithFormat:@"节点恢复上线：%@", b.info.name]
                : [NSString stringWithFormat:@"节点离线告警：%@", b.info.name];
            [self fireLocalAlertWithKey:[@"online_" stringByAppendingString:uuid] title:msg cooldown:120.0];
        }
        _lastOnlineByUuid[uuid] = @(curOnline);

        if (curOnline) {
            if (b.cpu >= (double)_settings.alertCpuThreshold) {
                [self fireLocalAlertWithKey:[@"cpu_" stringByAppendingString:uuid]
                                      title:[NSString stringWithFormat:@"%@ CPU 占用过高 (%.1f%%)", b.info.name, b.cpu]
                                   cooldown:600.0];
            }
            if (b.ramPct >= (double)_settings.alertRamThreshold) {
                [self fireLocalAlertWithKey:[@"ram_" stringByAppendingString:uuid]
                                      title:[NSString stringWithFormat:@"%@ 内存占用过高 (%.1f%%)", b.info.name, b.ramPct]
                                   cooldown:600.0];
            }
            if (b.info.trafficLimit > 0 && b.trafficPct >= (double)_settings.alertTrafficThreshold) {
                [self fireLocalAlertWithKey:[@"trf_" stringByAppendingString:uuid]
                                      title:[NSString stringWithFormat:@"%@ 流量已用 %.1f%%", b.info.name, b.trafficPct]
                                   cooldown:3600.0];
            }
        }
    }
}

- (void)scheduleExpiryLocalNotifications {
    [[UIApplication sharedApplication] cancelAllLocalNotifications];
    if (!_settings.alertsEnabled || !_settings.alertOnExpiry) return;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval warnSec = (NSTimeInterval)_settings.expiryWarningDays * 86400.0;
    NSInteger scheduled = 0;
    for (KMNodeInfo *n in _nodes) {
        if (![KMFormatters hasExpiryDate:n.expiredAt]) continue;
        NSTimeInterval fireAt = n.expiredAt - warnSec;
        if (fireAt <= now) {
            if (n.expiredAt > now) fireAt = now + 10.0;
            else continue;
        }
        if (fireAt - now > 90.0 * 86400.0) continue;
        UILocalNotification *notif = [[UILocalNotification alloc] init];
        notif.fireDate = [NSDate dateWithTimeIntervalSince1970:fireAt];
        notif.timeZone = [NSTimeZone defaultTimeZone];
        notif.alertBody = [NSString stringWithFormat:@"服务器「%@」即将到期（%@），请及时处理",
                           n.name, [KMFormatters formatExpiryLabel:n.expiredAt autoRenewal:n.autoRenewal]];
        notif.soundName = UILocalNotificationDefaultSoundName;
        [[UIApplication sharedApplication] scheduleLocalNotification:notif];
        if (++scheduled >= 24) break;
    }
}

#pragma mark - Computed Aggregates

- (NSArray *)netUpHistory {
    return [_netUpHistoryMut copy];
}

- (NSArray *)netDownHistory {
    return [_netDownHistoryMut copy];
}

- (NSArray *)bundles {
    NSMutableArray *list = [NSMutableArray arrayWithCapacity:_nodes.count];
    for (KMNodeInfo *n in _nodes) {
        [list addObject:[KMNodeBundle bundleWithInfo:n status:_statuses[n.uuid]]];
    }
    return list;
}

- (NSInteger)totalCount { return (NSInteger)_nodes.count; }

- (NSInteger)onlineCount {
    NSInteger c = 0;
    for (KMNodeBundle *b in [self bundles]) if (b.isOnline) c++;
    return c;
}

- (NSInteger)offlineCount {
    return MAX(0, self.totalCount - self.onlineCount);
}

- (double)onlineRatio {
    return self.totalCount == 0 ? 1.0 : ((double)self.onlineCount / (double)self.totalCount);
}

- (double)avgCpu {
    double sum = 0; NSInteger cnt = 0;
    for (KMNodeBundle *b in [self bundles]) {
        if (b.isOnline) { sum += b.cpu; cnt++; }
    }
    return cnt > 0 ? (sum / (double)cnt) : 0.0;
}

- (int64_t)totalNetIn {
    int64_t sum = 0;
    for (KMNodeBundle *b in [self bundles]) if (b.isOnline && b.status) sum += b.status.netIn;
    return sum;
}

- (int64_t)totalNetOut {
    int64_t sum = 0;
    for (KMNodeBundle *b in [self bundles]) if (b.isOnline && b.status) sum += b.status.netOut;
    return sum;
}

- (int64_t)totalTodayUp {
    int64_t sum = 0;
    for (KMNodeDailyTraffic *t in _todayTraffic.allValues) sum += t.upBytes;
    return sum;
}

- (int64_t)totalTodayDown {
    int64_t sum = 0;
    for (KMNodeDailyTraffic *t in _todayTraffic.allValues) sum += t.downBytes;
    return sum;
}

- (double)avgPingLoss {
    double sum = 0; NSInteger cnt = 0;
    for (KMNodeBundle *b in [self bundles]) {
        if (!b.isOnline || !b.status) continue;
        for (KMPingStat *p in b.status.ping.allValues) { sum += p.loss; cnt++; }
    }
    return cnt > 0 ? (sum / (double)cnt) : 0.0;
}

- (void)computeCarriersCt:(double *)outCt cu:(double *)outCu cm:(double *)outCm {
    double ctS = 0, cuS = 0, cmS = 0, allS = 0;
    NSInteger ctN = 0, cuN = 0, cmN = 0, allN = 0;
    for (KMNodeBundle *b in [self bundles]) {
        if (!b.isOnline || !b.status) continue;
        for (KMPingStat *p in b.status.ping.allValues) {
            allS += p.loss; allN++;
            NSString *low = [p.name lowercaseString];
            if (KMStringContains(low, @"电信") || KMStringContains(low, @"ct") || KMStringContains(low, @"telecom")) { ctS += p.loss; ctN++; }
            else if (KMStringContains(low, @"联通") || KMStringContains(low, @"cu") || KMStringContains(low, @"unicom")) { cuS += p.loss; cuN++; }
            else if (KMStringContains(low, @"移动") || KMStringContains(low, @"cm") || KMStringContains(low, @"mobile")) { cmS += p.loss; cmN++; }
        }
    }
    double overall = allN > 0 ? (allS / allN) : 0.0;
    if (outCt) *outCt = ctN > 0 ? (ctS / ctN) : overall;
    if (outCu) *outCu = cuN > 0 ? (cuS / cuN) : overall;
    if (outCm) *outCm = cmN > 0 ? (cmS / cmN) : overall;
}

- (double)ctLoss { double v = 0; [self computeCarriersCt:&v cu:NULL cm:NULL]; return v; }
- (double)cuLoss { double v = 0; [self computeCarriersCt:NULL cu:&v cm:NULL]; return v; }
- (double)cmLoss { double v = 0; [self computeCarriersCt:NULL cu:NULL cm:&v]; return v; }

- (NSArray *)cpuEqualizerBars {
    NSMutableArray *vals = [NSMutableArray array];
    for (KMNodeBundle *b in [self bundles]) {
        if (b.isOnline) [vals addObject:@(b.cpu)];
    }
    if (vals.count == 0) return @[@8, @8, @8, @8, @8, @8];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:6];
    if (vals.count <= 6) {
        for (NSUInteger i = 0; i < 6; i++) [out addObject:vals[i % vals.count]];
        return out;
    }
    for (NSUInteger i = 0; i < 6; i++) {
        NSUInteger start = (i * vals.count) / 6;
        NSUInteger end = MAX(start + 1, MIN(vals.count, ((i + 1) * vals.count) / 6));
        double sum = 0;
        for (NSUInteger j = start; j < end; j++) sum += [vals[j] doubleValue];
        [out addObject:@(sum / (double)(end - start))];
    }
    return out;
}

- (double)stabilityScore {
    double tailS = 0; NSInteger tailN = 0;
    for (KMNodeBundle *b in [self bundles]) {
        if (!b.isOnline || !b.status) continue;
        for (KMPingStat *p in b.status.ping.allValues) {
            if (p.tail > 0) { tailS += p.tail; tailN++; }
        }
    }
    double avgTail = tailN > 0 ? (tailS / tailN) : 0.0;
    return [KMFormatters computeStabilityScoreWithOnlineRatio:self.onlineRatio
                                                   avgLossPct:self.avgPingLoss
                                                    avgCpuPct:self.avgCpu
                                                      avgTail:avgTail];
}

- (NSArray *)sortedRegions {
    NSMutableDictionary *counts = [NSMutableDictionary dictionary];
    for (KMNodeInfo *n in _nodes) {
        NSString *r = n.regionCode;
        counts[r] = @([counts[r] integerValue] + 1);
    }
    NSArray *keys = [counts keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        return [b compare:a];
    }];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:keys.count];
    for (NSString *k in keys) {
        [out addObject:@{@"code": k, @"count": counts[k]}];
    }
    return out;
}

- (NSArray *)expiringNodes {
    NSInteger warn = _settings.expiryWarningDays;
    NSMutableArray *list = [NSMutableArray array];
    for (KMNodeBundle *b in [self bundles]) {
        if (b.hasExpiryDate && b.expiryDays <= warn && b.expiryDays >= -30) {
            [list addObject:b];
        }
    }
    [list sortUsingComparator:^NSComparisonResult(KMNodeBundle *a, KMNodeBundle *b) {
        if (a.expiryDays < b.expiryDays) return NSOrderedAscending;
        if (a.expiryDays > b.expiryDays) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    return list;
}

- (NSArray *)bundlesFilteredByRegion:(NSString *)region
                        onlineFilter:(KMOnlineFilter)onlineFilter
                              search:(NSString *)search
                           sortField:(KMNodeSortField)sortField
                           ascending:(BOOL)ascending {
    NSString *q = [KMTrim(search) lowercaseString];
    NSMutableArray *filtered = [NSMutableArray array];
    for (KMNodeBundle *b in [self bundles]) {
        if (region.length > 0 && ![region isEqualToString:@"ALL"] && ![b.info.regionCode isEqualToString:region]) {
            continue;
        }
        if (onlineFilter == KMOnlineFilterOnline && !b.isOnline) continue;
        if (onlineFilter == KMOnlineFilterOffline && b.isOnline) continue;
        if (q.length > 0) {
            NSString *hay = [[NSString stringWithFormat:@"%@ %@ %@ %@ %@ %@ %@",
                              b.info.name, b.info.regionCode, b.info.os, b.info.tags, b.info.group, b.info.cpuName, b.info.ipv4] lowercaseString];
            if (!KMStringContains(hay, q)) continue;
        }
        [filtered addObject:b];
    }

    [filtered sortUsingComparator:^NSComparisonResult(KMNodeBundle *a, KMNodeBundle *b) {
        NSComparisonResult r = NSOrderedSame;
        switch (sortField) {
            case KMNodeSortName:
                r = [[a.info.name lowercaseString] compare:[b.info.name lowercaseString]];
                break;
            case KMNodeSortCpu:
                r = a.cpu < b.cpu ? NSOrderedAscending : (a.cpu > b.cpu ? NSOrderedDescending : NSOrderedSame);
                break;
            case KMNodeSortRam:
                r = a.ramPct < b.ramPct ? NSOrderedAscending : (a.ramPct > b.ramPct ? NSOrderedDescending : NSOrderedSame);
                break;
            case KMNodeSortSpeed: {
                int64_t sa = (a.status ? a.status.netIn + a.status.netOut : 0);
                int64_t sb = (b.status ? b.status.netIn + b.status.netOut : 0);
                r = sa < sb ? NSOrderedAscending : (sa > sb ? NSOrderedDescending : NSOrderedSame);
                break;
            }
            case KMNodeSortTraffic:
                r = a.trafficPct < b.trafficPct ? NSOrderedAscending : (a.trafficPct > b.trafficPct ? NSOrderedDescending : NSOrderedSame);
                break;
            case KMNodeSortLatency: {
                double la = a.status ? [a.status avgPingLatency] : 99999.0;
                double lb = b.status ? [b.status avgPingLatency] : 99999.0;
                if (la < 0) la = 99999.0;
                if (lb < 0) lb = 99999.0;
                r = la < lb ? NSOrderedAscending : (la > lb ? NSOrderedDescending : NSOrderedSame);
                break;
            }
            case KMNodeSortExpiry: {
                NSInteger da = a.hasExpiryDate ? a.expiryDays : 999999;
                NSInteger db = b.hasExpiryDate ? b.expiryDays : 999999;
                r = da < db ? NSOrderedAscending : (da > db ? NSOrderedDescending : NSOrderedSame);
                break;
            }
            case KMNodeSortWeight:
            default:
                r = a.info.weight < b.info.weight ? NSOrderedAscending : (a.info.weight > b.info.weight ? NSOrderedDescending : NSOrderedSame);
                if (r == NSOrderedSame) {
                    r = [[a.info.name lowercaseString] compare:[b.info.name lowercaseString]];
                }
                break;
        }
        return ascending ? r : (r == NSOrderedAscending ? NSOrderedDescending : (r == NSOrderedDescending ? NSOrderedAscending : NSOrderedSame));
    }];
    return filtered;
}

+ (NSString *)labelForSortField:(KMNodeSortField)field {
    switch (field) {
        case KMNodeSortName: return @"名称";
        case KMNodeSortCpu: return @"CPU 占用";
        case KMNodeSortRam: return @"内存占用";
        case KMNodeSortSpeed: return @"实时网速";
        case KMNodeSortTraffic: return @"流量占比";
        case KMNodeSortLatency: return @"平均延迟";
        case KMNodeSortExpiry: return @"到期时间";
        case KMNodeSortWeight:
        default: return @"默认权重";
    }
}

@end
