#import <Foundation/Foundation.h>
#import "KMRpcClient.h"

typedef NS_ENUM(NSInteger, KMActiveTransport) {
    KMActiveTransportIdle = 0,
    KMActiveTransportRpc2Polling,
    KMActiveTransportRpc2WebSocket,
    KMActiveTransportReconnecting
};

@interface KMRealtimeStream : NSObject

@property (nonatomic, assign) NSTimeInterval interval;
@property (nonatomic, copy) void (^onData)(NSDictionary *statuses);
@property (nonatomic, copy) void (^onError)(NSError *error);
@property (nonatomic, copy) void (^onTransportChanged)(KMActiveTransport transport);

- (instancetype)initWithClient:(KMRpcClient *)client interval:(NSTimeInterval)interval;

- (void)start;
- (void)updateInterval:(NSTimeInterval)interval;
- (void)pause;
- (void)resume;
- (void)stop;

@end
