#import "KMVault.h"
#import "KMCompat.h"
#import <Security/Security.h>
#include <sys/stat.h>

static NSString *const kKMVaultService = @"com.komari.monitor6.vault";

@implementation KMVault

+ (instancetype)sharedVault {
    static KMVault *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[KMVault alloc] init];
    });
    return inst;
}

- (NSString *)fallbackPath {
    return [KMAppSupportDir() stringByAppendingPathComponent:@".vault.plist"];
}

- (NSMutableDictionary *)loadFallbackDict {
    NSData *raw = [NSData dataWithContentsOfFile:[self fallbackPath]];
    if (!raw) return [NSMutableDictionary dictionary];
    id obj = [NSPropertyListSerialization propertyListWithData:raw
                                                       options:NSPropertyListMutableContainersAndLeaves
                                                        format:NULL
                                                         error:NULL];
    return [obj isKindOfClass:[NSMutableDictionary class]] ? obj : [NSMutableDictionary dictionary];
}

- (void)saveFallbackDict:(NSDictionary *)dict {
    NSString *path = [self fallbackPath];
    NSData *raw = [NSPropertyListSerialization dataWithPropertyList:dict
                                                             format:NSPropertyListBinaryFormat_v1_0
                                                            options:0
                                                              error:NULL];
    if (raw && [raw writeToFile:path atomically:YES]) {
        chmod([path fileSystemRepresentation], 0600);
    }
}

- (NSString *)readStringForAccount:(NSString *)account {
    if (account.length == 0) return nil;

    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKMVaultService,
        (__bridge id)kSecAttrAccount: account,
        (__bridge id)kSecReturnData: (id)kCFBooleanTrue,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne
    };
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status == errSecSuccess && result != NULL) {
        NSData *data = CFBridgingRelease(result);
        if ([data isKindOfClass:[NSData class]]) {
            NSString *s = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if (KMTrim(s).length > 0) return KMTrim(s);
        }
    }

    @synchronized(self) {
        NSDictionary *dict = [self loadFallbackDict];
        id val = dict[account];
        if ([val isKindOfClass:[NSData class]]) {
            NSString *s = [[NSString alloc] initWithData:(NSData *)val encoding:NSUTF8StringEncoding];
            return KMTrim(s).length > 0 ? KMTrim(s) : nil;
        }
    }
    return nil;
}

- (void)writeString:(NSString *)value forAccount:(NSString *)account {
    if (account.length == 0) return;
    NSString *trimmed = KMTrim(value);
    if (trimmed.length == 0) {
        [self deleteAccount:account];
        return;
    }
    NSData *data = [trimmed dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) return;

    NSDictionary *baseQuery = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKMVaultService,
        (__bridge id)kSecAttrAccount: account
    };
    SecItemDelete((__bridge CFDictionaryRef)baseQuery);

    NSMutableDictionary *addQuery = [baseQuery mutableCopy];
    addQuery[(__bridge id)kSecValueData] = data;
    addQuery[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    SecItemAdd((__bridge CFDictionaryRef)addQuery, NULL);

    // Always mirror into 0600 sandbox fallback per AGENTS-iOS-SKILL Q11
    @synchronized(self) {
        NSMutableDictionary *dict = [self loadFallbackDict];
        dict[account] = data;
        [self saveFallbackDict:dict];
    }
}

- (void)deleteAccount:(NSString *)account {
    if (account.length == 0) return;
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKMVaultService,
        (__bridge id)kSecAttrAccount: account
    };
    SecItemDelete((__bridge CFDictionaryRef)query);

    @synchronized(self) {
        NSMutableDictionary *dict = [self loadFallbackDict];
        [dict removeObjectForKey:account];
        [self saveFallbackDict:dict];
    }
}

- (NSString *)readApiKeyForServer:(NSString *)serverId {
    return [self readStringForAccount:[NSString stringWithFormat:@"komari_api_key_%@", serverId ?: @""]];
}

- (void)writeApiKey:(NSString *)apiKey forServer:(NSString *)serverId {
    [self writeString:apiKey forAccount:[NSString stringWithFormat:@"komari_api_key_%@", serverId ?: @""]];
}

- (NSString *)readSessionTokenForServer:(NSString *)serverId {
    return [self readStringForAccount:[NSString stringWithFormat:@"komari_session_%@", serverId ?: @""]];
}

- (void)writeSessionToken:(NSString *)token forServer:(NSString *)serverId {
    [self writeString:token forAccount:[NSString stringWithFormat:@"komari_session_%@", serverId ?: @""]];
}

- (void)deleteAllForServer:(NSString *)serverId {
    if (serverId.length == 0) return;
    [self deleteAccount:[NSString stringWithFormat:@"komari_api_key_%@", serverId]];
    [self deleteAccount:[NSString stringWithFormat:@"komari_session_%@", serverId]];
}

@end
