#import "KMKomariModels.h"
#import "KMCompat.h"
#import "KMFormatters.h"
#include <math.h>

@implementation KMPublicSiteInfo

+ (instancetype)fromJSON:(NSDictionary *)json {
    KMPublicSiteInfo *p = [[KMPublicSiteInfo alloc] init];
    NSDictionary *d = KMSafeDict(json) ?: @{};
    p.sitename = KMSafeStringOrEmpty(d[@"sitename"]);
    if (p.sitename.length == 0) p.sitename = KMSafeStringOrEmpty(d[@"site_name"]);
    if (p.sitename.length == 0) p.sitename = @"Komari";
    p.siteDescription = KMSafeStringOrEmpty(d[@"description"]);
    p.privateSite = KMSafeBool(d[@"private_site"], NO);
    p.theme = KMSafeStringOrEmpty(d[@"theme"]);
    if (p.theme.length == 0) p.theme = @"default";
    p.oauthEnabled = KMSafeBool(d[@"oauth_enable"], NO) || KMSafeBool(d[@"oauth_enabled"], NO);
    p.disablePasswordLogin = KMSafeBool(d[@"disable_password_login"], NO);
    return p;
}

- (NSDictionary *)toJSON {
    return @{
        @"sitename": self.sitename ?: @"Komari",
        @"description": self.siteDescription ?: @"",
        @"private_site": @(self.privateSite),
        @"theme": self.theme ?: @"default",
        @"oauth_enable": @(self.oauthEnabled),
        @"disable_password_login": @(self.disablePasswordLogin)
    };
}

@end

@implementation KMUserMe

+ (instancetype)guestUser {
    KMUserMe *m = [[KMUserMe alloc] init];
    m.username = @"Guest";
    m.loggedIn = NO;
    m.uuid = @"";
    m.ssoType = @"";
    m.ssoId = @"";
    return m;
}

+ (instancetype)fromJSON:(NSDictionary *)json {
    KMUserMe *m = [[KMUserMe alloc] init];
    NSDictionary *d = KMSafeDict(json) ?: @{};
    m.loggedIn = KMSafeBool(d[@"logged_in"], NO);
    NSString *uname = KMTrim(KMSafeStringOrEmpty(d[@"username"]));
    m.username = uname.length > 0 ? uname : (m.loggedIn ? @"Admin" : @"Guest");
    m.uuid = KMSafeStringOrEmpty(d[@"uuid"]);
    m.twoFaEnabled = KMSafeBool(d[@"2fa_enabled"], NO);
    m.ssoType = KMSafeStringOrEmpty(d[@"sso_type"]);
    m.ssoId = KMSafeStringOrEmpty(d[@"sso_id"]);
    return m;
}

- (BOOL)isAdmin {
    return self.loggedIn && ![self.ssoType isEqualToString:@"client"];
}

- (BOOL)isApiKey {
    return self.loggedIn && [self.username isEqualToString:@"api_key"];
}

@end

@implementation KMServerVersion

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json);
    if (!d) return nil;
    KMServerVersion *v = [[KMServerVersion alloc] init];
    v.version = KMSafeStringOrEmpty(d[@"version"]);
    v.gitHash = KMSafeStringOrEmpty(d[@"hash"]);
    return v;
}

@end

@implementation KMNodeInfo

- (NSString *)regionCode {
    return [KMFormatters normalizeRegionCode:self.region];
}

- (NSArray *)tagList {
    if (self.tags.length == 0) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *part in [self.tags componentsSeparatedByString:@";"]) {
        NSString *t = KMTrim(part);
        if (t.length > 0) [out addObject:t];
    }
    return out;
}

- (double)monthlyCost {
    if (self.price <= 0) return 0;
    if (self.billingCycle <= 0) return self.price;
    return self.price * (30.0 / (double)self.billingCycle);
}

+ (instancetype)fromJSON:(NSDictionary *)json fallbackUuid:(NSString *)fallbackUuid {
    KMNodeInfo *n = [[KMNodeInfo alloc] init];
    NSDictionary *d = KMSafeDict(json) ?: @{};
    NSString *uid = KMSafeStringOrEmpty(d[@"uuid"]);
    if (uid.length == 0) uid = fallbackUuid ?: @"";
    n.uuid = uid;
    n.name = KMSafeStringOrEmpty(d[@"name"]);
    if (n.name.length == 0) n.name = uid;
    n.cpuName = KMSafeStringOrEmpty(d[@"cpu_name"]);
    n.virtualization = KMSafeStringOrEmpty(d[@"virtualization"]);
    n.arch = KMSafeStringOrEmpty(d[@"arch"]);
    n.cpuCores = KMSafeInt(d[@"cpu_cores"], 0);
    n.cpuPhysicalCores = KMSafeInt(d[@"cpu_physical_cores"], 0);
    n.os = KMSafeStringOrEmpty(d[@"os"]);
    n.kernelVersion = KMSafeStringOrEmpty(d[@"kernel_version"]);
    n.gpuName = KMSafeStringOrEmpty(d[@"gpu_name"]);
    n.ipv4 = KMSafeStringOrEmpty(d[@"ipv4"]);
    n.ipv6 = KMSafeStringOrEmpty(d[@"ipv6"]);
    n.region = KMSafeStringOrEmpty(d[@"region"]);
    n.remark = KMSafeStringOrEmpty(d[@"remark"]);
    n.publicRemark = KMSafeStringOrEmpty(d[@"public_remark"]);
    n.memTotal = KMSafeInt64(d[@"mem_total"], 0);
    n.swapTotal = KMSafeInt64(d[@"swap_total"], 0);
    n.diskTotal = KMSafeInt64(d[@"disk_total"], 0);
    n.version = KMSafeStringOrEmpty(d[@"version"]);
    n.weight = KMSafeInt(d[@"weight"], 0);
    n.price = KMSafeDouble(d[@"price"], 0.0);
    n.billingCycle = KMSafeInt(d[@"billing_cycle"], 0);
    n.autoRenewal = KMSafeBool(d[@"auto_renewal"], NO);
    n.currency = KMSafeStringOrEmpty(d[@"currency"]);
    if (n.currency.length == 0) n.currency = @"$";
    n.expiredAt = KMParseDateTimestamp(d[@"expired_at"]);
    n.group = KMSafeStringOrEmpty(d[@"group"]);
    n.tags = KMSafeStringOrEmpty(d[@"tags"]);
    n.hidden = KMSafeBool(d[@"hidden"], NO);
    n.trafficLimit = KMSafeInt64(d[@"traffic_limit"], 0);
    n.trafficLimitType = KMSafeStringOrEmpty(d[@"traffic_limit_type"]);
    if (n.trafficLimitType.length == 0) n.trafficLimitType = @"max";
    n.token = KMSafeStringOrEmpty(d[@"token"]);
    return n;
}

- (NSDictionary *)toJSON {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"uuid"] = self.uuid ?: @"";
    d[@"name"] = self.name ?: @"";
    d[@"cpu_name"] = self.cpuName ?: @"";
    d[@"virtualization"] = self.virtualization ?: @"";
    d[@"arch"] = self.arch ?: @"";
    d[@"cpu_cores"] = @(self.cpuCores);
    d[@"cpu_physical_cores"] = @(self.cpuPhysicalCores);
    d[@"os"] = self.os ?: @"";
    d[@"kernel_version"] = self.kernelVersion ?: @"";
    d[@"gpu_name"] = self.gpuName ?: @"";
    if (self.ipv4.length > 0) d[@"ipv4"] = self.ipv4;
    if (self.ipv6.length > 0) d[@"ipv6"] = self.ipv6;
    d[@"region"] = self.region ?: @"";
    if (self.remark.length > 0) d[@"remark"] = self.remark;
    if (self.publicRemark.length > 0) d[@"public_remark"] = self.publicRemark;
    d[@"mem_total"] = @(self.memTotal);
    d[@"swap_total"] = @(self.swapTotal);
    d[@"disk_total"] = @(self.diskTotal);
    if (self.version.length > 0) d[@"version"] = self.version;
    d[@"weight"] = @(self.weight);
    d[@"price"] = @(self.price);
    d[@"billing_cycle"] = @(self.billingCycle);
    d[@"auto_renewal"] = @(self.autoRenewal);
    d[@"currency"] = self.currency ?: @"$";
    if (self.expiredAt > 0) d[@"expired_at"] = KMFormatRFC3339UTC(self.expiredAt);
    d[@"group"] = self.group ?: @"";
    d[@"tags"] = self.tags ?: @"";
    d[@"hidden"] = @(self.hidden);
    d[@"traffic_limit"] = @(self.trafficLimit);
    d[@"traffic_limit_type"] = self.trafficLimitType ?: @"max";
    return d;
}

@end

@implementation KMPingStat

+ (instancetype)fromJSON:(NSDictionary *)json key:(NSString *)key {
    KMPingStat *p = [[KMPingStat alloc] init];
    NSDictionary *d = KMSafeDict(json) ?: @{};
    p.taskId = key ?: @"";
    p.name = KMSafeStringOrEmpty(d[@"name"]);
    if (p.name.length == 0) p.name = [NSString stringWithFormat:@"#%@", p.taskId];
    p.latest = KMSafeInt(d[@"latest"], -1);
    p.avg = KMSafeInt(d[@"avg"], 0);
    p.tail = KMSafeDouble(d[@"tail"], 0.0);
    p.loss = KMSafeDouble(d[@"loss"], 0.0);
    p.minVal = KMSafeInt(d[@"min"], 0);
    p.maxVal = KMSafeInt(d[@"max"], 0);
    return p;
}

- (NSDictionary *)toJSON {
    return @{
        @"name": self.name ?: @"",
        @"latest": @(self.latest),
        @"avg": @(self.avg),
        @"tail": @(self.tail),
        @"loss": @(self.loss),
        @"min": @(self.minVal),
        @"max": @(self.maxVal)
    };
}

@end

@implementation KMNodeStatus

- (double)ramPercentWithFallback:(int64_t)fallbackTotal {
    int64_t total = self.ramTotal > 0 ? self.ramTotal : fallbackTotal;
    if (total <= 0) return 0.0;
    return fmax(0.0, fmin(100.0, ((double)self.ram / (double)total) * 100.0));
}

- (double)diskPercentWithFallback:(int64_t)fallbackTotal {
    int64_t total = self.diskTotal > 0 ? self.diskTotal : fallbackTotal;
    if (total <= 0) return 0.0;
    return fmax(0.0, fmin(100.0, ((double)self.disk / (double)total) * 100.0));
}

- (double)avgPingLatency {
    double sum = 0;
    int cnt = 0;
    for (KMPingStat *p in self.ping.allValues) {
        NSInteger v = p.latest >= 0 ? p.latest : p.avg;
        if (v > 0) {
            sum += (double)v;
            cnt++;
        }
    }
    return cnt > 0 ? (sum / cnt) : -1.0;
}

- (double)avgPingLoss {
    if (self.ping.count == 0) return 0.0;
    double sum = 0;
    for (KMPingStat *p in self.ping.allValues) {
        sum += p.loss;
    }
    return sum / (double)self.ping.count;
}

+ (instancetype)fromRpcJSON:(NSDictionary *)json uuid:(NSString *)uuid {
    KMNodeStatus *s = [[KMNodeStatus alloc] init];
    NSDictionary *d = KMSafeDict(json) ?: @{};
    NSString *c = KMSafeStringOrEmpty(d[@"client"]);
    s.uuid = c.length > 0 ? c : (uuid ?: @"");
    s.time = KMParseDateTimestamp(d[@"time"]);
    s.cpu = KMSafeDouble(d[@"cpu"], 0.0);
    s.gpu = KMSafeDouble(d[@"gpu"], 0.0);
    s.ram = KMSafeInt64(d[@"ram"], 0);
    s.ramTotal = KMSafeInt64(d[@"ram_total"], 0);
    s.swap = KMSafeInt64(d[@"swap"], 0);
    s.swapTotal = KMSafeInt64(d[@"swap_total"], 0);
    s.load1 = KMSafeDouble(d[@"load"], 0.0);
    s.load5 = KMSafeDouble(d[@"load5"], 0.0);
    s.load15 = KMSafeDouble(d[@"load15"], 0.0);
    s.temp = KMSafeDouble(d[@"temp"], 0.0);
    s.disk = KMSafeInt64(d[@"disk"], 0);
    s.diskTotal = KMSafeInt64(d[@"disk_total"], 0);
    s.netIn = KMSafeInt64(d[@"net_in"], 0);
    s.netOut = KMSafeInt64(d[@"net_out"], 0);
    s.netTotalUp = KMSafeInt64(d[@"net_total_up"], 0);
    s.netTotalDown = KMSafeInt64(d[@"net_total_down"], 0);
    s.trafficCycleMode = KMSafeStringOrEmpty(d[@"traffic_cycle_mode"]);
    s.trafficCycleStart = KMParseDateTimestamp(d[@"traffic_cycle_start"]);
    s.trafficCycleEnd = KMParseDateTimestamp(d[@"traffic_cycle_end"]);
    s.trafficCalibrated = KMSafeBool(d[@"traffic_calibrated"], NO);
    s.processCount = KMSafeInt(d[@"process"], 0);
    s.connections = KMSafeInt(d[@"connections"], 0);
    s.connectionsUdp = KMSafeInt(d[@"connections_udp"], 0);
    s.online = KMSafeBool(d[@"online"], NO);
    s.uptime = KMSafeInt64(d[@"uptime"], 0);

    NSMutableDictionary *pingMap = [NSMutableDictionary dictionary];
    NSDictionary *rawPing = KMSafeDict(d[@"ping"]);
    for (id key in rawPing) {
        NSDictionary *val = KMSafeDict(rawPing[key]);
        if (val) {
            NSString *ks = KMSafeStringOrEmpty(key);
            pingMap[ks] = [KMPingStat fromJSON:val key:ks];
        }
    }
    s.ping = pingMap;
    return s;
}

+ (instancetype)fromWsReportJSON:(NSDictionary *)json uuid:(NSString *)uuid online:(BOOL)online preservePing:(NSDictionary *)preservePing {
    KMNodeStatus *s = [[KMNodeStatus alloc] init];
    NSDictionary *d = KMSafeDict(json) ?: @{};
    NSDictionary *cpuMap = KMSafeDict(d[@"cpu"]) ?: @{};
    NSDictionary *ramMap = KMSafeDict(d[@"ram"]) ?: @{};
    NSDictionary *swapMap = KMSafeDict(d[@"swap"]) ?: @{};
    NSDictionary *loadMap = KMSafeDict(d[@"load"]) ?: @{};
    NSDictionary *diskMap = KMSafeDict(d[@"disk"]) ?: @{};
    NSDictionary *netMap = KMSafeDict(d[@"network"]) ?: @{};
    NSDictionary *connMap = KMSafeDict(d[@"connections"]) ?: @{};
    NSDictionary *gpuMap = KMSafeDict(d[@"gpu"]) ?: @{};

    NSInteger tcp = KMSafeInt(connMap[@"tcp"], 0);
    NSInteger udp = KMSafeInt(connMap[@"udp"], 0);

    s.uuid = uuid ?: @"";
    s.time = KMParseDateTimestamp(d[@"updated_at"] ?: d[@"time"]);
    s.cpu = KMSafeDouble(cpuMap[@"usage"] ?: d[@"cpu"], 0.0);
    s.gpu = KMSafeDouble(gpuMap[@"average_usage"], 0.0);
    s.ram = KMSafeInt64(ramMap[@"used"], 0);
    s.ramTotal = KMSafeInt64(ramMap[@"total"], 0);
    s.swap = KMSafeInt64(swapMap[@"used"], 0);
    s.swapTotal = KMSafeInt64(swapMap[@"total"], 0);
    s.load1 = KMSafeDouble(loadMap[@"load1"], 0.0);
    s.load5 = KMSafeDouble(loadMap[@"load5"], 0.0);
    s.load15 = KMSafeDouble(loadMap[@"load15"], 0.0);
    s.disk = KMSafeInt64(diskMap[@"used"], 0);
    s.diskTotal = KMSafeInt64(diskMap[@"total"], 0);
    s.netIn = KMSafeInt64(netMap[@"down"], 0);
    s.netOut = KMSafeInt64(netMap[@"up"], 0);
    s.netTotalUp = KMSafeInt64(netMap[@"totalUp"], 0);
    s.netTotalDown = KMSafeInt64(netMap[@"totalDown"], 0);
    s.processCount = KMSafeInt(d[@"process"], 0);
    s.connections = tcp + udp;
    s.connectionsUdp = udp;
    s.online = online;
    s.uptime = KMSafeInt64(d[@"uptime"], 0);
    s.ping = preservePing ?: @{};
    return s;
}

- (NSDictionary *)toJSON {
    NSMutableDictionary *pingOut = [NSMutableDictionary dictionary];
    for (NSString *k in self.ping) {
        KMPingStat *p = self.ping[k];
        pingOut[k] = [p toJSON];
    }
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{
        @"client": self.uuid ?: @"",
        @"cpu": @(self.cpu),
        @"gpu": @(self.gpu),
        @"ram": @(self.ram),
        @"ram_total": @(self.ramTotal),
        @"swap": @(self.swap),
        @"swap_total": @(self.swapTotal),
        @"load": @(self.load1),
        @"load5": @(self.load5),
        @"load15": @(self.load15),
        @"temp": @(self.temp),
        @"disk": @(self.disk),
        @"disk_total": @(self.diskTotal),
        @"net_in": @(self.netIn),
        @"net_out": @(self.netOut),
        @"net_total_up": @(self.netTotalUp),
        @"net_total_down": @(self.netTotalDown),
        @"traffic_cycle_mode": self.trafficCycleMode ?: @"",
        @"traffic_calibrated": @(self.trafficCalibrated),
        @"process": @(self.processCount),
        @"connections": @(self.connections),
        @"connections_udp": @(self.connectionsUdp),
        @"online": @(self.online),
        @"uptime": @(self.uptime),
        @"ping": pingOut
    }];
    if (self.time > 0) d[@"time"] = KMFormatRFC3339UTC(self.time);
    if (self.trafficCycleStart > 0) d[@"traffic_cycle_start"] = KMFormatRFC3339UTC(self.trafficCycleStart);
    if (self.trafficCycleEnd > 0) d[@"traffic_cycle_end"] = KMFormatRFC3339UTC(self.trafficCycleEnd);
    return d;
}

@end

@implementation KMLoadRecord

- (NSInteger)connectionsTcp {
    NSInteger tcp = self.connections - self.connectionsUdp;
    return tcp < 0 ? 0 : tcp;
}

+ (instancetype)fromJSON:(NSDictionary *)json clientId:(NSString *)clientId {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMLoadRecord *r = [[KMLoadRecord alloc] init];
    if (KMSafeDict(d[@"cpu"])) {
        KMNodeStatus *s = [KMNodeStatus fromWsReportJSON:d uuid:clientId online:YES preservePing:@{}];
        r.client = s.uuid;
        r.time = s.time > 0 ? s.time : [[NSDate date] timeIntervalSince1970];
        r.cpu = s.cpu;
        r.gpu = s.gpu;
        r.ram = s.ram;
        r.ramTotal = s.ramTotal;
        r.swap = s.swap;
        r.swapTotal = s.swapTotal;
        r.load = s.load1;
        r.disk = s.disk;
        r.diskTotal = s.diskTotal;
        r.netIn = s.netIn;
        r.netOut = s.netOut;
        r.netTotalUp = s.netTotalUp;
        r.netTotalDown = s.netTotalDown;
        r.processCount = s.processCount;
        r.connections = s.connections;
        r.connectionsUdp = s.connectionsUdp;
        return r;
    }
    NSString *c = KMSafeStringOrEmpty(d[@"client"]);
    r.client = c.length > 0 ? c : (clientId ?: @"");
    NSTimeInterval ts = KMParseDateTimestamp(d[@"time"]);
    r.time = ts > 0 ? ts : [[NSDate date] timeIntervalSince1970];
    r.cpu = KMSafeDouble(d[@"cpu"], 0.0);
    r.gpu = KMSafeDouble(d[@"gpu"], 0.0);
    r.ram = KMSafeInt64(d[@"ram"], 0);
    r.ramTotal = KMSafeInt64(d[@"ram_total"], 0);
    r.swap = KMSafeInt64(d[@"swap"], 0);
    r.swapTotal = KMSafeInt64(d[@"swap_total"], 0);
    r.load = KMSafeDouble(d[@"load"], 0.0);
    r.temp = KMSafeDouble(d[@"temp"], 0.0);
    r.disk = KMSafeInt64(d[@"disk"], 0);
    r.diskTotal = KMSafeInt64(d[@"disk_total"], 0);
    r.netIn = KMSafeInt64(d[@"net_in"], 0);
    r.netOut = KMSafeInt64(d[@"net_out"], 0);
    r.netTotalUp = KMSafeInt64(d[@"net_total_up"], 0);
    r.netTotalDown = KMSafeInt64(d[@"net_total_down"], 0);
    r.processCount = KMSafeInt(d[@"process"], 0);
    r.connections = KMSafeInt(d[@"connections"], 0);
    r.connectionsUdp = KMSafeInt(d[@"connections_udp"], 0);
    return r;
}

@end

@implementation KMPingRecord

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMPingRecord *r = [[KMPingRecord alloc] init];
    r.taskId = KMSafeInt(d[@"task_id"], 0);
    NSTimeInterval ts = KMParseDateTimestamp(d[@"time"]);
    r.time = ts > 0 ? ts : [[NSDate date] timeIntervalSince1970];
    r.value = KMSafeInt(d[@"value"], -1);
    r.client = KMSafeStringOrEmpty(d[@"client"]);
    return r;
}

@end

@implementation KMPingTaskSummary

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMPingTaskSummary *t = [[KMPingTaskSummary alloc] init];
    t.taskId = KMSafeInt(d[@"id"], 0);
    t.name = KMSafeStringOrEmpty(d[@"name"]);
    t.type = KMSafeStringOrEmpty(d[@"type"]);
    if (t.type.length == 0) t.type = @"icmp";
    t.interval = KMSafeInt(d[@"interval"], 60);
    t.defaultOn = KMSafeBool(d[@"default_on"], NO);
    t.loss = KMSafeDouble(d[@"loss"], 0.0);
    t.minVal = KMSafeInt(d[@"min"], 0);
    t.maxVal = KMSafeInt(d[@"max"], 0);
    t.avg = KMSafeInt(d[@"avg"], 0);
    t.latest = KMSafeInt(d[@"latest"], -1);
    t.total = KMSafeInt(d[@"total"], 0);
    t.p50 = KMSafeInt(d[@"p50"], 0);
    t.p99 = KMSafeInt(d[@"p99"], 0);
    t.p99P50Ratio = KMSafeDouble(d[@"p99_p50_ratio"], 0.0);
    return t;
}

@end

@implementation KMPingRecordsResponse
@end

@implementation KMNodeDailyTraffic

- (int64_t)totalBytes {
    return self.upBytes + self.downBytes;
}

+ (instancetype)fromRecords:(NSArray *)records {
    KMNodeDailyTraffic *out = [[KMNodeDailyTraffic alloc] init];
    if (records.count == 0) return out;
    NSArray *sorted = [records sortedArrayUsingComparator:^NSComparisonResult(KMLoadRecord *a, KMLoadRecord *b) {
        if (a.time < b.time) return NSOrderedAscending;
        if (a.time > b.time) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    int64_t peakUp = 0, peakDown = 0;
    NSTimeInterval peakUpAt = 0, peakDownAt = 0;
    int64_t deltaUp = 0, deltaDown = 0;
    int64_t prevTotalUp = -1, prevTotalDown = -1;
    BOOL hasCounters = NO;

    for (KMLoadRecord *r in sorted) {
        if (r.netOut > peakUp) {
            peakUp = r.netOut;
            peakUpAt = r.time;
        }
        if (r.netIn > peakDown) {
            peakDown = r.netIn;
            peakDownAt = r.time;
        }
        if (r.netTotalUp > 0 || r.netTotalDown > 0) {
            hasCounters = YES;
            if (prevTotalUp >= 0 && r.netTotalUp >= prevTotalUp) {
                deltaUp += (r.netTotalUp - prevTotalUp);
            }
            if (prevTotalDown >= 0 && r.netTotalDown >= prevTotalDown) {
                deltaDown += (r.netTotalDown - prevTotalDown);
            }
            prevTotalUp = r.netTotalUp;
            prevTotalDown = r.netTotalDown;
        }
    }

    if (!hasCounters || (deltaUp == 0 && deltaDown == 0 && sorted.count > 1)) {
        double estUp = 0, estDown = 0;
        for (NSUInteger i = 1; i < sorted.count; i++) {
            KMLoadRecord *prev = sorted[i - 1];
            KMLoadRecord *cur = sorted[i];
            double dt = cur.time - prev.time;
            if (dt > 0 && dt <= 1800.0) {
                estUp += ((double)(cur.netOut + prev.netOut) / 2.0) * dt;
                estDown += ((double)(cur.netIn + prev.netIn) / 2.0) * dt;
            }
        }
        deltaUp = (int64_t)llround(estUp);
        deltaDown = (int64_t)llround(estDown);
    }

    out.upBytes = deltaUp;
    out.downBytes = deltaDown;
    out.peakUpSpeed = peakUp;
    out.peakDownSpeed = peakDown;
    out.peakUpAt = peakUpAt;
    out.peakDownAt = peakDownAt;
    return out;
}

@end

@implementation KMNodeBundle

+ (instancetype)bundleWithInfo:(KMNodeInfo *)info status:(KMNodeStatus *)status {
    KMNodeBundle *b = [[KMNodeBundle alloc] init];
    b.info = info;
    b.status = status;
    return b;
}

- (BOOL)isOnline {
    return self.status != nil && self.status.online;
}

- (double)cpu {
    return self.status ? self.status.cpu : 0.0;
}

- (double)ramPct {
    return self.status ? [self.status ramPercentWithFallback:self.info.memTotal] : 0.0;
}

- (double)diskPct {
    return self.status ? [self.status diskPercentWithFallback:self.info.diskTotal] : 0.0;
}

- (int64_t)usedTraffic {
    return [KMFormatters computeUsedTrafficUp:(self.status ? self.status.netTotalUp : 0)
                                         down:(self.status ? self.status.netTotalDown : 0)
                                    limitType:self.info.trafficLimitType];
}

- (double)trafficPct {
    if (self.info.trafficLimit <= 0) return 0.0;
    double pct = ((double)self.usedTraffic / (double)self.info.trafficLimit) * 100.0;
    return fmax(0.0, fmin(100.0, pct));
}

- (BOOL)hasExpiryDate {
    return [KMFormatters hasExpiryDate:self.info.expiredAt];
}

- (NSInteger)expiryDays {
    BOOL has = NO;
    return [KMFormatters daysUntilExpiry:self.info.expiredAt hasDate:&has];
}

@end

@implementation KMAdminPingTask

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMAdminPingTask *t = [[KMAdminPingTask alloc] init];
    t.taskId = KMSafeInt(d[@"id"], 0);
    t.weight = KMSafeInt(d[@"weight"], 0);
    t.name = KMSafeStringOrEmpty(d[@"name"]);
    NSMutableArray *c = [NSMutableArray array];
    for (id item in KMSafeArray(d[@"clients"]) ?: @[]) {
        NSString *s = KMSafeString(item);
        if (s.length > 0) [c addObject:s];
    }
    t.clients = c;
    t.defaultOn = KMSafeBool(d[@"default_on"], NO);
    t.type = KMSafeStringOrEmpty(d[@"type"]);
    if (t.type.length == 0) t.type = @"icmp";
    t.target = KMSafeStringOrEmpty(d[@"target"]);
    t.interval = KMSafeInt(d[@"interval"], 60);
    return t;
}

- (NSDictionary *)toJSON {
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{
        @"weight": @(self.weight),
        @"name": self.name ?: @"",
        @"clients": self.clients ?: @[],
        @"default_on": @(self.defaultOn),
        @"type": self.type ?: @"icmp",
        @"target": self.target ?: @"",
        @"interval": @(self.interval)
    }];
    if (self.taskId > 0) d[@"id"] = @(self.taskId);
    return d;
}

@end

@implementation KMAdminClientTraffic

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMAdminClientTraffic *t = [[KMAdminClientTraffic alloc] init];
    t.uuid = KMSafeStringOrEmpty(d[@"uuid"]);
    t.mode = KMSafeStringOrEmpty(d[@"mode"]);
    if (t.mode.length == 0) t.mode = @"agent";
    t.resetDay = KMSafeInt(d[@"reset_day"], 1);
    t.intervalDays = KMSafeInt(d[@"interval_days"], 30);
    t.anchorDate = KMSafeStringOrEmpty(d[@"anchor_date"]);
    t.timezone = KMSafeStringOrEmpty(d[@"timezone"]);
    if (t.timezone.length == 0) t.timezone = @"UTC";
    t.cycleStartAt = KMParseDateTimestamp(d[@"cycle_start_at"]);
    t.cycleEndAt = KMParseDateTimestamp(d[@"cycle_end_at"]);
    t.effectiveUp = KMSafeInt64(d[@"effective_up"], 0);
    t.effectiveDown = KMSafeInt64(d[@"effective_down"], 0);
    t.trafficLimit = KMSafeInt64(d[@"traffic_limit"], 0);
    t.trafficLimitType = KMSafeStringOrEmpty(d[@"traffic_limit_type"]);
    if (t.trafficLimitType.length == 0) t.trafficLimitType = @"max";
    return t;
}

@end

@implementation KMExecTaskResult

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMExecTaskResult *r = [[KMExecTaskResult alloc] init];
    r.client = KMSafeStringOrEmpty(d[@"client"]);
    r.result = KMSafeStringOrEmpty(d[@"result"]);
    if (!KMIsNull(d[@"exit_code"])) {
        r.exitCode = @(KMSafeInt(d[@"exit_code"], 0));
    }
    r.finishedAt = KMParseDateTimestamp(d[@"finished_at"]);
    r.createdAt = KMParseDateTimestamp(d[@"created_at"]);
    return r;
}

@end

@implementation KMExecTask

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMExecTask *t = [[KMExecTask alloc] init];
    t.taskId = KMSafeStringOrEmpty(d[@"task_id"]);
    NSMutableArray *cl = [NSMutableArray array];
    for (id item in KMSafeArray(d[@"clients"]) ?: @[]) {
        NSString *s = KMSafeString(item);
        if (s.length > 0) [cl addObject:s];
    }
    t.clients = cl;
    t.command = KMSafeStringOrEmpty(d[@"command"]);
    NSMutableArray *res = [NSMutableArray array];
    for (id item in KMSafeArray(d[@"results"]) ?: @[]) {
        NSDictionary *m = KMSafeDict(item);
        if (m) [res addObject:[KMExecTaskResult fromJSON:m]];
    }
    t.results = res;
    return t;
}

@end

@implementation KMOfflineNotificationRule

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMOfflineNotificationRule *r = [[KMOfflineNotificationRule alloc] init];
    r.client = KMSafeStringOrEmpty(d[@"client"]);
    r.enable = KMSafeBool(d[@"enable"], NO);
    r.gracePeriod = KMSafeInt(d[@"grace_period"], 180);
    r.lastNotified = KMParseDateTimestamp(d[@"last_notified"]);
    return r;
}

- (NSDictionary *)toJSON {
    return @{
        @"client": self.client ?: @"",
        @"enable": @(self.enable),
        @"grace_period": @(self.gracePeriod)
    };
}

@end

@implementation KMAuditLogEntry

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMAuditLogEntry *e = [[KMAuditLogEntry alloc] init];
    e.logId = KMSafeInt(d[@"id"], 0);
    e.ip = KMSafeStringOrEmpty(d[@"ip"]);
    e.uuid = KMSafeStringOrEmpty(d[@"uuid"]);
    e.message = KMSafeStringOrEmpty(d[@"message"]);
    e.msgType = KMSafeStringOrEmpty(d[@"msg_type"]);
    if (e.msgType.length == 0) e.msgType = @"info";
    e.time = KMParseDateTimestamp(d[@"time"]);
    return e;
}

@end

@implementation KMAdminSession

- (NSString *)maskedToken {
    if (self.session.length <= 10) return self.session ?: @"";
    return [NSString stringWithFormat:@"%@…%@",
            [self.session substringToIndex:6],
            [self.session substringFromIndex:self.session.length - 4]];
}

+ (instancetype)fromJSON:(NSDictionary *)json {
    NSDictionary *d = KMSafeDict(json) ?: @{};
    KMAdminSession *s = [[KMAdminSession alloc] init];
    s.uuid = KMSafeStringOrEmpty(d[@"uuid"]);
    s.session = KMSafeStringOrEmpty(d[@"session"]);
    s.userAgent = KMSafeStringOrEmpty(d[@"user_agent"]);
    s.ip = KMSafeStringOrEmpty(d[@"ip"]);
    s.loginMethod = KMSafeStringOrEmpty(d[@"login_method"]);
    s.latestOnline = KMParseDateTimestamp(d[@"latest_online"]);
    s.latestIp = KMSafeStringOrEmpty(d[@"latest_ip"]);
    s.expires = KMParseDateTimestamp(d[@"expires"]);
    s.createdAt = KMParseDateTimestamp(d[@"created_at"]);
    return s;
}

@end
