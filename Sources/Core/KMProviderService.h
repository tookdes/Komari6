#import <Foundation/Foundation.h>
#import "KMKomariModels.h"

typedef NS_ENUM(NSInteger, KMProviderMatchSource) {
    KMProviderMatchSourceMetadata = 0,
    KMProviderMatchSourceAsn,
    KMProviderMatchSourceOrg,
    KMProviderMatchSourceFallbackOrg
};

@interface KMProviderMatch : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) KMProviderMatchSource source;
@property (nonatomic, copy) NSString *matched;
- (NSString *)sourceLabel;
@end

@interface KMProviderResolveResult : NSObject
@property (nonatomic, copy) NSString *primaryName;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, strong) KMProviderMatch *seller;
@property (nonatomic, strong) KMProviderMatch *network;
@end

@interface KMIpGeoInfo : NSObject
@property (nonatomic, copy) NSString *city;
@property (nonatomic, copy) NSString *countryCode;
@property (nonatomic, copy) NSString *org;
@property (nonatomic, copy) NSString *asn;
@property (nonatomic, strong) NSNumber *lat;
@property (nonatomic, strong) NSNumber *lng;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, copy) NSString *queriedIp;
@property (nonatomic, assign) BOOL fromCache;
@property (nonatomic, readonly) BOOL hasUsefulInfo;
- (NSDictionary *)toJSON;
+ (instancetype)fromJSON:(NSDictionary *)json;
@end

@interface KMNodeProviderMetadata : NSObject
@property (nonatomic, strong) KMIpGeoInfo *geo;
@property (nonatomic, strong) KMProviderResolveResult *provider;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL geoEnabled;
@property (nonatomic, assign) BOOL hasPublicIp;
@property (nonatomic, copy) NSString *regionFallback;
@property (nonatomic, readonly) NSString *cityOrRegion;
@property (nonatomic, readonly) NSString *displayLine;
@property (nonatomic, readonly) BOOL hasAnyInfo;
@end

@interface KMProviderService : NSObject

+ (instancetype)sharedService;
+ (BOOL)isPublicIp:(NSString *)rawIp;
+ (NSArray *)publicIpsOfNode:(KMNodeInfo *)node;

- (KMNodeProviderMetadata *)buildInstantMetadataForNode:(KMNodeInfo *)node allowGeoLookup:(BOOL)allowGeoLookup;
- (void)resolveNode:(KMNodeInfo *)node
     allowGeoLookup:(BOOL)allowGeoLookup
       forceRefresh:(BOOL)forceRefresh
         completion:(void (^)(KMNodeProviderMetadata *meta))completion;
- (NSInteger)clearCache;

@end
