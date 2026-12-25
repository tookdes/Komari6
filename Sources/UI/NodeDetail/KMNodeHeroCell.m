#import "KMNodeHeroCell.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"
#import "KMFormatters.h"
#import "KMCpuBenchmark.h"

@interface KMNodeHeroCanvas : UIView
@property (nonatomic, strong) KMNodeInfo *node;
@property (nonatomic, strong) KMNodeStatus *status;
@property (nonatomic, strong) KMNodeDailyTraffic *todayTraffic;
@property (nonatomic, strong) KMNodeProviderMetadata *meta;
@property (nonatomic, assign) CGRect benchRect;
@property (nonatomic, assign) CGRect providerRect;
@property (nonatomic, copy) void (^onTapBench)(void);
@property (nonatomic, copy) void (^onTapProvider)(void);
@end

@implementation KMNodeHeroCanvas

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)drawGaugeAtCenter:(CGPoint)center
                   radius:(CGFloat)r
                  percent:(double)pct
                    title:(NSString *)title
                      sub:(NSString *)sub
                    color:(UIColor *)color
                    theme:(KMTheme *)theme
                      ctx:(CGContextRef)ctx {
    CGContextSaveGState(ctx);
    // Recessed circular bezel
    [[UIColor colorWithWhite:(theme.isDark ? 0.0f : 0.0f) alpha:(theme.isDark ? 0.35f : 0.08f)] setFill];
    CGContextFillEllipseInRect(ctx, CGRectMake(center.x - r - 6, center.y - r - 6, (r + 6) * 2, (r + 6) * 2));

    CGContextSetLineWidth(ctx, 6.5f);
    CGContextSetLineCap(ctx, kCGLineCapRound);

    [[UIColor colorWithWhite:(theme.isDark ? 1.0f : 0.0f) alpha:0.12f] setStroke];
    CGContextAddArc(ctx, center.x, center.y, r, -M_PI * 1.25, M_PI * 0.25, 0);
    CGContextStrokePath(ctx);

    double clamped = MAX(0.0, MIN(100.0, pct));
    if (clamped > 0.3) {
        [color setStroke];
        CGFloat endAng = -M_PI * 1.25f + (M_PI * 1.5f) * (CGFloat)(clamped / 100.0);
        CGContextAddArc(ctx, center.x, center.y, r, -M_PI * 1.25, endAng, 0);
        CGContextStrokePath(ctx);
    }

    NSString *pctStr = [NSString stringWithFormat:@"%.0f%%", clamped];
    [theme.textPrimary setFill];
    [pctStr drawInRect:CGRectMake(center.x - r, center.y - 11.0f, r * 2.0f, 18.0f)
              withFont:[KMTheme monoBoldFont:14.0f]
         lineBreakMode:NSLineBreakByTruncatingTail
             alignment:NSTextAlignmentCenter];

    [theme.textSecondary setFill];
    [title drawInRect:CGRectMake(center.x - r, center.y + 6.0f, r * 2.0f, 13.0f)
             withFont:[KMTheme boldFont:9.5f]
        lineBreakMode:NSLineBreakByTruncatingTail
            alignment:NSTextAlignmentCenter];

    [theme.textMuted setFill];
    [sub drawInRect:CGRectMake(center.x - r - 10.0f, center.y + r + 8.0f, r * 2.0f + 20.0f, 13.0f)
           withFont:[KMTheme regularFont:9.5f]
      lineBreakMode:NSLineBreakByTruncatingTail
          alignment:NSTextAlignmentCenter];

    CGContextRestoreGState(ctx);
}

- (void)drawRect:(CGRect)rect {
    if (!self.node) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    KMTheme *theme = [KMTheme current];
    KMNodeInfo *n = self.node;
    KMNodeStatus *st = self.status;
    BOOL online = st && st.online;

    CGFloat w = self.bounds.size.width;
    CGRect hero = CGRectMake(10.0f, 6.0f, w - 20.0f, 178.0f);
    [KMTheme drawEmbossedPanelInRect:hero context:ctx theme:theme radius:10.0f];

    CGFloat left = hero.origin.x + 12.0f;
    CGFloat right = CGRectGetMaxX(hero) - 12.0f;
    CGFloat innerW = right - left;
    CGFloat y = hero.origin.y + 11.0f;

    // Header inside hero card
    UIImage *flag = [KMFlagBadge flagImageForRegion:n.regionCode size:CGSizeMake(22.0f, 15.0f)];
    [flag drawInRect:CGRectMake(left, y + 1.0f, 22.0f, 15.0f)];
    [KMTheme drawGlowLEDAtCenter:CGPointMake(left + 31.0f, y + 8.5f)
                          radius:4.2f
                           color:online ? theme.greenColor : theme.redColor
                          active:online
                         context:ctx];
    [theme.textPrimary setFill];
    [(n.name.length ? n.name : n.uuid) drawInRect:CGRectMake(left + 40.0f, y - 1.0f, innerW - 106.0f, 20.0f)
                                         withFont:[KMTheme boldFont:15.5f]
                                    lineBreakMode:NSLineBreakByTruncatingTail];

    NSString *upStr = online ? [NSString stringWithFormat:@"在线 %@", [KMFormatters formatUptime:st.uptime]] : @"离线";
    [(online ? theme.greenColor : theme.redColor) setFill];
    [upStr drawInRect:CGRectMake(right - 72.0f, y + 2.0f, 72.0f, 14.0f)
             withFont:[KMTheme boldFont:10.5f]
        lineBreakMode:NSLineBreakByTruncatingTail
            alignment:NSTextAlignmentRight];

    y += 28.0f;

    // 3 Circular Arc Gauges (CPU, RAM, Disk)
    double cpu = st ? st.cpu : 0.0;
    double ram = st ? [st ramPercentWithFallback:n.memTotal] : 0.0;
    double disk = st ? [st diskPercentWithFallback:n.diskTotal] : 0.0;
    CGFloat ringR = 27.0f;
    CGFloat cy = y + 36.0f;
    CGFloat spacing = innerW / 3.0f;

    [self drawGaugeAtCenter:CGPointMake(left + spacing * 0.5f, cy)
                     radius:ringR percent:cpu title:@"处理器"
                        sub:[NSString stringWithFormat:@"负载 %.2f", st ? st.load1 : 0.0]
                      color:[KMTheme usageColorForPercent:cpu] theme:theme ctx:ctx];

    [self drawGaugeAtCenter:CGPointMake(left + spacing * 1.5f, cy)
                     radius:ringR percent:ram title:@"内存"
                        sub:[NSString stringWithFormat:@"%@/%@",
                             [KMFormatters formatBytes:(double)st.ram decimals:1],
                             [KMFormatters formatBytes:(double)(st.ramTotal > 0 ? st.ramTotal : n.memTotal) decimals:0]]
                      color:[KMTheme usageColorForPercent:ram] theme:theme ctx:ctx];

    [self drawGaugeAtCenter:CGPointMake(left + spacing * 2.5f, cy)
                     radius:ringR percent:disk title:@"磁盘"
                        sub:[NSString stringWithFormat:@"%@/%@",
                             [KMFormatters formatBytes:(double)st.disk decimals:0],
                             [KMFormatters formatBytes:(double)(st.diskTotal > 0 ? st.diskTotal : n.diskTotal) decimals:0]]
                      color:[KMTheme usageColorForPercent:disk] theme:theme ctx:ctx];

    // Live Net Strip inside Hero bottom
    CGRect netWell = CGRectMake(left, CGRectGetMaxY(hero) - 42.0f, innerW, 30.0f);
    [KMTheme drawRecessedWellInRect:netWell context:ctx theme:theme radius:6.0f];

    NSString *upSpeed = [NSString stringWithFormat:@"▲ %@", [KMFormatters formatSpeed:st ? (double)st.netOut : 0]];
    NSString *dnSpeed = [NSString stringWithFormat:@"▼ %@", [KMFormatters formatSpeed:st ? (double)st.netIn : 0]];
    [theme.greenColor setFill];
    [upSpeed drawInRect:CGRectMake(netWell.origin.x + 10.0f, netWell.origin.y + 7.0f, innerW * 0.45f, 16.0f)
               withFont:[KMTheme monoBoldFont:11.5f] lineBreakMode:NSLineBreakByTruncatingTail];
    [theme.amberColor setFill];
    [dnSpeed drawInRect:CGRectMake(netWell.origin.x + innerW * 0.48f, netWell.origin.y + 7.0f, innerW * 0.48f, 16.0f)
               withFont:[KMTheme monoBoldFont:11.5f] lineBreakMode:NSLineBreakByTruncatingTail alignment:NSTextAlignmentRight];

    y = CGRectGetMaxY(hero) + 8.0f;

    // 2. Hardware / Resource / Network / CPU Benchmark / Provider Card
    KMCpuBenchmarkRating *bench = [KMCpuBenchmark ratingForCpu:n.cpuName];
    CGRect hwCard = CGRectMake(10.0f, y, w - 20.0f, 220.0f);
    [KMTheme drawEmbossedPanelInRect:hwCard context:ctx theme:theme radius:10.0f];

    CGFloat hy = hwCard.origin.y + 10.0f;
    [theme.textSecondary setFill];
    [@"硬件、系统、资源与商家归属" drawInRect:CGRectMake(left, hy, innerW, 14.0f) withFont:[KMTheme boldFont:11.5f]];
    hy += 18.0f;

    NSString *swapText = (st && (st.swapTotal > 0 || n.swapTotal > 0))
        ? [NSString stringWithFormat:@"Swap %@/%@",
           [KMFormatters formatBytes:(double)st.swap decimals:1],
           [KMFormatters formatBytes:(double)(st.swapTotal > 0 ? st.swapTotal : n.swapTotal) decimals:0]]
        : @"Swap 无";
    NSString *loadConnText = st
        ? [NSString stringWithFormat:@"负载 %.2f/%.2f/%.2f · %@ · 连接 %ld · 进程 %ld",
           st.load1, st.load5, st.load15, swapText, (long)st.connections, (long)st.processCount]
        : swapText;
    NSString *kernelAgentText = [NSString stringWithFormat:@"内核 %@ · Agent %@",
                                 n.kernelVersion.length ? n.kernelVersion : @"—",
                                 n.version.length ? n.version : @"—"];
    NSString *billExpiryText = [NSString stringWithFormat:@"%@%@ · %@",
                                n.price > 0 ? [NSString stringWithFormat:@"%@%.2f/%ld天 · ", n.currency.length ? n.currency : @"$", n.price, (long)(n.billingCycle > 0 ? n.billingCycle : 30)] : @"",
                                [KMFormatters formatExpiryLabel:n.expiredAt autoRenewal:n.autoRenewal],
                                n.publicRemark.length ? n.publicRemark : (n.tags.length ? n.tags : @"无备注")];
    int64_t usedT = [KMFormatters computeUsedTrafficUp:(st ? st.netTotalUp : 0)
                                                  down:(st ? st.netTotalDown : 0)
                                             limitType:n.trafficLimitType];
    NSString *quotaStr = n.trafficLimit > 0
        ? [NSString stringWithFormat:@"%@ / %@ (%@)", [KMFormatters formatBytes:(double)usedT decimals:1], [KMFormatters formatBytes:(double)n.trafficLimit decimals:0], n.trafficLimitType ?: @"max"]
        : [NSString stringWithFormat:@"无限制 · 累计 ▲%@ ▼%@", [KMFormatters formatBytes:(double)(st ? st.netTotalUp : 0) decimals:1], [KMFormatters formatBytes:(double)(st ? st.netTotalDown : 0) decimals:1]];
    if (self.todayTraffic) {
        quotaStr = [quotaStr stringByAppendingFormat:@" · 今日 %@", [KMFormatters formatBytes:(double)self.todayTraffic.totalBytes decimals:1]];
    }

    NSArray *hwRows = @[
        @[@"处理器", n.cpuName.length ? [NSString stringWithFormat:@"%@ (%ld核)", n.cpuName, (long)MAX(1, n.cpuCores)] : @"未知"],
        @[@"系统", [NSString stringWithFormat:@"%@ · %@ · %@", [KMFormatters shortOsName:n.os], n.arch.length ? n.arch : @"—", n.virtualization.length ? n.virtualization : @"BareMetal"]],
        @[@"内核", kernelAgentText],
        @[@"资源", loadConnText],
        @[@"流量", quotaStr],
        @[@"账期", billExpiryText]
    ];
    for (NSArray *pair in hwRows) {
        [theme.textMuted setFill];
        [pair[0] drawInRect:CGRectMake(left, hy, 44.0f, 15.0f) withFont:[KMTheme regularFont:10.5f]];
        [theme.textPrimary setFill];
        [pair[1] drawInRect:CGRectMake(left + 46.0f, hy, innerW - 46.0f, 15.0f)
                   withFont:[KMTheme regularFont:10.5f]
              lineBreakMode:NSLineBreakByTruncatingTail];
        hy += 17.0f;
    }

    // Tappable CPU Benchmark row
    hy += 2.0f;
    self.benchRect = CGRectMake(left, hy, innerW, 28.0f);
    [KMTheme drawRecessedWellInRect:self.benchRect context:ctx theme:theme radius:6.0f];
    UIColor *tc = [KMTheme tierColorForCode:bench.code];
    CGRect pill = CGRectMake(left + 6.0f, hy + 4.0f, 24.0f, 20.0f);
    [tc setFill];
    UIBezierPath *pp = [UIBezierPath bezierPathWithRoundedRect:pill cornerRadius:4.0f];
    [pp fill];
    [[UIColor whiteColor] setFill];
    [bench.code drawInRect:CGRectMake(pill.origin.x, pill.origin.y + 3.0f, pill.size.width, 14.0f)
                  withFont:[KMTheme boldFont:11.5f] lineBreakMode:NSLineBreakByTruncatingTail alignment:NSTextAlignmentCenter];
    [theme.textPrimary setFill];
    [[NSString stringWithFormat:@"算力评级 %@ · %@ · PassMark ↗", bench.label, bench.ratingDescription]
        drawInRect:CGRectMake(left + 36.0f, hy + 6.0f, innerW - 42.0f, 15.0f)
          withFont:[KMTheme boldFont:10.5f] lineBreakMode:NSLineBreakByTruncatingTail];

    hy += 34.0f;
    // Tappable Provider / IPGeo row
    self.providerRect = CGRectMake(left, hy, innerW, 28.0f);
    [KMTheme drawRecessedWellInRect:self.providerRect context:ctx theme:theme radius:6.0f];
    NSString *provLine = self.meta.displayLine.length > 0 ? self.meta.displayLine
                                                          : (self.meta.loading ? @"正在查询 IP 定位与商誉..." : [NSString stringWithFormat:@"区域 %@ · 点击查看 IP/ASN", n.regionCode]);
    [theme.accentColor setFill];
    [[NSString stringWithFormat:@"商家 / IPGeo：%@ ▸", provLine]
        drawInRect:CGRectMake(left + 8.0f, hy + 6.0f, innerW - 16.0f, 15.0f)
          withFont:[KMTheme boldFont:10.5f] lineBreakMode:NSLineBreakByTruncatingTail];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];
    UITouch *t = [touches anyObject];
    if (!t) return;
    CGPoint pt = [t locationInView:self];
    if (CGRectContainsPoint(self.benchRect, pt) && self.onTapBench) {
        self.onTapBench();
    } else if (CGRectContainsPoint(self.providerRect, pt) && self.onTapProvider) {
        self.onTapProvider();
    }
}

@end

@interface KMNodeHeroCell ()
@property (nonatomic, strong) KMNodeHeroCanvas *canvas;
@property (nonatomic, copy) NSString *cpuName;
@end

@implementation KMNodeHeroCell

+ (CGFloat)heightForNode:(KMNodeInfo *)node status:(KMNodeStatus *)status providerMeta:(KMNodeProviderMetadata *)meta {
    return 418.0f;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = [UIColor clearColor];
    self.contentView.backgroundColor = [UIColor clearColor];

    _canvas = [[KMNodeHeroCanvas alloc] initWithFrame:self.contentView.bounds];
    _canvas.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    __weak typeof(self) weakSelf = self;
    _canvas.onTapBench = ^{
        if (weakSelf.onBenchmarkTapped && weakSelf.cpuName.length > 0) {
            NSString *url = [KMCpuBenchmark passMarkLookupURLForCpu:weakSelf.cpuName];
            weakSelf.onBenchmarkTapped(url);
        }
    };
    _canvas.onTapProvider = ^{
        if (weakSelf.onProviderTapped) weakSelf.onProviderTapped();
    };
    [self.contentView addSubview:_canvas];
    return self;
}

- (void)configureWithNode:(KMNodeInfo *)node
                   status:(KMNodeStatus *)status
             todayTraffic:(KMNodeDailyTraffic *)todayTraffic
             providerMeta:(KMNodeProviderMetadata *)meta {
    _cpuName = [node.cpuName copy];
    _canvas.node = node;
    _canvas.status = status;
    _canvas.todayTraffic = todayTraffic;
    _canvas.meta = meta;
    [_canvas setNeedsDisplay];
}

@end
