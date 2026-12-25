#import <Foundation/Foundation.h>

@interface KMVault : NSObject

+ (instancetype)sharedVault;

- (NSString *)readApiKeyForServer:(NSString *)serverId;
- (void)writeApiKey:(NSString *)apiKey forServer:(NSString *)serverId;

- (NSString *)readSessionTokenForServer:(NSString *)serverId;
- (void)writeSessionToken:(NSString *)token forServer:(NSString *)serverId;

- (void)deleteAllForServer:(NSString *)serverId;

@end
