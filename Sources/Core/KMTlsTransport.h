#import <Foundation/Foundation.h>

@interface KMHTTPResponse : NSObject
@property (nonatomic, assign) NSInteger statusCode;
@property (nonatomic, strong) NSDictionary *headers;       // lowercase key -> value
@property (nonatomic, strong) NSArray *setCookieHeaders;   // raw Set-Cookie values
@property (nonatomic, strong) NSData *body;
@property (nonatomic, copy) NSString *finalURL;
@end

/// Low-level TCP / OpenSSL 1.1.1 (TLS 1.3 & TLS 1.2) stream with SNI, hostname verification,
/// Mozilla CA verification, and optional self-signed allowance.
@interface KMTlsStream : NSObject

@property (nonatomic, readonly) BOOL isConnected;
@property (nonatomic, readonly) BOOL usesTLS;

- (BOOL)connectToHost:(NSString *)host
                 port:(uint16_t)port
               useTLS:(BOOL)useTLS
        allowInsecure:(BOOL)allowInsecure
              timeout:(NSTimeInterval)timeout
                error:(NSError **)error;

- (NSInteger)writeBytes:(const void *)bytes length:(NSUInteger)length timeout:(NSTimeInterval)timeout error:(NSError **)error;
- (BOOL)writeAllData:(NSData *)data timeout:(NSTimeInterval)timeout error:(NSError **)error;
- (NSInteger)readBytes:(void *)buffer maxLength:(NSUInteger)maxLength timeout:(NSTimeInterval)timeout error:(NSError **)error;
- (BOOL)isSocketAlive;
- (void)close;

@end

/// Thread-safe HTTP/1.1 Keep-Alive client over KMTlsStream (supports TLS 1.3/1.2, chunked, gzip, redirects).
@interface KMTlsHTTPClient : NSObject

+ (KMHTTPResponse *)sendMethod:(NSString *)method
                           url:(NSString *)urlString
                       headers:(NSDictionary *)headers
                          body:(NSData *)body
                 allowInsecure:(BOOL)allowInsecure
                       timeout:(NSTimeInterval)timeout
                         error:(NSError **)error;

+ (void)invalidatePooledConnections;

@end

@class KMWebSocketClient;
@protocol KMWebSocketClientDelegate <NSObject>
@optional
- (void)webSocketDidOpen:(KMWebSocketClient *)client;
- (void)webSocket:(KMWebSocketClient *)client didReceiveText:(NSString *)text;
- (void)webSocket:(KMWebSocketClient *)client didReceiveBinary:(NSData *)data;
- (void)webSocket:(KMWebSocketClient *)client didCloseWithError:(NSError *)error;
@end

/// RFC 6455 WebSocket client over KMTlsStream (supports wss:// and ws:// with custom auth headers).
@interface KMWebSocketClient : NSObject

@property (nonatomic, weak) id<KMWebSocketClientDelegate> delegate;
@property (nonatomic, readonly) BOOL isConnected;

- (BOOL)connectToURL:(NSString *)urlString
             headers:(NSDictionary *)headers
       allowInsecure:(BOOL)allowInsecure
             timeout:(NSTimeInterval)timeout
               error:(NSError **)error;
- (BOOL)sendText:(NSString *)text;
- (BOOL)sendBinary:(NSData *)data;
- (void)close;

@end
