#import "KMRealtimeStream.h"
#import "KMCompat.h"
#import "KMTlsTransport.h"

@interface KMRealtimeStream () <KMWebSocketClientDelegate> {
    KMRpcClient *_client;
    NSTimer *_timer;
    KMWebSocketClient *_ws;
    BOOL _running;
    BOOL _paused;
    BOOL _inFlight;
    NSInteger _consecutiveErrors;
    NSInteger _wsRpcId;
    dispatch_queue_t _wsQueue;
}
@end

@implementation KMRealtimeStream

- (instancetype)initWithClient:(KMRpcClient *)client interval:(NSTimeInterval)interval {
    self = [super init];
    if (self) {
        _client = client;
        _interval = MAX(1.0, MIN(60.0, interval));
        _wsRpcId = 1000;
        _wsQueue = dispatch_queue_create("com.komari.monitor6.stream", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)dealloc {
    [self stop];
}

- (void)start {
    if (_running) return;
    _running = YES;
    _paused = NO;
    _consecutiveErrors = 0;
    [self beginTransport];
}

- (void)updateInterval:(NSTimeInterval)interval {
    NSTimeInterval clamped = MAX(1.0, MIN(60.0, interval));
    if (fabs(_interval - clamped) < 0.1) return;
    _interval = clamped;
    if (_running && !_paused) {
        if (_ws.isConnected) {
            [self restartWsTimer];
        } else {
            [self restartPollingTimer];
        }
    }
}

- (void)pause {
    _paused = YES;
    [_timer invalidate];
    _timer = nil;
    [self closeWs];
    if (self.onTransportChanged) self.onTransportChanged(KMActiveTransportIdle);
}

- (void)resume {
    if (!_running || !_paused) return;
    _paused = NO;
    _consecutiveErrors = 0;
    [self beginTransport];
}

- (void)stop {
    _running = NO;
    [_timer invalidate];
    _timer = nil;
    [self closeWs];
}

- (void)beginTransport {
    KMTransportMode mode = _client.profile.transportMode;
    BOOL canTryWs = (mode == KMTransportModeWebSocket) ||
                    (mode == KMTransportModeAuto && _client.profile.authMode == KMAuthModeApiKey);
    if (canTryWs) {
        [self startWebSocket];
    } else {
        [self startPolling];
    }
}

- (void)startWebSocket {
    [self closeWs];
    [_timer invalidate];
    _timer = nil;

    NSString *httpBase = [_client baseUrl];
    NSString *wsUrl = nil;
    if ([[httpBase lowercaseString] hasPrefix:@"https://"]) {
        wsUrl = [@"wss://" stringByAppendingString:[httpBase substringFromIndex:8]];
    } else if ([[httpBase lowercaseString] hasPrefix:@"http://"]) {
        wsUrl = [@"ws://" stringByAppendingString:[httpBase substringFromIndex:7]];
    } else {
        [self startPolling];
        return;
    }
    wsUrl = [wsUrl stringByAppendingString:@"/api/rpc2"];

    NSDictionary *headers = [_client buildAuthHeadersWith2FA:nil];
    BOOL insecure = _client.profile.allowInsecureTLS;

    __weak typeof(self) weakSelf = self;
    dispatch_async(_wsQueue, ^{
        __strong typeof(self) s = weakSelf;
        if (!s || !s->_running || s->_paused) return;
        KMWebSocketClient *ws = [[KMWebSocketClient alloc] init];
        ws.delegate = s;
        NSError *err = nil;
        BOOL ok = [ws connectToURL:wsUrl headers:headers allowInsecure:insecure timeout:6.0 error:&err];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(self) st = weakSelf;
            if (!st || !st->_running || st->_paused) {
                [ws close];
                return;
            }
            if (!ok) {
                [st startPolling];
                return;
            }
            st->_ws = ws;
            if (st.onTransportChanged) st.onTransportChanged(KMActiveTransportRpc2WebSocket);
            [st sendWsStatusRequest];
            [st restartWsTimer];
        });
    });
}

- (void)restartWsTimer {
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:_interval
                                              target:self
                                            selector:@selector(sendWsStatusRequest)
                                            userInfo:nil
                                             repeats:YES];
}

- (void)sendWsStatusRequest {
    if (!_ws.isConnected || !_running || _paused) return;
    NSInteger rid = ++_wsRpcId;
    NSString *json = [NSString stringWithFormat:@"{\"jsonrpc\":\"2.0\",\"id\":%ld,\"method\":\"common:getNodesLatestStatus\"}", (long)rid];
    __weak typeof(self) weakSelf = self;
    KMWebSocketClient *ws = _ws;
    dispatch_async(_wsQueue, ^{
        if (![ws sendText:json]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf fallbackToPolling];
            });
        }
    });
}

- (void)webSocket:(KMWebSocketClient *)client didReceiveText:(NSString *)text {
    (void)client;
    NSDictionary *decoded = KMSafeDict(KMDecodeJSONString(text));
    NSDictionary *result = decoded ? KMSafeDict(decoded[@"result"]) : nil;
    if (!result) return;
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (id key in result) {
        NSDictionary *val = KMSafeDict(result[key]);
        if (val) {
            NSString *ks = KMSafeStringOrEmpty(key);
            out[ks] = [KMNodeStatus fromRpcJSON:val uuid:ks];
        }
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self->_running || self->_paused) return;
        self->_consecutiveErrors = 0;
        if (self.onData) self.onData(out);
    });
}

- (void)webSocket:(KMWebSocketClient *)client didCloseWithError:(NSError *)error {
    (void)client;
    (void)error;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self fallbackToPolling];
    });
}

- (void)fallbackToPolling {
    [self closeWs];
    if (_running && !_paused) {
        [self startPolling];
    }
}

- (void)startPolling {
    [self closeWs];
    if (self.onTransportChanged) self.onTransportChanged(KMActiveTransportRpc2Polling);
    [self pollOnce];
    [self restartPollingTimer];
}

- (void)restartPollingTimer {
    [_timer invalidate];
    NSInteger mult = 1;
    if (_consecutiveErrors == 1) mult = 2;
    else if (_consecutiveErrors == 2) mult = 4;
    else if (_consecutiveErrors >= 3) mult = 6;
    NSTimeInterval effective = MAX(2.0, MIN(60.0, _interval * (double)mult));
    _timer = [NSTimer scheduledTimerWithTimeInterval:effective
                                              target:self
                                            selector:@selector(pollOnce)
                                            userInfo:nil
                                             repeats:YES];
}

- (void)pollOnce {
    if (!_running || _paused || _inFlight) return;
    _inFlight = YES;
    __weak typeof(self) weakSelf = self;
    [_client getNodesLatestStatus:nil completion:^(NSDictionary *statuses, NSError *error) {
        __strong typeof(self) s = weakSelf;
        if (!s) return;
        s->_inFlight = NO;
        if (!s->_running || s->_paused) return;
        if (error) {
            // Q15: Read Retry-After if rate-limited (HTTP 429)
            NSTimeInterval ra = KMErrorRetryAfter(error);
            s->_consecutiveErrors++;
            if (s.onTransportChanged) s.onTransportChanged(KMActiveTransportReconnecting);
            if (s.onError) s.onError(error);
            if (ra > s->_interval) {
                [s->_timer invalidate];
                s->_timer = [NSTimer scheduledTimerWithTimeInterval:MIN(300.0, ra)
                                                          target:s
                                                        selector:@selector(restartAndPoll)
                                                        userInfo:nil
                                                         repeats:NO];
            } else {
                [s restartPollingTimer];
            }
            return;
        }
        BOOL hadErrors = s->_consecutiveErrors > 0;
        s->_consecutiveErrors = 0;
        if (s.onTransportChanged) s.onTransportChanged(KMActiveTransportRpc2Polling);
        if (s.onData) s.onData(statuses ?: @{});
        if (hadErrors) [s restartPollingTimer];
    }];
}

- (void)restartAndPoll {
    [self restartPollingTimer];
    [self pollOnce];
}

- (void)closeWs {
    _ws.delegate = nil;
    [_ws close];
    _ws = nil;
}

@end
