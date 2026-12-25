#import "KMTlsTransport.h"
#import "KMCompat.h"
#import <openssl/ssl.h>
#import <openssl/err.h>
#import <openssl/x509v3.h>
#import <sys/socket.h>
#import <sys/types.h>
#import <sys/select.h>
#import <netinet/in.h>
#import <netinet/tcp.h>
#import <arpa/inet.h>
#import <netdb.h>
#import <fcntl.h>
#import <unistd.h>
#import <errno.h>
#import <string.h>
#include <pthread.h>

static NSString *const KMTlsErrorDomain = @"com.komari.monitor6.tls";

static NSError *KMMakeTlsError(NSInteger code, NSString *desc) {
    return [NSError errorWithDomain:KMTlsErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: desc ?: @"网络请求失败"}];
}

static BOOL KMIsIPLiteral(const char *host) {
    if (!host) return NO;
    struct in_addr ipv4;
    struct in6_addr ipv6;
    return inet_pton(AF_INET, host, &ipv4) == 1 || inet_pton(AF_INET6, host, &ipv6) == 1;
}

static NSString *KMOpenSSLErrorMessage(NSString *prefix) {
    unsigned long err = ERR_get_error();
    if (err != 0) {
        char buf[256];
        ERR_error_string_n(err, buf, sizeof(buf));
        return [NSString stringWithFormat:@"%@: %s", prefix, buf];
    }
    return prefix;
}

static SSL_CTX *KMSharedSSLContext(BOOL allowInsecure) {
    static SSL_CTX *verifiedCtx = NULL;
    static SSL_CTX *insecureCtx = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SSL_library_init();
        SSL_load_error_strings();
        OpenSSL_add_all_algorithms();

        NSString *caPath = [[NSBundle mainBundle] pathForResource:@"cacert" ofType:@"pem"];

        verifiedCtx = SSL_CTX_new(TLS_client_method());
        if (verifiedCtx) {
            SSL_CTX_set_min_proto_version(verifiedCtx, TLS1_2_VERSION);
            SSL_CTX_set_options(verifiedCtx, SSL_OP_NO_SSLv2 | SSL_OP_NO_SSLv3 | SSL_OP_NO_COMPRESSION);
            if (caPath.length > 0) {
                SSL_CTX_load_verify_locations(verifiedCtx, [caPath fileSystemRepresentation], NULL);
            }
            SSL_CTX_set_verify(verifiedCtx, SSL_VERIFY_PEER, NULL);
        }

        insecureCtx = SSL_CTX_new(TLS_client_method());
        if (insecureCtx) {
            SSL_CTX_set_min_proto_version(insecureCtx, TLS1_2_VERSION);
            SSL_CTX_set_options(insecureCtx, SSL_OP_NO_SSLv2 | SSL_OP_NO_SSLv3 | SSL_OP_NO_COMPRESSION);
            SSL_CTX_set_verify(insecureCtx, SSL_VERIFY_NONE, NULL);
        }
    });
    return allowInsecure ? insecureCtx : verifiedCtx;
}

static int KMWaitSocket(int fd, BOOL forWrite, NSTimeInterval timeout) {
    if (fd < 0 || fd >= FD_SETSIZE) return -1;
    fd_set fds;
    FD_ZERO(&fds);
    FD_SET(fd, &fds);
    struct timeval tv;
    NSTimeInterval t = timeout > 0 ? timeout : 10.0;
    tv.tv_sec = (long)t;
    tv.tv_usec = (int)((t - (long)t) * 1000000.0);
    int r = select(fd + 1, forWrite ? NULL : &fds, forWrite ? &fds : NULL, NULL, &tv);
    if (r < 0 && errno == EINTR) return 1;
    return r;
}

@implementation KMHTTPResponse
@end

#pragma mark - KMTlsStream

@interface KMTlsStream () {
    int _fd;
    BOOL _usesTLS;
    volatile BOOL _connected;
    SSL *_ssl;
    pthread_mutex_t _sslMutex;
}
@end

@implementation KMTlsStream

- (instancetype)init {
    self = [super init];
    if (self) {
        _fd = -1;
        pthread_mutex_init(&_sslMutex, NULL);
    }
    return self;
}

- (void)dealloc {
    [self close];
    pthread_mutex_destroy(&_sslMutex);
}

- (BOOL)isConnected {
    return _connected && _fd >= 0;
}

- (BOOL)usesTLS {
    return _usesTLS;
}

- (BOOL)isSocketAlive {
    if (!_connected || _fd < 0) return NO;
    fd_set rfds;
    FD_ZERO(&rfds);
    FD_SET(_fd, &rfds);
    struct timeval tv = {0, 0};
    int r = select(_fd + 1, &rfds, NULL, NULL, &tv);
    if (r == 0) return YES; // No unexpected EOF/error waiting
    if (r < 0) return NO;
    char peekBuf[1];
    ssize_t n = recv(_fd, peekBuf, 1, MSG_PEEK | MSG_DONTWAIT);
    if (n == 0) return NO;
    if (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK) return NO;
    return YES;
}

- (BOOL)connectToHost:(NSString *)host
                 port:(uint16_t)port
               useTLS:(BOOL)useTLS
        allowInsecure:(BOOL)allowInsecure
              timeout:(NSTimeInterval)timeout
                error:(NSError **)error {
    [self close];
    if (host.length == 0 || port == 0) {
        if (error) *error = KMMakeTlsError(-1, @"无效的服务器地址或端口");
        return NO;
    }

    struct addrinfo hints, *res = NULL, *p = NULL;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    char portStr[16];
    snprintf(portStr, sizeof(portStr), "%u", (unsigned)port);

    int gai = getaddrinfo([host UTF8String], portStr, &hints, &res);
    if (gai != 0 || !res) {
        if (error) *error = KMMakeTlsError(gai, [NSString stringWithFormat:@"DNS 解析失败: %s", gai_strerror(gai)]);
        return NO;
    }

    NSTimeInterval t = timeout > 0 ? timeout : 12.0;
    int sock = -1;
    int lastErr = 0;

    for (p = res; p != NULL; p = p->ai_next) {
        sock = socket(p->ai_family, p->ai_socktype, p->ai_protocol);
        if (sock < 0) {
            lastErr = errno;
            continue;
        }
        int one = 1;
        setsockopt(sock, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
        setsockopt(sock, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));

        int flags = fcntl(sock, F_GETFL, 0);
        fcntl(sock, F_SETFL, flags | O_NONBLOCK);

        int c = connect(sock, p->ai_addr, p->ai_addrlen);
        if (c < 0 && errno != EINPROGRESS) {
            lastErr = errno;
            close(sock);
            sock = -1;
            continue;
        }
        if (c < 0) {
            int sel = KMWaitSocket(sock, YES, t);
            if (sel <= 0) {
                lastErr = (sel == 0) ? ETIMEDOUT : errno;
                close(sock);
                sock = -1;
                continue;
            }
            int so_err = 0;
            socklen_t len = sizeof(so_err);
            getsockopt(sock, SOL_SOCKET, SO_ERROR, &so_err, &len);
            if (so_err != 0) {
                lastErr = so_err;
                close(sock);
                sock = -1;
                continue;
            }
        }
        break;
    }
    freeaddrinfo(res);

    if (sock < 0) {
        if (error) *error = KMMakeTlsError(lastErr, [NSString stringWithFormat:@"无法连接服务器 (%s)", strerror(lastErr ?: ETIMEDOUT)]);
        return NO;
    }

    _fd = sock;
    _usesTLS = useTLS;

    if (useTLS) {
        SSL_CTX *ctx = KMSharedSSLContext(allowInsecure);
        if (!ctx) {
            [self close];
            if (error) *error = KMMakeTlsError(-2, @"SSL 上下文初始化失败");
            return NO;
        }
        _ssl = SSL_new(ctx);
        if (!_ssl) {
            [self close];
            if (error) *error = KMMakeTlsError(-2, @"SSL 会话创建失败");
            return NO;
        }
        const char *hostCStr = [host UTF8String];
        if (!KMIsIPLiteral(hostCStr)) {
            SSL_set_tlsext_host_name(_ssl, hostCStr);
        }
        if (!allowInsecure) {
            X509_VERIFY_PARAM *param = SSL_get0_param(_ssl);
            if (KMIsIPLiteral(hostCStr)) {
                X509_VERIFY_PARAM_set1_ip_asc(param, hostCStr);
            } else {
                X509_VERIFY_PARAM_set_hostflags(param, X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS);
                X509_VERIFY_PARAM_set1_host(param, hostCStr, 0);
            }
        }
        SSL_set_fd(_ssl, _fd);

        NSTimeInterval deadline = [[NSDate date] timeIntervalSince1970] + t;
        while (YES) {
            ERR_clear_error();
            int rc = SSL_connect(_ssl);
            if (rc == 1) break;
            int sslErr = SSL_get_error(_ssl, rc);
            NSTimeInterval rem = deadline - [[NSDate date] timeIntervalSince1970];
            if (rem <= 0) {
                [self close];
                if (error) *error = KMMakeTlsError(-3, @"TLS 握手超时");
                return NO;
            }
            if (sslErr == SSL_ERROR_WANT_READ) {
                if (KMWaitSocket(_fd, NO, rem) <= 0) {
                    [self close];
                    if (error) *error = KMMakeTlsError(-3, @"TLS 握手超时");
                    return NO;
                }
            } else if (sslErr == SSL_ERROR_WANT_WRITE) {
                if (KMWaitSocket(_fd, YES, rem) <= 0) {
                    [self close];
                    if (error) *error = KMMakeTlsError(-3, @"TLS 握手超时");
                    return NO;
                }
            } else {
                long verifyRes = SSL_get_verify_result(_ssl);
                NSString *msg = (!allowInsecure && verifyRes != X509_V_OK)
                    ? [NSString stringWithFormat:@"SSL 证书校验失败 (%s)", X509_verify_cert_error_string(verifyRes)]
                    : KMOpenSSLErrorMessage(@"TLS 握手失败");
                [self close];
                if (error) *error = KMMakeTlsError(-4, msg);
                return NO;
            }
        }
    }

    _connected = YES;
    return YES;
}

- (NSInteger)writeBytes:(const void *)bytes length:(NSUInteger)length timeout:(NSTimeInterval)timeout error:(NSError **)error {
    if (!self.isConnected || length == 0) return 0;
    NSTimeInterval deadline = [[NSDate date] timeIntervalSince1970] + (timeout > 0 ? timeout : 15.0);
    while (YES) {
        if (!self.isConnected) {
            if (error) *error = KMMakeTlsError(-5, @"连接已关闭");
            return -1;
        }
        NSTimeInterval rem = deadline - [[NSDate date] timeIntervalSince1970];
        if (rem <= 0) {
            if (error) *error = KMMakeTlsError(ETIMEDOUT, @"请求发送超时");
            return -1;
        }
        int curFd = _fd;
        if (_usesTLS) {
            pthread_mutex_lock(&_sslMutex);
            if (!_ssl || !_connected) {
                pthread_mutex_unlock(&_sslMutex);
                if (error) *error = KMMakeTlsError(-5, @"TLS 连接已关闭");
                return -1;
            }
            ERR_clear_error();
            int rc = SSL_write(_ssl, bytes, (int)length);
            int sslErr = (rc > 0) ? SSL_ERROR_NONE : SSL_get_error(_ssl, rc);
            NSString *errMsg = (rc <= 0 && sslErr != SSL_ERROR_WANT_READ && sslErr != SSL_ERROR_WANT_WRITE)
                ? KMOpenSSLErrorMessage(@"TLS 写入失败") : nil;
            pthread_mutex_unlock(&_sslMutex);

            if (rc > 0) return rc;
            if (sslErr == SSL_ERROR_WANT_READ || sslErr == SSL_ERROR_WANT_WRITE) {
                if (KMWaitSocket(curFd, sslErr == SSL_ERROR_WANT_WRITE, rem) <= 0) {
                    if (error) *error = KMMakeTlsError(ETIMEDOUT, @"请求发送超时");
                    return -1;
                }
                continue;
            }
            if (error) *error = KMMakeTlsError(-5, errMsg ?: @"TLS 写入失败");
            return -1;
        } else {
            ssize_t rc = send(curFd, bytes, length, 0);
            if (rc >= 0) return (NSInteger)rc;
            if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
                if (KMWaitSocket(curFd, YES, rem) <= 0) {
                    if (error) *error = KMMakeTlsError(ETIMEDOUT, @"请求发送超时");
                    return -1;
                }
                continue;
            }
            if (error) *error = KMMakeTlsError(errno, [NSString stringWithFormat:@"TCP 发送失败 (%s)", strerror(errno)]);
            return -1;
        }
    }
}

- (BOOL)writeAllData:(NSData *)data timeout:(NSTimeInterval)timeout error:(NSError **)error {
    const uint8_t *ptr = (const uint8_t *)data.bytes;
    NSUInteger rem = data.length;
    while (rem > 0) {
        NSInteger n = [self writeBytes:ptr length:rem timeout:timeout error:error];
        if (n <= 0) return NO;
        ptr += n;
        rem -= (NSUInteger)n;
    }
    return YES;
}

- (NSInteger)readBytes:(void *)buffer maxLength:(NSUInteger)maxLength timeout:(NSTimeInterval)timeout error:(NSError **)error {
    if (!self.isConnected || maxLength == 0) return -1;
    NSTimeInterval deadline = [[NSDate date] timeIntervalSince1970] + (timeout > 0 ? timeout : 20.0);
    while (YES) {
        if (!self.isConnected) return 0;
        NSTimeInterval rem = deadline - [[NSDate date] timeIntervalSince1970];
        if (rem <= 0) {
            if (error) *error = KMMakeTlsError(ETIMEDOUT, @"服务器响应超时");
            return -1;
        }
        int curFd = _fd;
        if (_usesTLS) {
            pthread_mutex_lock(&_sslMutex);
            if (!_ssl || !_connected) {
                pthread_mutex_unlock(&_sslMutex);
                return 0;
            }
            ERR_clear_error();
            int rc = SSL_read(_ssl, buffer, (int)maxLength);
            int sslErr = (rc > 0) ? SSL_ERROR_NONE : SSL_get_error(_ssl, rc);
            unsigned long peekErr = (rc <= 0) ? ERR_peek_error() : 0;
            int sysErrno = errno;
            NSString *errMsg = (rc <= 0 && sslErr != SSL_ERROR_ZERO_RETURN &&
                                sslErr != SSL_ERROR_WANT_READ && sslErr != SSL_ERROR_WANT_WRITE)
                ? KMOpenSSLErrorMessage(@"TLS 读取失败") : nil;
            pthread_mutex_unlock(&_sslMutex);

            if (rc > 0) return rc;
            if (sslErr == SSL_ERROR_ZERO_RETURN) return 0;
            if (sslErr == SSL_ERROR_WANT_READ || sslErr == SSL_ERROR_WANT_WRITE) {
                if (KMWaitSocket(curFd, sslErr == SSL_ERROR_WANT_WRITE, rem) <= 0) {
                    if (error) *error = KMMakeTlsError(ETIMEDOUT, @"服务器响应超时");
                    return -1;
                }
                continue;
            }
            if (sslErr == SSL_ERROR_SYSCALL && sysErrno == 0 && peekErr == 0) {
                return 0;
            }
            if (error) *error = KMMakeTlsError(-6, errMsg ?: @"TLS 读取失败");
            return -1;
        } else {
            ssize_t rc = recv(curFd, buffer, maxLength, 0);
            if (rc >= 0) return (NSInteger)rc;
            if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
                if (KMWaitSocket(curFd, NO, rem) <= 0) {
                    if (error) *error = KMMakeTlsError(ETIMEDOUT, @"服务器响应超时");
                    return -1;
                }
                continue;
            }
            if (error) *error = KMMakeTlsError(errno, [NSString stringWithFormat:@"TCP 读取失败 (%s)", strerror(errno)]);
            return -1;
        }
    }
}

- (void)close {
    _connected = NO;
    int fdToClose = _fd;
    if (fdToClose >= 0) {
        shutdown(fdToClose, SHUT_RDWR);
    }
    pthread_mutex_lock(&_sslMutex);
    if (_ssl) {
        SSL_free(_ssl);
        _ssl = NULL;
    }
    if (_fd >= 0) {
        close(_fd);
        _fd = -1;
    }
    pthread_mutex_unlock(&_sslMutex);
}

@end

#pragma mark - Connection Pool & HTTP/1.1 Keep-Alive Client

@interface KMPooledConn : NSObject
@property (nonatomic, strong) KMTlsStream *stream;
@property (nonatomic, assign) NSTimeInterval lastUsedAt;
@end

@implementation KMPooledConn
@end

@implementation KMTlsHTTPClient

+ (NSMutableDictionary *)poolDict {
    static NSMutableDictionary *dict = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dict = [NSMutableDictionary dictionary];
    });
    return dict;
}

+ (void)invalidatePooledConnections {
    NSMutableDictionary *pool = [self poolDict];
    @synchronized(pool) {
        for (KMPooledConn *c in pool.allValues) {
            [c.stream close];
        }
        [pool removeAllObjects];
    }
}

+ (KMTlsStream *)checkoutStreamForKey:(NSString *)key
                               host:(NSString *)host
                               port:(uint16_t)port
                             useTLS:(BOOL)useTLS
                      allowInsecure:(BOOL)allowInsecure
                            timeout:(NSTimeInterval)timeout
                         fromPoolOut:(BOOL *)outFromPool
                              error:(NSError **)error {
    NSMutableDictionary *pool = [self poolDict];
    KMPooledConn *cached = nil;
    @synchronized(pool) {
        cached = pool[key];
        if (cached) {
            [pool removeObjectForKey:key];
        }
    }
    if (cached) {
        NSTimeInterval age = [[NSDate date] timeIntervalSince1970] - cached.lastUsedAt;
        if (age < 25.0 && [cached.stream isSocketAlive]) {
            if (outFromPool) *outFromPool = YES;
            return cached.stream;
        }
        [cached.stream close];
    }
    if (outFromPool) *outFromPool = NO;
    KMTlsStream *stream = [[KMTlsStream alloc] init];
    if (![stream connectToHost:host port:port useTLS:useTLS allowInsecure:allowInsecure timeout:timeout error:error]) {
        return nil;
    }
    return stream;
}

+ (void)checkinStream:(KMTlsStream *)stream forKey:(NSString *)key {
    if (!stream || !stream.isConnected || key.length == 0) {
        [stream close];
        return;
    }
    NSMutableDictionary *pool = [self poolDict];
    @synchronized(pool) {
        if (pool.count > 12) {
            for (KMPooledConn *c in pool.allValues) [c.stream close];
            [pool removeAllObjects];
        }
        KMPooledConn *existing = pool[key];
        if (existing) [existing.stream close];
        KMPooledConn *c = [[KMPooledConn alloc] init];
        c.stream = stream;
        c.lastUsedAt = [[NSDate date] timeIntervalSince1970];
        pool[key] = c;
    }
}

+ (KMHTTPResponse *)sendMethod:(NSString *)method
                           url:(NSString *)urlString
                       headers:(NSDictionary *)headers
                          body:(NSData *)body
                 allowInsecure:(BOOL)allowInsecure
                       timeout:(NSTimeInterval)timeout
                         error:(NSError **)error {
    NSString *curMethod = [method ?: @"GET" uppercaseString];
    NSString *curURL = urlString;
    NSDictionary *curHeaders = headers ?: @{};
    NSData *curBody = body;

    for (int redirectHop = 0; redirectHop < 5; redirectHop++) {
        NSString *scheme = nil, *host = nil, *pathAndQuery = nil;
        uint16_t port = 0;
        if (!KMParseURLParts(curURL, &scheme, &host, &port, &pathAndQuery)) {
            if (error) *error = KMMakeTlsError(-10, @"服务器地址格式无效");
            return nil;
        }
        BOOL useTLS = [scheme isEqualToString:@"https"];
        if (!useTLS && ![scheme isEqualToString:@"http"]) {
            if (error) *error = KMMakeTlsError(-10, @"仅支持 HTTP / HTTPS 协议");
            return nil;
        }

        NSError *hopErr = nil;
        KMHTTPResponse *resp = [self performSingleHTTPMethod:curMethod
                                                        host:host
                                                        port:port
                                                      useTLS:useTLS
                                               allowInsecure:allowInsecure
                                                        path:pathAndQuery
                                                     headers:curHeaders
                                                        body:curBody
                                                     timeout:timeout
                                                       error:&hopErr];
        if (!resp) {
            if (error) *error = hopErr;
            return nil;
        }
        resp.finalURL = curURL;

        NSInteger sc = resp.statusCode;
        NSString *loc = resp.headers[@"location"];
        if ((sc == 301 || sc == 302 || sc == 303 || sc == 307 || sc == 308) && loc.length > 0) {
            NSURL *base = [NSURL URLWithString:curURL];
            NSURL *next = [NSURL URLWithString:loc relativeToURL:base].absoluteURL;
            if (!next || next.host.length == 0) {
                return resp;
            }
            if (![next.host isEqualToString:host] && curHeaders[@"Authorization"]) {
                NSMutableDictionary *stripped = [curHeaders mutableCopy];
                [stripped removeObjectForKey:@"Authorization"];
                curHeaders = stripped;
            }
            if ((sc == 301 || sc == 302 || sc == 303) && ![curMethod isEqualToString:@"HEAD"]) {
                curMethod = @"GET";
                curBody = nil;
            }
            curURL = next.absoluteString;
            continue;
        }
        return resp;
    }

    if (error) *error = KMMakeTlsError(-11, @"重定向次数过多");
    return nil;
}

+ (KMHTTPResponse *)performSingleHTTPMethod:(NSString *)method
                                       host:(NSString *)host
                                       port:(uint16_t)port
                                     useTLS:(BOOL)useTLS
                              allowInsecure:(BOOL)allowInsecure
                                       path:(NSString *)path
                                    headers:(NSDictionary *)headers
                                       body:(NSData *)body
                                    timeout:(NSTimeInterval)timeout
                                      error:(NSError **)error {
    NSString *poolKey = [NSString stringWithFormat:@"%@:%u:%d:%d", [host lowercaseString], (unsigned)port, useTLS ? 1 : 0, allowInsecure ? 1 : 0];
    BOOL fromPool = NO;
    KMTlsStream *stream = [self checkoutStreamForKey:poolKey host:host port:port useTLS:useTLS allowInsecure:allowInsecure timeout:timeout fromPoolOut:&fromPool error:error];
    if (!stream) return nil;

    NSString *hostHeader = ((useTLS && port == 443) || (!useTLS && port == 80))
        ? host
        : [NSString stringWithFormat:@"%@:%u", host, (unsigned)port];

    NSMutableString *req = [NSMutableString stringWithFormat:@"%@ %@ HTTP/1.1\r\n", method, path.length > 0 ? path : @"/"];
    [req appendFormat:@"Host: %@\r\n", hostHeader];
    [req appendString:@"Connection: keep-alive\r\n"];
    [req appendString:@"Accept-Encoding: gzip, deflate\r\n"];
    if (!headers[@"User-Agent"] && !headers[@"user-agent"]) {
        [req appendString:@"User-Agent: Komari-iOS6/1.3.3\r\n"];
    }
    BOOL hasCL = NO;
    for (NSString *k in headers) {
        NSString *lk = [k lowercaseString];
        if ([lk isEqualToString:@"content-length"]) hasCL = YES;
        if (body.length == 0 && [lk isEqualToString:@"content-type"] && [method isEqualToString:@"GET"]) {
            continue;
        }
        [req appendFormat:@"%@: %@\r\n", k, headers[k]];
    }
    if (!hasCL && body.length > 0) {
        [req appendFormat:@"Content-Length: %lu\r\n", (unsigned long)body.length];
    }
    [req appendString:@"\r\n"];

    NSMutableData *wire = [[req dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    if (body.length > 0) [wire appendData:body];

    NSError *ioErr = nil;
    if (![stream writeAllData:wire timeout:timeout error:&ioErr]) {
        [stream close];
        if (fromPool) {
            // Transparently retry once on a fresh connection if pooled socket closed
            stream = [self checkoutStreamForKey:poolKey host:host port:port useTLS:useTLS allowInsecure:allowInsecure timeout:timeout fromPoolOut:&fromPool error:error];
            if (!stream) return nil;
            if (![stream writeAllData:wire timeout:timeout error:error]) {
                [stream close];
                return nil;
            }
        } else {
            if (error) *error = ioErr;
            return nil;
        }
    }

    // Read response header first
    NSMutableData *rxBuf = [NSMutableData data];
    NSData *sep = [@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
    NSRange sepRange = NSMakeRange(NSNotFound, 0);
    uint8_t tmp[4096];

    while (rxBuf.length < 65536) {
        NSInteger n = [stream readBytes:tmp maxLength:sizeof(tmp) timeout:timeout error:&ioErr];
        if (n <= 0) {
            if (rxBuf.length == 0 && fromPool) {
                [stream close];
                // Pooled keep-alive connection expired server-side; retry once cleanly
                return [self performFreshHTTPMethod:method host:host port:port useTLS:useTLS allowInsecure:allowInsecure path:path wire:wire poolKey:poolKey timeout:timeout error:error];
            }
            [stream close];
            if (error) *error = ioErr ?: KMMakeTlsError(-12, @"服务器关闭了连接");
            return nil;
        }
        [rxBuf appendBytes:tmp length:(NSUInteger)n];
        sepRange = [rxBuf rangeOfData:sep options:0 range:NSMakeRange(0, rxBuf.length)];
        if (sepRange.location != NSNotFound) break;
    }
    if (sepRange.location == NSNotFound) {
        [stream close];
        if (error) *error = KMMakeTlsError(-13, @"HTTP 响应头异常");
        return nil;
    }

    return [self finishReadingStream:stream
                           initialRx:rxBuf
                            sepRange:sepRange
                              method:method
                             poolKey:poolKey
                             timeout:timeout
                               error:error];
}

+ (KMHTTPResponse *)performFreshHTTPMethod:(NSString *)method
                                      host:(NSString *)host
                                      port:(uint16_t)port
                                    useTLS:(BOOL)useTLS
                             allowInsecure:(BOOL)allowInsecure
                                      path:(NSString *)path
                                      wire:(NSData *)wire
                                   poolKey:(NSString *)poolKey
                                   timeout:(NSTimeInterval)timeout
                                     error:(NSError **)error {
    (void)path;
    KMTlsStream *stream = [[KMTlsStream alloc] init];
    if (![stream connectToHost:host port:port useTLS:useTLS allowInsecure:allowInsecure timeout:timeout error:error]) {
        return nil;
    }
    if (![stream writeAllData:wire timeout:timeout error:error]) {
        [stream close];
        return nil;
    }
    NSMutableData *rxBuf = [NSMutableData data];
    NSData *sep = [@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
    NSRange sepRange = NSMakeRange(NSNotFound, 0);
    uint8_t tmp[4096];
    NSError *ioErr = nil;
    while (rxBuf.length < 65536) {
        NSInteger n = [stream readBytes:tmp maxLength:sizeof(tmp) timeout:timeout error:&ioErr];
        if (n <= 0) {
            [stream close];
            if (error) *error = ioErr ?: KMMakeTlsError(-12, @"服务器关闭了连接");
            return nil;
        }
        [rxBuf appendBytes:tmp length:(NSUInteger)n];
        sepRange = [rxBuf rangeOfData:sep options:0 range:NSMakeRange(0, rxBuf.length)];
        if (sepRange.location != NSNotFound) break;
    }
    if (sepRange.location == NSNotFound) {
        [stream close];
        if (error) *error = KMMakeTlsError(-13, @"HTTP 响应头异常");
        return nil;
    }
    return [self finishReadingStream:stream initialRx:rxBuf sepRange:sepRange method:method poolKey:poolKey timeout:timeout error:error];
}

+ (KMHTTPResponse *)finishReadingStream:(KMTlsStream *)stream
                              initialRx:(NSMutableData *)rxBuf
                               sepRange:(NSRange)sepRange
                                 method:(NSString *)method
                                poolKey:(NSString *)poolKey
                                timeout:(NSTimeInterval)timeout
                                  error:(NSError **)error {
    NSString *headerStr = [[NSString alloc] initWithData:[rxBuf subdataWithRange:NSMakeRange(0, sepRange.location)]
                                                encoding:NSUTF8StringEncoding];
    NSArray *lines = [headerStr componentsSeparatedByString:@"\r\n"];
    if (lines.count == 0) {
        [stream close];
        if (error) *error = KMMakeTlsError(-13, @"HTTP 状态行为空");
        return nil;
    }
    NSArray *statusParts = [lines[0] componentsSeparatedByString:@" "];
    NSInteger statusCode = statusParts.count >= 2 ? [statusParts[1] integerValue] : 0;

    NSMutableDictionary *respHeaders = [NSMutableDictionary dictionary];
    NSMutableArray *setCookies = [NSMutableArray array];
    BOOL isChunked = NO;
    long long contentLength = -1;
    BOOL serverClose = NO;

    for (NSUInteger i = 1; i < lines.count; i++) {
        NSRange colon = [lines[i] rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        NSString *k = [[lines[i] substringToIndex:colon.location] lowercaseString];
        NSString *v = KMTrim([lines[i] substringFromIndex:colon.location + 1]);
        respHeaders[k] = v;
        if ([k isEqualToString:@"set-cookie"] && v.length > 0) {
            [setCookies addObject:v];
        } else if ([k isEqualToString:@"transfer-encoding"] && KMStringContainsCI(v, @"chunked")) {
            isChunked = YES;
        } else if ([k isEqualToString:@"content-length"]) {
            contentLength = [v longLongValue];
        } else if ([k isEqualToString:@"connection"] && KMStringContainsCI(v, @"close")) {
            serverClose = YES;
        }
    }

    NSUInteger bodyOffset = sepRange.location + sepRange.length;
    NSMutableData *bodyAccumulator = [[rxBuf subdataWithRange:NSMakeRange(bodyOffset, rxBuf.length - bodyOffset)] mutableCopy];
    NSData *finalBody = nil;
    BOOL canReuse = !serverClose;
    uint8_t tmp[8192];

    if ([method isEqualToString:@"HEAD"] || statusCode == 204 || statusCode == 304) {
        finalBody = [NSData data];
    } else if (isChunked) {
        NSMutableData *decoded = [NSMutableData data];
        NSUInteger parsePos = 0;
        BOOL chunkDone = NO;
        while (!chunkDone) {
            while (YES) {
                const uint8_t *b = (const uint8_t *)bodyAccumulator.bytes;
                NSUInteger len = bodyAccumulator.length;
                NSUInteger crlf = NSNotFound;
                for (NSUInteger p = parsePos; p + 1 < len; p++) {
                    if (b[p] == '\r' && b[p + 1] == '\n') { crlf = p; break; }
                }
                if (crlf == NSNotFound) {
                    NSInteger n = [stream readBytes:tmp maxLength:sizeof(tmp) timeout:timeout error:error];
                    if (n <= 0) { canReuse = NO; chunkDone = YES; break; }
                    [bodyAccumulator appendBytes:tmp length:(NSUInteger)n];
                    continue;
                }
                NSString *szStr = [[NSString alloc] initWithBytes:b + parsePos length:crlf - parsePos encoding:NSASCIIStringEncoding];
                NSRange semi = [szStr rangeOfString:@";"];
                if (semi.location != NSNotFound) szStr = [szStr substringToIndex:semi.location];
                unsigned long chunkSz = strtoul([KMTrim(szStr) UTF8String], NULL, 16);
                parsePos = crlf + 2;
                if (chunkSz == 0) {
                    // Consume trailing CRLF after last-chunk if available or read once
                    while (bodyAccumulator.length < parsePos + 2) {
                        NSInteger n = [stream readBytes:tmp maxLength:sizeof(tmp) timeout:1.0 error:nil];
                        if (n <= 0) break;
                        [bodyAccumulator appendBytes:tmp length:(NSUInteger)n];
                    }
                    chunkDone = YES;
                    break;
                }
                if (decoded.length + chunkSz > 24 * 1024 * 1024) {
                    [stream close];
                    if (error) *error = KMMakeTlsError(-14, @"响应体过大");
                    return nil;
                }
                while (bodyAccumulator.length < parsePos + chunkSz + 2) {
                    NSInteger n = [stream readBytes:tmp maxLength:sizeof(tmp) timeout:timeout error:error];
                    if (n <= 0) {
                        [stream close];
                        if (error && !*error) *error = KMMakeTlsError(-14, @"分块传输中断");
                        return nil;
                    }
                    [bodyAccumulator appendBytes:tmp length:(NSUInteger)n];
                }
                [decoded appendBytes:(const uint8_t *)bodyAccumulator.bytes + parsePos length:chunkSz];
                parsePos += chunkSz + 2;
                if (parsePos > 32768) {
                    [bodyAccumulator replaceBytesInRange:NSMakeRange(0, parsePos) withBytes:NULL length:0];
                    parsePos = 0;
                }
            }
        }
        finalBody = decoded;
    } else if (contentLength >= 0) {
        if (contentLength > 24 * 1024 * 1024) {
            [stream close];
            if (error) *error = KMMakeTlsError(-14, @"响应体过大");
            return nil;
        }
        while ((long long)bodyAccumulator.length < contentLength) {
            NSInteger n = [stream readBytes:tmp maxLength:sizeof(tmp) timeout:timeout error:error];
            if (n <= 0) {
                [stream close];
                if (error && !*error) *error = KMMakeTlsError(-14, @"响应未接收完整");
                return nil;
            }
            [bodyAccumulator appendBytes:tmp length:(NSUInteger)n];
        }
        if ((long long)bodyAccumulator.length > contentLength) {
            finalBody = [bodyAccumulator subdataWithRange:NSMakeRange(0, (NSUInteger)contentLength)];
        } else {
            finalBody = bodyAccumulator;
        }
    } else {
        canReuse = NO;
        while (bodyAccumulator.length < 24 * 1024 * 1024) {
            NSInteger n = [stream readBytes:tmp maxLength:sizeof(tmp) timeout:timeout error:nil];
            if (n <= 0) break;
            [bodyAccumulator appendBytes:tmp length:(NSUInteger)n];
        }
        finalBody = bodyAccumulator;
    }

    if (canReuse) {
        [self checkinStream:stream forKey:poolKey];
    } else {
        [stream close];
    }

    NSString *ce = [respHeaders[@"content-encoding"] lowercaseString];
    if (KMStringContains(ce, @"gzip") || KMStringContains(ce, @"deflate")) {
        finalBody = KMGunzipData(finalBody);
    }

    KMHTTPResponse *resp = [[KMHTTPResponse alloc] init];
    resp.statusCode = statusCode;
    resp.headers = respHeaders;
    resp.setCookieHeaders = setCookies;
    resp.body = finalBody ?: [NSData data];
    return resp;
}

@end

#pragma mark - KMWebSocketClient

@interface KMWebSocketClient () {
    KMTlsStream *_stream;
    dispatch_queue_t _readQueue;
    dispatch_queue_t _writeQueue;
    BOOL _connected;
    BOOL _closed;
}
@end

@implementation KMWebSocketClient

- (instancetype)init {
    self = [super init];
    if (self) {
        _readQueue = dispatch_queue_create("com.komari.monitor6.ws.read", DISPATCH_QUEUE_SERIAL);
        _writeQueue = dispatch_queue_create("com.komari.monitor6.ws.write", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)dealloc {
    [self close];
}

- (BOOL)isConnected {
    return _connected && !_closed && _stream.isConnected;
}

- (BOOL)connectToURL:(NSString *)urlString
             headers:(NSDictionary *)headers
       allowInsecure:(BOOL)allowInsecure
             timeout:(NSTimeInterval)timeout
               error:(NSError **)error {
    [self close];
    NSString *scheme = nil, *host = nil, *pathAndQuery = nil;
    uint16_t port = 0;
    if (!KMParseURLParts(urlString, &scheme, &host, &port, &pathAndQuery)) {
        if (error) *error = KMMakeTlsError(-20, @"WebSocket URL 无效");
        return NO;
    }
    BOOL useTLS = [scheme isEqualToString:@"wss"] || [scheme isEqualToString:@"https"];

    _stream = [[KMTlsStream alloc] init];
    if (![_stream connectToHost:host port:port useTLS:useTLS allowInsecure:allowInsecure timeout:timeout error:error]) {
        _stream = nil;
        return NO;
    }

    NSString *wsKey = KMBase64Encode(KMRandomBytes(16));
    NSString *hostHeader = ((useTLS && port == 443) || (!useTLS && port == 80))
        ? host
        : [NSString stringWithFormat:@"%@:%u", host, (unsigned)port];

    NSMutableString *handshake = [NSMutableString stringWithFormat:
        @"GET %@ HTTP/1.1\r\n"
        @"Host: %@\r\n"
        @"Upgrade: websocket\r\n"
        @"Connection: Upgrade\r\n"
        @"Sec-WebSocket-Key: %@\r\n"
        @"Sec-WebSocket-Version: 13\r\n",
        pathAndQuery, hostHeader, wsKey];
    for (NSString *k in headers) {
        NSString *lk = [k lowercaseString];
        if ([lk isEqualToString:@"content-type"] || [lk isEqualToString:@"accept"] ||
            [lk isEqualToString:@"connection"] || [lk isEqualToString:@"upgrade"] ||
            [lk isEqualToString:@"host"]) {
            continue;
        }
        [handshake appendFormat:@"%@: %@\r\n", k, headers[k]];
    }
    if (!headers[@"User-Agent"] && !headers[@"user-agent"]) {
        [handshake appendString:@"User-Agent: Komari-iOS6/1.3.3\r\n"];
    }
    [handshake appendString:@"\r\n"];

    if (![_stream writeAllData:[handshake dataUsingEncoding:NSUTF8StringEncoding] timeout:timeout error:error]) {
        [self close];
        return NO;
    }

    NSMutableData *resp = [NSMutableData data];
    NSData *sep = [@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t byte = 0;
    NSRange sepRange = NSMakeRange(NSNotFound, 0);
    while (resp.length < 8192) {
        NSInteger n = [_stream readBytes:&byte maxLength:1 timeout:timeout error:error];
        if (n <= 0) {
            [self close];
            if (error && !*error) *error = KMMakeTlsError(-21, @"WebSocket 握手中断");
            return NO;
        }
        [resp appendBytes:&byte length:1];
        sepRange = [resp rangeOfData:sep options:0 range:NSMakeRange(0, resp.length)];
        if (sepRange.location != NSNotFound) break;
    }

    NSString *hdr = [[NSString alloc] initWithData:resp encoding:NSUTF8StringEncoding];
    if (!KMStringContains(hdr, @" 101 ")) {
        [self close];
        if (error) *error = KMMakeTlsError(-22, @"WebSocket 升级被拒绝");
        return NO;
    }

    _closed = NO;
    _connected = YES;
    if ([self.delegate respondsToSelector:@selector(webSocketDidOpen:)]) {
        [self.delegate webSocketDidOpen:self];
    }

    __weak typeof(self) weakSelf = self;
    dispatch_async(_readQueue, ^{
        [weakSelf readLoop];
    });
    return YES;
}

- (BOOL)sendFrameWithOpcode:(uint8_t)opcode payload:(NSData *)payload {
    if (!self.isConnected) return NO;
    NSMutableData *frame = [NSMutableData dataWithCapacity:payload.length + 14];
    uint8_t b0 = 0x80 | (opcode & 0x0F);
    [frame appendBytes:&b0 length:1];

    uint64_t len = payload.length;
    if (len < 126) {
        uint8_t b1 = 0x80 | (uint8_t)len;
        [frame appendBytes:&b1 length:1];
    } else if (len <= 65535) {
        uint8_t b1 = 0x80 | 126;
        uint8_t ext[2] = { (uint8_t)(len >> 8), (uint8_t)(len & 0xFF) };
        [frame appendBytes:&b1 length:1];
        [frame appendBytes:ext length:2];
    } else {
        uint8_t b1 = 0x80 | 127;
        uint8_t ext[8];
        for (int i = 0; i < 8; i++) ext[i] = (uint8_t)((len >> ((7 - i) * 8)) & 0xFF);
        [frame appendBytes:&b1 length:1];
        [frame appendBytes:ext length:8];
    }

    NSData *maskData = KMRandomBytes(4);
    const uint8_t *mask = (const uint8_t *)maskData.bytes;
    [frame appendBytes:mask length:4];

    if (payload.length > 0) {
        NSMutableData *masked = [NSMutableData dataWithLength:payload.length];
        const uint8_t *src = (const uint8_t *)payload.bytes;
        uint8_t *dst = (uint8_t *)masked.mutableBytes;
        for (NSUInteger i = 0; i < payload.length; i++) {
            dst[i] = src[i] ^ mask[i & 3];
        }
        [frame appendData:masked];
    }

    __block BOOL ok = NO;
    dispatch_sync(_writeQueue, ^{
        if (self->_connected && !self->_closed && self->_stream) {
            ok = [self->_stream writeAllData:frame timeout:8.0 error:nil];
        }
    });
    return ok;
}

- (BOOL)sendText:(NSString *)text {
    return [self sendFrameWithOpcode:0x1 payload:[text dataUsingEncoding:NSUTF8StringEncoding]];
}

- (BOOL)sendBinary:(NSData *)data {
    return [self sendFrameWithOpcode:0x2 payload:data ?: [NSData data]];
}

- (BOOL)readExact:(uint8_t *)buf length:(NSUInteger)length {
    NSUInteger got = 0;
    while (got < length && !_closed && _stream.isConnected) {
        NSError *err = nil;
        NSInteger n = [_stream readBytes:buf + got maxLength:length - got timeout:35.0 error:&err];
        if (n <= 0) return NO;
        got += (NSUInteger)n;
    }
    return got == length;
}

- (void)readLoop {
    NSError *closeErr = nil;
    NSMutableData *fragBuf = nil;
    uint8_t fragOpcode = 0;

    while (!_closed && _stream.isConnected) {
        uint8_t hdr[2];
        if (![self readExact:hdr length:2]) {
            closeErr = KMMakeTlsError(-23, @"WebSocket 连接已断开");
            break;
        }
        BOOL fin = (hdr[0] & 0x80) != 0;
        uint8_t opcode = hdr[0] & 0x0F;
        BOOL masked = (hdr[1] & 0x80) != 0;
        uint64_t payloadLen = hdr[1] & 0x7F;
        if (payloadLen == 126) {
            uint8_t ext[2];
            if (![self readExact:ext length:2]) break;
            payloadLen = ((uint64_t)ext[0] << 8) | ext[1];
        } else if (payloadLen == 127) {
            uint8_t ext[8];
            if (![self readExact:ext length:8]) break;
            payloadLen = 0;
            for (int i = 0; i < 8; i++) payloadLen = (payloadLen << 8) | ext[i];
        }
        uint8_t maskKey[4] = {0};
        if (masked && ![self readExact:maskKey length:4]) break;

        if (payloadLen > 8 * 1024 * 1024) break;
        NSMutableData *payload = [NSMutableData dataWithLength:(NSUInteger)payloadLen];
        if (payloadLen > 0 && ![self readExact:(uint8_t *)payload.mutableBytes length:(NSUInteger)payloadLen]) {
            break;
        }
        if (masked && payloadLen > 0) {
            uint8_t *p = (uint8_t *)payload.mutableBytes;
            for (NSUInteger i = 0; i < payloadLen; i++) p[i] ^= maskKey[i & 3];
        }

        if (opcode == 0x9) {
            [self sendFrameWithOpcode:0xA payload:payload];
            continue;
        } else if (opcode == 0xA) {
            continue;
        } else if (opcode == 0x8) {
            break;
        }

        NSData *completeData = nil;
        uint8_t finalOpcode = opcode;
        if (opcode == 0x0) {
            if (fragBuf) [fragBuf appendData:payload];
            if (fin && fragBuf) {
                completeData = fragBuf;
                finalOpcode = fragOpcode;
                fragBuf = nil;
            }
        } else if (!fin) {
            fragOpcode = opcode;
            fragBuf = [payload mutableCopy];
        } else {
            completeData = payload;
        }

        if (completeData) {
            if (finalOpcode == 0x1) {
                NSString *text = [[NSString alloc] initWithData:completeData encoding:NSUTF8StringEncoding];
                if (text && [self.delegate respondsToSelector:@selector(webSocket:didReceiveText:)]) {
                    [self.delegate webSocket:self didReceiveText:text];
                }
            } else if (finalOpcode == 0x2) {
                if ([self.delegate respondsToSelector:@selector(webSocket:didReceiveBinary:)]) {
                    [self.delegate webSocket:self didReceiveBinary:completeData];
                }
            }
        }
    }

    BOOL wasClosed = _closed;
    [self close];
    if (!wasClosed && [self.delegate respondsToSelector:@selector(webSocket:didCloseWithError:)]) {
        [self.delegate webSocket:self didCloseWithError:closeErr];
    }
}

- (void)close {
    _closed = YES;
    _connected = NO;
    [_stream close];
    _stream = nil;
}

@end
