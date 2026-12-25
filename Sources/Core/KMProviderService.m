#import "KMProviderService.h"
#import "KMCompat.h"
#import "KMFormatters.h"
#import "KMSnapshotCache.h"
#import "KMTlsTransport.h"
#include <arpa/inet.h>
#include <string.h>

@implementation KMProviderMatch
- (NSString *)sourceLabel {
    switch (self.source) {
        case KMProviderMatchSourceMetadata: return @"节点名称 / 备注 / 标签";
        case KMProviderMatchSourceAsn: return @"ASN 映射";
        case KMProviderMatchSourceOrg: return @"IP 组织名";
        case KMProviderMatchSourceFallbackOrg:
        default: return @"原始组织名";
    }
}
@end

@implementation KMProviderResolveResult
@end

@implementation KMIpGeoInfo
- (BOOL)hasUsefulInfo {
    return self.city.length > 0 || self.org.length > 0 || self.asn.length > 0;
}

- (NSDictionary *)toJSON {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (self.city.length > 0) d[@"city"] = self.city;
    if (self.countryCode.length > 0) d[@"countryCode"] = self.countryCode;
    if (self.org.length > 0) d[@"org"] = self.org;
    if (self.asn.length > 0) d[@"asn"] = self.asn;
    if (self.lat) d[@"lat"] = self.lat;
    if (self.lng) d[@"lng"] = self.lng;
    if (self.source.length > 0) d[@"source"] = self.source;
    if (self.queriedIp.length > 0) d[@"queriedIp"] = self.queriedIp;
    return d;
}

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMIpGeoInfo *g = [[KMIpGeoInfo alloc] init];
    g.city = KMSafeString(d[@"city"]);
    g.countryCode = KMSafeString(d[@"countryCode"]);
    g.org = KMSafeString(d[@"org"]);
    g.asn = KMSafeString(d[@"asn"]);
    if ([d[@"lat"] isKindOfClass:[NSNumber class]]) g.lat = d[@"lat"];
    if ([d[@"lng"] isKindOfClass:[NSNumber class]]) g.lng = d[@"lng"];
    g.source = KMSafeString(d[@"source"]);
    g.queriedIp = KMSafeString(d[@"queriedIp"]);
    g.fromCache = YES;
    return g;
}
@end

@implementation KMNodeProviderMetadata
- (NSString *)cityOrRegion {
    NSString *c = KMTrim(self.geo.city);
    return c.length > 0 ? c : (self.regionFallback ?: @"");
}

- (NSString *)displayLine {
    NSMutableArray *parts = [NSMutableArray array];
    NSString *city = [self cityOrRegion];
    if (city.length > 0) [parts addObject:city];
    if (self.provider && self.provider.displayName.length > 0) [parts addObject:self.provider.displayName];
    if (self.geo && self.geo.asn.length > 0) [parts addObject:self.geo.asn];
    if (parts.count == 0) return self.loading ? @"查询中…" : @"";
    return [parts componentsJoinedByString:@" · "];
}

- (BOOL)hasAnyInfo {
    return [self displayLine].length > 0 || self.hasPublicIp || self.provider != nil || self.geo != nil;
}
@end

static NSString *KMPickNonEmptyString(NSArray *candidates) {
    for (id v in candidates) {
        NSString *s = KMSafeString(v);
        NSString *t = KMTrim(s);
        if (t.length > 0) return t;
    }
    return nil;
}

static NSString *KMFormatAsn(id value) {
    if ([value isKindOfClass:[NSNumber class]]) {
        long long v = [(NSNumber *)value longLongValue];
        if (v > 0) return [NSString stringWithFormat:@"AS%lld", v];
    }
    NSString *s = KMTrim(KMSafeString(value));
    if (s.length == 0) return nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"\\d+" options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
    if (!m) return nil;
    return [@"AS" stringByAppendingString:[s substringWithRange:m.range]];
}

static BOOL KMIsPublicIpv4Bytes(uint8_t a, uint8_t b, uint8_t c) {
    return !(a == 0 || a == 10 || a == 127 || a >= 224 ||
             (a == 100 && b >= 64 && b <= 127) ||
             (a == 169 && b == 254) ||
             (a == 172 && b >= 16 && b <= 31) ||
             (a == 192 && ((b == 0 && (c == 0 || c == 2)) || (b == 88 && c == 99) || b == 168)) ||
             (a == 198 && (b == 18 || b == 19 || (b == 51 && c == 100))) ||
             (a == 203 && b == 0 && c == 113));
}

static NSString *KMCleanProviderOrg(NSString *org) {
    if (!org) return @"";
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^AS\\d+\\s*" options:NSRegularExpressionCaseInsensitive error:nil];
    return KMTrim([re stringByReplacingMatchesInString:org options:0 range:NSMakeRange(0, org.length) withTemplate:@""]);
}

static NSString *KMRegionEnglishName(NSString *rawRegion) {
    NSString *code = [KMFormatters normalizeRegionCode:rawRegion];
    if (code.length == 0 || [code isEqualToString:@"OTHER"]) return @"";
    static NSDictionary *map = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"US": @"United States", @"HK": @"Hong Kong", @"JP": @"Japan", @"SG": @"Singapore",
            @"DE": @"Germany", @"MY": @"Malaysia", @"CN": @"China", @"TW": @"Taiwan",
            @"KR": @"South Korea", @"GB": @"United Kingdom", @"FR": @"France", @"NL": @"Netherlands",
            @"CA": @"Canada", @"AU": @"Australia", @"RU": @"Russia", @"IN": @"India",
            @"TH": @"Thailand", @"VN": @"Vietnam", @"PH": @"Philippines", @"ID": @"Indonesia",
            @"TR": @"Turkey", @"IT": @"Italy", @"ES": @"Spain", @"PL": @"Poland",
            @"SE": @"Sweden", @"NO": @"Norway", @"FI": @"Finland", @"CH": @"Switzerland",
            @"AT": @"Austria", @"BE": @"Belgium", @"IE": @"Ireland", @"LU": @"Luxembourg",
            @"CZ": @"Czechia", @"RO": @"Romania", @"BG": @"Bulgaria", @"UA": @"Ukraine",
            @"BR": @"Brazil", @"AE": @"United Arab Emirates", @"IL": @"Israel", @"NZ": @"New Zealand",
            @"MO": @"Macao", @"PT": @"Portugal", @"DK": @"Denmark", @"IS": @"Iceland"
        };
    });
    return map[code] ?: code;
}

static void KMNormalizeProviderText(NSString *value, NSString **outSpaced, NSString **outCompact) {
    NSString *s = KMCleanProviderOrg(value).lowercaseString;
    NSRegularExpression *reNonAlnum = [NSRegularExpression regularExpressionWithPattern:@"[^a-z0-9\\u4e00-\\u9fff]+" options:0 error:nil];
    s = [reNonAlnum stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    NSRegularExpression *reSuffix = [NSRegularExpression regularExpressionWithPattern:@"\\b(?:llc|ltd|limited|inc|incorporated|gmbh|sas|bv|bhd|co|corp|corporation|company|pte|plc|sa|srl|sro|oy|ab|ag|kg)\\b" options:0 error:nil];
    s = [reSuffix stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    NSRegularExpression *reSpaces = [NSRegularExpression regularExpressionWithPattern:@"\\s+" options:0 error:nil];
    s = KMTrim([reSpaces stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "]);
    if (outSpaced) *outSpaced = s;
    if (outCompact) *outCompact = [s stringByReplacingOccurrencesOfString:@" " withString:@""];
}

static BOOL KMMatchesKeyword(NSString *rawLower, NSString *spaced, NSString *compact, NSString *keyword) {
    NSString *kwLower = [keyword lowercaseString];
    if (KMStringContains(kwLower, @".")) {
        NSString *esc = [NSRegularExpression escapedPatternForString:kwLower];
        NSString *pat = [NSString stringWithFormat:@"(?:^|[^a-z0-9])%@(?:[^a-z0-9]|$)", esc];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:0 error:nil];
        return [re firstMatchInString:rawLower options:0 range:NSMakeRange(0, rawLower.length)] != nil;
    }
    NSString *kwSpaced = nil, *kwCompact = nil;
    KMNormalizeProviderText(keyword, &kwSpaced, &kwCompact);
    if (kwSpaced.length == 0) return NO;
    NSRegularExpression *asciiRe = [NSRegularExpression regularExpressionWithPattern:@"^[a-z0-9]+$" options:0 error:nil];
    BOOL isShortAscii = kwSpaced.length <= 4 && [asciiRe firstMatchInString:kwSpaced options:0 range:NSMakeRange(0, kwSpaced.length)] != nil;
    if (isShortAscii) {
        NSString *esc = [NSRegularExpression escapedPatternForString:kwSpaced];
        NSRegularExpression *wb = [NSRegularExpression regularExpressionWithPattern:[NSString stringWithFormat:@"\\b%@\\b", esc] options:0 error:nil];
        return [wb firstMatchInString:spaced options:0 range:NSMakeRange(0, spaced.length)] != nil;
    }
    return KMStringContains(spaced, kwSpaced) || (kwCompact.length > 0 && KMStringContains(compact, kwCompact));
}

static KMProviderMatch *KMDetectProviderInText(NSString *raw, KMProviderMatchSource source) {
    if (KMTrim(raw).length == 0) return nil;
    NSString *rawLower = [raw lowercaseString];
    NSString *spaced = nil, *compact = nil;
    KMNormalizeProviderText(raw, &spaced, &compact);
    if (spaced.length == 0) return nil;

    static NSArray *db = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        db = @[
            @[@"Vultr", @[@"vultr", @"choopa", @"constant"]],
            @[@"Akamai (Linode)", @[@"linode", @"akamai"]],
            @[@"DigitalOcean", @[@"digitalocean", @"digital ocean"]],
            @[@"Amazon AWS", @[@"amazon web services", @"amazon", @"aws"]],
            @[@"Google Cloud", @[@"google cloud", @"google", @"gcp"]],
            @[@"Microsoft Azure", @[@"microsoft", @"azure"]],
            @[@"Cloudflare", @[@"cloudflare"]],
            @[@"Hetzner", @[@"hetzner"]],
            @[@"OVHcloud", @[@"ovhcloud", @"ovh"]],
            @[@"Contabo", @[@"contabo"]],
            @[@"Oracle Cloud", @[@"oracle"]],
            @[@"IBM Cloud", @[@"softlayer", @"ibm"]],
            @[@"Scaleway", @[@"scaleway", @"iliad", @"online sas"]],
            @[@"腾讯云", @[@"tencent", @"qcloud", @"腾讯云"]],
            @[@"阿里云", @[@"alibaba", @"aliyun", @"阿里云"]],
            @[@"华为云", @[@"huawei", @"华为云"]],
            @[@"China Mobile (CMI)", @[@"china mobile", @"cmi"]],
            @[@"China Unicom", @[@"china unicom", @"unicom", @"cuii"]],
            @[@"China Telecom", @[@"china telecom", @"chinanet", @"ctg"]],
            @[@"RackNerd", @[@"racknerd", @"rack nerd"]],
            @[@"GreenCloudVPS", @[@"greencloudvps", @"greencloud", @"green cloud"]],
            @[@"HostHatch", @[@"hosthatch", @"host hatch"]],
            @[@"HostDare", @[@"hostdare", @"host dare"]],
            @[@"VirMach", @[@"virmach", @"vir mach"]],
            @[@"Servarica", @[@"servarica"]],
            @[@"ByteVirt", @[@"bytevirt", @"byte virt"]],
            @[@"SpartanHost", @[@"spartanhost", @"spartan host"]],
            @[@"LightNode", @[@"lightnode", @"light node"]],
            @[@"Netcup", @[@"netcup"]],
            @[@"Time4VPS", @[@"time4vps", @"time 4 vps"]],
            @[@"Aeza", @[@"aeza"]],
            @[@"PQ.Hosting", @[@"pq.hosting", @"pqhosting", @"pq hosting"]],
            @[@"V.PS (xTom)", @[@"xtom", @"x tom", @"v.ps", @"vps.hosting"]],
            @[@"DMIT", @[@"dmit"]],
            @[@"Akile", @[@"akile"]],
            @[@"Misaka", @[@"misaka"]],
            @[@"Cloudie", @[@"cloudie"]],
            @[@"GigsGigsCloud", @[@"gigsgigscloud", @"gigsgigs", @"gigs gigs cloud"]],
            @[@"Evolution Host", @[@"evolution host", @"evolutionhost"]],
            @[@"NexusBytes", @[@"nexusbytes", @"nexus bytes"]],
            @[@"HostSlick", @[@"hostslick", @"host slick"]],
            @[@"BuyVM", @[@"frantech", @"buyvm", @"buy vm"]],
            @[@"BandwagonHost", @[@"bandwagonhost", @"bandwagon host", @"it7"]],
            @[@"ColoCrossing", @[@"colocrossing", @"colo crossing"]],
            @[@"Path.net", @[@"path.net", @"pathnet"]],
            @[@"Alice Networks", @[@"alice networks", @"alice"]],
            @[@"Psychz Networks", @[@"psychz"]],
            @[@"M247", @[@"m247"]],
            @[@"Zenlayer", @[@"zenlayer"]],
            @[@"Leaseweb", @[@"leaseweb"]],
            @[@"Gcore", @[@"g-core", @"gcore"]],
            @[@"Kamatera", @[@"kamatera"]],
            @[@"Clouvider", @[@"clouvider"]],
            @[@"InterServer", @[@"interserver", @"inter server"]],
            @[@"CloudCone", @[@"cloudcone", @"cloud cone"]],
            @[@"Crunchbits", @[@"crunchbits", @"crunch bits"]],
            @[@"AlphaVPS", @[@"alphavps", @"alpha vps"]],
            @[@"WebHorizon", @[@"webhorizon", @"web horizon"]],
            @[@"TerraHost", @[@"terrahost", @"terra host"]],
            @[@"Advin Servers", @[@"advin servers", @"advin"]],
            @[@"DataPacket", @[@"datapacket", @"data packet"]],
            @[@"Hivelocity", @[@"hivelocity", @"hive velocity"]],
            @[@"WorldStream", @[@"worldstream", @"world stream"]],
            @[@"HostPapa", @[@"hostpapa"]],
            @[@"Hytron", @[@"hytron", @"hinet"]],
            @[@"Hurricane Electric", @[@"hurricane electric", @"he.net"]]
        ];
    });
    for (NSArray *entry in db) {
        NSString *name = entry[0];
        for (NSString *kw in entry[1]) {
            if (KMMatchesKeyword(rawLower, spaced, compact, kw)) {
                KMProviderMatch *m = [[KMProviderMatch alloc] init];
                m.name = name;
                m.source = source;
                m.matched = kw;
                return m;
            }
        }
    }
    return nil;
}

static KMProviderMatch *KMDetectProviderByAsn(NSString *asn) {
    NSString *key = KMFormatAsn(asn);
    if (!key) return nil;
    static NSDictionary *asnDb = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        asnDb = @{
            @"AS36352": @"ColoCrossing", @"AS53667": @"FranTech (BuyVM)",
            @"AS20473": @"Vultr (Choopa)", @"AS14061": @"DigitalOcean",
            @"AS24940": @"Hetzner", @"AS16276": @"OVHcloud",
            @"AS63949": @"Akamai (Linode)", @"AS13335": @"Cloudflare",
            @"AS51167": @"Contabo", @"AS9009": @"M247",
            @"AS8100": @"ColoCrossing", @"AS35916": @"Multacom",
            @"AS60068": @"Datacamp", @"AS62240": @"Clouvider",
            @"AS47890": @"UNMANAGED LTD", @"AS212027": @"YxVM"
        };
    });
    NSString *mapped = asnDb[key];
    if (!mapped) return nil;
    KMProviderMatch *m = [[KMProviderMatch alloc] init];
    m.name = mapped;
    m.source = KMProviderMatchSourceAsn;
    m.matched = key;
    return m;
}

@interface KMProviderService () {
    NSMutableDictionary *_memoryCache;
    NSMutableDictionary *_inflightBlocks;
    NSMutableDictionary *_backoffs; // id -> @{failures, until}
    dispatch_queue_t _geoQueue;
}
@end

@implementation KMProviderService

+ (instancetype)sharedService {
    static KMProviderService *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[KMProviderService alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _memoryCache = [NSMutableDictionary dictionary];
        _inflightBlocks = [NSMutableDictionary dictionary];
        _backoffs = [NSMutableDictionary dictionary];
        _geoQueue = dispatch_queue_create("com.komari.monitor6.geo", DISPATCH_QUEUE_CONCURRENT);
    }
    return self;
}

+ (BOOL)isPublicIp:(NSString *)rawIp {
    NSString *ip = KMTrim(rawIp);
    if (ip.length == 0 || KMStringContains(ip, @"*")) return NO;
    const char *cs = [ip UTF8String];
    if (!cs) return NO;

    struct in_addr v4;
    if (inet_pton(AF_INET, cs, &v4) == 1) {
        uint32_t addr = ntohl(v4.s_addr);
        uint8_t a = (uint8_t)(addr >> 24);
        uint8_t b = (uint8_t)((addr >> 16) & 0xFF);
        uint8_t c = (uint8_t)((addr >> 8) & 0xFF);
        return KMIsPublicIpv4Bytes(a, b, c);
    }

    NSString *lit = ([ip hasPrefix:@"["] && [ip hasSuffix:@"]"] && ip.length > 2)
        ? [ip substringWithRange:NSMakeRange(1, ip.length - 2)] : ip;
    struct in6_addr v6;
    if (inet_pton(AF_INET6, [lit UTF8String], &v6) != 1) return NO;
    const uint8_t *bytes = v6.s6_addr;
    BOOL isV4Mapped = YES;
    for (int i = 0; i < 10; i++) {
        if (bytes[i] != 0) { isV4Mapped = NO; break; }
    }
    if (isV4Mapped && bytes[10] == 0xFF && bytes[11] == 0xFF) {
        return KMIsPublicIpv4Bytes(bytes[12], bytes[13], bytes[14]);
    }
    uint16_t first = ((uint16_t)bytes[0] << 8) | bytes[1];
    uint16_t second = ((uint16_t)bytes[2] << 8) | bytes[3];
    return (first & 0xE000) == 0x2000 &&
           !(first == 0x2001 && (second < 0x0200 || second == 0x0DB8)) &&
           first != 0x2002 &&
           !(first == 0x3FFF && second < 0x1000);
}

+ (NSArray *)publicIpsOfNode:(KMNodeInfo *)node {
    NSMutableArray *ips = [NSMutableArray array];
    for (NSString *raw in @[node.ipv4 ?: @"", node.ipv6 ?: @""]) {
        NSString *t = KMTrim(raw);
        if ([self isPublicIp:t]) [ips addObject:t];
    }
    return ips;
}

- (NSString *)metadataTextOfNode:(KMNodeInfo *)node {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *s in @[node.name ?: @"", node.publicRemark ?: @"", node.remark ?: @"", node.tags ?: @"", node.group ?: @""]) {
        if (KMTrim(s).length > 0) [parts addObject:s];
    }
    return [parts componentsJoinedByString:@" "];
}

- (KMProviderResolveResult *)resolveProviderWithMetadata:(NSString *)metadata org:(NSString *)org asn:(NSString *)asn {
    KMProviderMatch *seller = metadata.length > 0 ? KMDetectProviderInText(metadata, KMProviderMatchSourceMetadata) : nil;
    KMProviderMatch *byAsn = KMDetectProviderByAsn(asn);
    KMProviderMatch *byOrg = org.length > 0 ? KMDetectProviderInText(org, KMProviderMatchSourceOrg) : nil;
    NSString *cleanedOrg = KMCleanProviderOrg(org);
    KMProviderMatch *fallbackOrg = nil;
    if (cleanedOrg.length > 0) {
        fallbackOrg = [[KMProviderMatch alloc] init];
        fallbackOrg.name = cleanedOrg;
        fallbackOrg.source = KMProviderMatchSourceFallbackOrg;
    }
    KMProviderMatch *network = byAsn ?: byOrg ?: fallbackOrg;
    KMProviderMatch *primary = seller ?: network;
    if (!primary) return nil;

    NSString *cSeller = nil, *cNet = nil;
    KMNormalizeProviderText(seller.name ?: @"", NULL, &cSeller);
    KMNormalizeProviderText(network.name ?: @"", NULL, &cNet);
    BOOL showBoth = seller && network && ![cSeller isEqualToString:cNet];

    KMProviderResolveResult *res = [[KMProviderResolveResult alloc] init];
    res.primaryName = primary.name;
    res.displayName = showBoth ? [NSString stringWithFormat:@"%@ / %@", seller.name, network.name] : primary.name;
    res.seller = seller;
    res.network = network;
    return res;
}

- (KMIpGeoInfo *)readCachedIp:(NSString *)ip outIsNegative:(BOOL *)outNegative {
    @synchronized(self) {
        KMIpGeoInfo *mem = _memoryCache[ip];
        if (mem) {
            if (outNegative) *outNegative = NO;
            return mem;
        }
    }
    NSDictionary *raw = [[KMSnapshotCache sharedCache] loadIpGeoForIp:ip];
    if (!raw || KMSafeInt(raw[@"v"], 0) != 1) return nil;
    double at = KMSafeDouble(raw[@"at"], 0.0);
    double age = [[NSDate date] timeIntervalSince1970] - at;
    BOOL neg = KMSafeBool(raw[@"neg"], NO);
    NSTimeInterval ttl = neg ? 600.0 : (30.0 * 86400.0);
    if (age < 0 || age > ttl) return nil;
    if (neg) {
        if (outNegative) *outNegative = YES;
        return nil;
    }
    NSDictionary *geoDict = KMSafeDict(raw[@"geo"]);
    if (!geoDict) return nil;
    KMIpGeoInfo *g = [KMIpGeoInfo fromJSON:geoDict];
    if (!g.hasUsefulInfo) return nil;
    if (outNegative) *outNegative = NO;
    @synchronized(self) { _memoryCache[ip] = g; }
    return g;
}

- (void)writePositive:(KMIpGeoInfo *)geo forIp:(NSString *)ip {
    @synchronized(self) { _memoryCache[ip] = geo; }
    [[KMSnapshotCache sharedCache] saveIpGeo:@{
        @"v": @1,
        @"at": @([[NSDate date] timeIntervalSince1970]),
        @"neg": @NO,
        @"geo": [geo toJSON]
    } forIp:ip];
}

- (void)writeNegativeForIp:(NSString *)ip {
    [[KMSnapshotCache sharedCache] saveIpGeo:@{
        @"v": @1,
        @"at": @([[NSDate date] timeIntervalSince1970]),
        @"neg": @YES
    } forIp:ip];
}

- (KMNodeProviderMetadata *)buildMetadataForNode:(KMNodeInfo *)node geo:(KMIpGeoInfo *)geo loading:(BOOL)loading geoEnabled:(BOOL)geoEnabled hasPublicIp:(BOOL)hasPublicIp {
    KMNodeProviderMetadata *m = [[KMNodeProviderMetadata alloc] init];
    m.geo = geo;
    m.provider = [self resolveProviderWithMetadata:[self metadataTextOfNode:node] org:geo.org asn:geo.asn];
    m.loading = loading;
    m.geoEnabled = geoEnabled;
    m.hasPublicIp = hasPublicIp;
    m.regionFallback = KMRegionEnglishName(node.region);
    return m;
}

- (KMNodeProviderMetadata *)buildInstantMetadataForNode:(KMNodeInfo *)node allowGeoLookup:(BOOL)allowGeoLookup {
    NSArray *ips = [KMProviderService publicIpsOfNode:node];
    BOOL hasPublic = ips.count > 0;
    KMIpGeoInfo *cachedGeo = nil;
    BOOL needsFetch = NO;
    if (allowGeoLookup && hasPublic) {
        BOOL sawNeg = NO;
        for (NSString *ip in ips) {
            BOOL isNeg = NO;
            KMIpGeoInfo *hit = [self readCachedIp:ip outIsNegative:&isNeg];
            if (hit) { cachedGeo = hit; break; }
            if (isNeg) sawNeg = YES;
        }
        needsFetch = (cachedGeo == nil && !sawNeg);
    }
    return [self buildMetadataForNode:node geo:cachedGeo loading:needsFetch geoEnabled:allowGeoLookup hasPublicIp:hasPublic];
}

- (NSDictionary *)fetchJsonUrl:(NSString *)url {
    NSError *err = nil;
    KMHTTPResponse *resp = [KMTlsHTTPClient sendMethod:@"GET" url:url headers:@{@"Accept": @"application/json"} body:nil allowInsecure:NO timeout:5.5 error:&err];
    if (!resp || resp.statusCode < 200 || resp.statusCode >= 300) return nil;
    return KMSafeDict(KMDecodeJSONData(resp.body));
}

- (KMIpGeoInfo *)lookupFromSource:(NSString *)srcId ip:(NSString *)ip {
    NSString *enc = KMURLEncode(ip);
    if ([srcId isEqualToString:@"ip.sb"]) {
        NSDictionary *d = [self fetchJsonUrl:[NSString stringWithFormat:@"https://api.ip.sb/geoip/%@", enc]];
        if (!d) return nil;
        KMIpGeoInfo *g = [[KMIpGeoInfo alloc] init];
        g.city = KMPickNonEmptyString(@[d[@"city"] ?: @"", d[@"region"] ?: @"", d[@"country"] ?: @""]);
        g.countryCode = KMPickNonEmptyString(@[d[@"country_code"] ?: @""]);
        g.org = KMPickNonEmptyString(@[d[@"organization"] ?: @"", d[@"asn_organization"] ?: @"", d[@"isp"] ?: @""]);
        g.asn = KMFormatAsn(d[@"asn"]);
        if ([d[@"latitude"] isKindOfClass:[NSNumber class]]) g.lat = d[@"latitude"];
        if ([d[@"longitude"] isKindOfClass:[NSNumber class]]) g.lng = d[@"longitude"];
        g.source = @"ip.sb"; g.queriedIp = ip;
        return g;
    } else if ([srcId isEqualToString:@"ipinfo.io"]) {
        NSDictionary *d = [self fetchJsonUrl:[NSString stringWithFormat:@"https://ipinfo.io/%@/json", enc]];
        if (!d || KMSafeBool(d[@"bogon"], NO)) return nil;
        KMIpGeoInfo *g = [[KMIpGeoInfo alloc] init];
        g.city = KMPickNonEmptyString(@[d[@"city"] ?: @"", d[@"region"] ?: @""]);
        g.countryCode = KMPickNonEmptyString(@[d[@"country"] ?: @""]);
        g.org = KMPickNonEmptyString(@[d[@"org"] ?: @""]);
        if (g.org.length > 0) g.asn = KMFormatAsn(g.org);
        g.source = @"ipinfo.io"; g.queriedIp = ip;
        return g;
    } else if ([srcId isEqualToString:@"ipwho.is"]) {
        NSDictionary *d = [self fetchJsonUrl:[NSString stringWithFormat:@"https://ipwho.is/%@", enc]];
        if (!d || (d[@"success"] && !KMSafeBool(d[@"success"], YES))) return nil;
        NSDictionary *conn = KMSafeDict(d[@"connection"]) ?: @{};
        KMIpGeoInfo *g = [[KMIpGeoInfo alloc] init];
        g.city = KMPickNonEmptyString(@[d[@"city"] ?: @"", d[@"region"] ?: @"", d[@"country"] ?: @""]);
        g.countryCode = KMPickNonEmptyString(@[d[@"country_code"] ?: @""]);
        g.org = KMPickNonEmptyString(@[conn[@"org"] ?: @"", conn[@"isp"] ?: @""]);
        g.asn = KMFormatAsn(conn[@"asn"]);
        g.source = @"ipwho.is"; g.queriedIp = ip;
        return g;
    } else {
        NSDictionary *d = [self fetchJsonUrl:[NSString stringWithFormat:@"https://ipapi.co/%@/json/", enc]];
        if (!d || KMSafeBool(d[@"error"], NO)) return nil;
        KMIpGeoInfo *g = [[KMIpGeoInfo alloc] init];
        g.city = KMPickNonEmptyString(@[d[@"city"] ?: @"", d[@"region"] ?: @"", d[@"country_name"] ?: @""]);
        g.countryCode = KMPickNonEmptyString(@[d[@"country_code"] ?: @""]);
        g.org = KMPickNonEmptyString(@[d[@"org"] ?: @""]);
        g.asn = KMFormatAsn(d[@"asn"]);
        g.source = @"ipapi.co"; g.queriedIp = ip;
        return g;
    }
}

- (KMIpGeoInfo *)syncLookupIpGeo:(NSString *)ip forceRefresh:(BOOL)forceRefresh {
    if (![KMProviderService isPublicIp:ip]) return nil;
    if (!forceRefresh) {
        BOOL neg = NO;
        KMIpGeoInfo *hit = [self readCachedIp:ip outIsNegative:&neg];
        if (hit) return hit;
        if (neg) return nil;
    }
    NSArray *allSources = @[@"ip.sb", @"ipinfo.io", @"ipwho.is", @"ipapi.co"];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSMutableArray *ordered = [NSMutableArray array];
    @synchronized(self) {
        for (NSString *s in allSources) {
            NSDictionary *b = _backoffs[s];
            if (!b || KMSafeDouble(b[@"until"], 0.0) <= now) [ordered addObject:s];
        }
    }
    if (ordered.count == 0) [ordered addObjectsFromArray:allSources];

    for (NSString *src in ordered) {
        KMIpGeoInfo *g = [self lookupFromSource:src ip:ip];
        if (g && g.hasUsefulInfo) {
            @synchronized(self) { [_backoffs removeObjectForKey:src]; }
            [self writePositive:g forIp:ip];
            return g;
        }
        @synchronized(self) {
            NSDictionary *prev = _backoffs[src];
            NSInteger f = KMSafeInt(prev[@"failures"], 0) + 1;
            NSInteger exp = MIN(f - 1, 5);
            NSTimeInterval delay = MIN(60.0 * (1 << exp), 1800.0);
            _backoffs[src] = @{@"failures": @(f), @"until": @(now + delay)};
        }
    }
    [self writeNegativeForIp:ip];
    return nil;
}

- (void)resolveNode:(KMNodeInfo *)node allowGeoLookup:(BOOL)allowGeoLookup forceRefresh:(BOOL)forceRefresh completion:(void (^)(KMNodeProviderMetadata *))completion {
    NSArray *ips = [KMProviderService publicIpsOfNode:node];
    BOOL hasPublic = ips.count > 0;
    if (!allowGeoLookup || !hasPublic) {
        KMNodeProviderMetadata *m = [self buildMetadataForNode:node geo:nil loading:NO geoEnabled:allowGeoLookup hasPublicIp:hasPublic];
        if (completion) completion(m);
        return;
    }
    dispatch_async(_geoQueue, ^{
        KMIpGeoInfo *found = nil;
        for (NSString *ip in ips) {
            found = [self syncLookupIpGeo:ip forceRefresh:forceRefresh];
            if (found) break;
        }
        KMNodeProviderMetadata *meta = [self buildMetadataForNode:node geo:found loading:NO geoEnabled:allowGeoLookup hasPublicIp:hasPublic];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(meta);
        });
    });
}

- (NSInteger)clearCache {
    @synchronized(self) {
        [_memoryCache removeAllObjects];
        [_backoffs removeAllObjects];
    }
    return [[KMSnapshotCache sharedCache] clearIpGeoCache];
}

@end
