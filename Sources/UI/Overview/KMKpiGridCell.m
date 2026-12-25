#import "KMKpiGridCell.h"
#import "KMClusterStore.h"
#import "KMExRateService.h"
#import "KMFormatters.h"
#import "KMTheme.h"

@interface KMKpiGridCanvasView : UIView
@end

@implementation KMKpiGridCanvasView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    KMTheme *theme = [KMTheme current];
    KMClusterStore *store = [KMClusterStore sharedStore];

    CGFloat marginX = 10.0f;
    CGFloat gap = 8.0f;
    CGFloat tileW = (self.bounds.size.width - marginX * 2.0f - gap) * 0.5f;
    CGFloat tileH = 74.0f;

    // 6 tiles in 3 rows x 2 cols
    for (int idx = 0; idx < 6; idx++) {
        int col = idx % 2;
        int row = idx / 2;
        CGRect tile = CGRectMake(marginX + col * (tileW + gap),
                                 4.0f + row * (tileH + gap),
                                 tileW, tileH);
        [KMTheme drawEmbossedPanelInRect:tile context:ctx theme:theme radius:9.0f];

        if (idx == 0) [self drawTile0InRect:tile store:store theme:theme ctx:ctx];
        else if (idx == 1) [self drawTile1LossInRect:tile store:store theme:theme ctx:ctx];
        else if (idx == 2) [self drawTile2CpuEqInRect:tile store:store theme:theme ctx:ctx];
        else if (idx == 3) [self drawTile3BandwidthInRect:tile store:store theme:theme ctx:ctx];
        else if (idx == 4) [self drawTile4TrafficInRect:tile store:store theme:theme ctx:ctx];
        else if (idx == 5) [self drawTile5StabilityInRect:tile store:store theme:theme ctx:ctx];
    }
}

- (void)drawArcGaugeAtCenter:(CGPoint)center radius:(CGFloat)r ratio:(double)ratio color:(UIColor *)color theme:(KMTheme *)theme ctx:(CGContextRef)ctx {
    CGContextSaveGState(ctx);
    CGContextSetLineWidth(ctx, 3.5f);
    CGContextSetLineCap(ctx, kCGLineCapRound);

    [[UIColor colorWithWhite:(theme.isDark ? 1.0f : 0.0f) alpha:0.12f] setStroke];
    CGContextAddArc(ctx, center.x, center.y, r, 0, M_PI * 2.0, 0);
    CGContextStrokePath(ctx);

    double clamped = MAX(0.0, MIN(1.0, ratio));
    if (clamped > 0.01) {
        [color setStroke];
        CGContextAddArc(ctx, center.x, center.y, r, -M_PI_2, -M_PI_2 + M_PI * 2.0 * clamped, 0);
        CGContextStrokePath(ctx);
    }
    CGContextRestoreGState(ctx);
}

- (void)drawTile0InRect:(CGRect)tile store:(KMClusterStore *)store theme:(KMTheme *)theme ctx:(CGContextRef)ctx {
    CGFloat x = tile.origin.x + 10.0f;
    CGFloat y = tile.origin.y + 8.0f;
    CGFloat w = tile.size.width - 20.0f;

    BOOL isAdmin = store.me.isAdmin;
    if (isAdmin) {
        NSString *targetCurr = store.settings.displayCurrency ?: @"CNY";
        NSDictionary *rates = [[KMExRateService sharedService] currentRates];
        double totalMonthly = 0.0;
        NSInteger pricedCount = 0;
        for (KMNodeInfo *n in store.nodes) {
            double mc = n.monthlyCost;
            if (mc > 0) {
                pricedCount++;
                totalMonthly += [KMExRateService convertAmount:mc fromRaw:n.currency toCode:targetCurr usdRates:rates];
            }
        }

        [theme.textSecondary setFill];
        [@"资产月支出" drawInRect:CGRectMake(x, y, w - 26.0f, 14.0f) withFont:[KMTheme boldFont:11.0f]];

        NSString *val = [NSString stringWithFormat:@"%@%.1f", [KMFormatters currencySymbol:targetCurr], totalMonthly];
        [theme.textPrimary setFill];
        [val drawInRect:CGRectMake(x, y + 17.0f, w, 24.0f)
               withFont:[KMTheme monoBoldFont:19.0f]
          lineBreakMode:NSLineBreakByTruncatingTail];

        NSString *sub = pricedCount > 0 ? [NSString stringWithFormat:@"%ld 台计费 · 明细 ▸", (long)pricedCount]
                                        : @"点击设置节点价格 ▸";
        [theme.accentColor setFill];
        [sub drawInRect:CGRectMake(x, tile.origin.y + tile.size.height - 20.0f, w, 14.0f)
               withFont:[KMTheme boldFont:10.0f]
          lineBreakMode:NSLineBreakByTruncatingTail];

        [self drawArcGaugeAtCenter:CGPointMake(CGRectGetMaxX(tile) - 18.0f, tile.origin.y + 18.0f)
                            radius:9.0f ratio:store.onlineRatio color:theme.greenColor theme:theme ctx:ctx];
    } else {
        [theme.textSecondary setFill];
        [@"在线节点" drawInRect:CGRectMake(x, y, w - 26.0f, 14.0f) withFont:[KMTheme boldFont:11.0f]];

        NSString *val = [NSString stringWithFormat:@"%ld / %ld", (long)store.onlineCount, (long)store.totalCount];
        [theme.textPrimary setFill];
        [val drawInRect:CGRectMake(x, y + 17.0f, w - 20.0f, 24.0f)
               withFont:[KMTheme monoBoldFont:19.0f]
          lineBreakMode:NSLineBreakByTruncatingTail];

        NSString *sub = [NSString stringWithFormat:@"在线率 %.1f%% · 登录 ▸", store.onlineRatio * 100.0];
        [theme.accentColor setFill];
        [sub drawInRect:CGRectMake(x, tile.origin.y + tile.size.height - 20.0f, w, 14.0f)
               withFont:[KMTheme boldFont:10.0f]
          lineBreakMode:NSLineBreakByTruncatingTail];

        [self drawArcGaugeAtCenter:CGPointMake(CGRectGetMaxX(tile) - 18.0f, tile.origin.y + 18.0f)
                            radius:9.0f ratio:store.onlineRatio
                             color:(store.offlineCount > 0 ? theme.amberColor : theme.greenColor)
                             theme:theme ctx:ctx];
    }
}

- (void)drawTile1LossInRect:(CGRect)tile store:(KMClusterStore *)store theme:(KMTheme *)theme ctx:(CGContextRef)ctx {
    CGFloat x = tile.origin.x + 10.0f;
    CGFloat y = tile.origin.y + 8.0f;
    CGFloat w = tile.size.width - 20.0f;

    [theme.textSecondary setFill];
    [@"三网丢包" drawInRect:CGRectMake(x, y, w * 0.6f, 14.0f) withFont:[KMTheme boldFont:11.0f]];

    double avgLoss = store.avgPingLoss;
    UIColor *lossCol = avgLoss >= 5.0 ? theme.redColor : (avgLoss >= 1.5 ? theme.amberColor : theme.greenColor);
    [lossCol setFill];
    [[NSString stringWithFormat:@"%.1f%%", avgLoss]
        drawInRect:CGRectMake(x + w * 0.4f, y, w * 0.6f, 14.0f)
          withFont:[KMTheme monoBoldFont:11.5f]
     lineBreakMode:NSLineBreakByTruncatingTail
         alignment:NSTextAlignmentRight];

    // 3 glass carrier columns (CT, CU, CM)
    NSArray *labels = @[@"CT", @"CU", @"CM"];
    double vals[3] = { store.ctLoss, store.cuLoss, store.cmLoss };
    CGFloat tubeW = (w - 16.0f) / 3.0f;
    CGFloat tubeH = 26.0f;
    CGFloat tubeY = y + 20.0f;

    for (int i = 0; i < 3; i++) {
        CGRect tr = CGRectMake(x + i * (tubeW + 8.0f), tubeY, tubeW, tubeH);
        [KMTheme drawRecessedWellInRect:tr context:ctx theme:theme radius:4.0f];

        // Fill inverse health bar inside glass tube, or loss bar with warning tint
        double health = MAX(0.08, 1.0 - MIN(1.0, vals[i] / 25.0));
        UIColor *c = [KMTheme pingColorForName:labels[i] index:i];
        CGFloat fillH = MAX(4.0f, (tubeH - 4.0f) * (CGFloat)health);
        CGRect fr = CGRectMake(tr.origin.x + 2.0f, CGRectGetMaxY(tr) - 2.0f - fillH, tubeW - 4.0f, fillH);
        [c setFill];
        CGContextFillRect(ctx, fr);

        [theme.textSecondary setFill];
        [[NSString stringWithFormat:@"%@ %.0f%%", labels[i], vals[i]]
            drawInRect:CGRectMake(tr.origin.x - 4.0f, CGRectGetMaxY(tr) + 2.0f, tubeW + 8.0f, 12.0f)
              withFont:[KMTheme boldFont:8.5f]
         lineBreakMode:NSLineBreakByTruncatingTail
             alignment:NSTextAlignmentCenter];
    }
}

- (void)drawTile2CpuEqInRect:(CGRect)tile store:(KMClusterStore *)store theme:(KMTheme *)theme ctx:(CGContextRef)ctx {
    CGFloat x = tile.origin.x + 10.0f;
    CGFloat y = tile.origin.y + 8.0f;
    CGFloat w = tile.size.width - 20.0f;

    [theme.textSecondary setFill];
    [@"CPU 平均" drawInRect:CGRectMake(x, y, w * 0.55f, 14.0f) withFont:[KMTheme boldFont:11.0f]];

    double cpu = store.avgCpu;
    [[KMTheme usageColorForPercent:cpu] setFill];
    [[KMFormatters formatPercent:cpu decimals:1]
        drawInRect:CGRectMake(x + w * 0.45f, y - 1.0f, w * 0.55f, 16.0f)
          withFont:[KMTheme monoBoldFont:13.0f]
     lineBreakMode:NSLineBreakByTruncatingTail
         alignment:NSTextAlignmentRight];

    CGRect eqWell = CGRectMake(x, y + 20.0f, w, 38.0f);
    [KMTheme drawRecessedWellInRect:eqWell context:ctx theme:theme radius:5.0f];

    NSArray *bars = store.cpuEqualizerBars;
    CGFloat pad = 6.0f;
    CGFloat barGap = 4.0f;
    CGFloat barW = (w - pad * 2.0f - barGap * 5.0f) / 6.0f;
    for (int i = 0; i < 6; i++) {
        double v = (i < (int)bars.count) ? [bars[(NSUInteger)i] doubleValue] : 0.0;
        double norm = MAX(0.08, MIN(1.0, v / 100.0));
        CGFloat maxH = eqWell.size.height - 8.0f;
        CGFloat h = MAX(4.0f, maxH * (CGFloat)norm);
        CGRect br = CGRectMake(eqWell.origin.x + pad + i * (barW + barGap),
                               CGRectGetMaxY(eqWell) - 4.0f - h,
                               barW, h);
        [[KMTheme usageColorForPercent:v] setFill];
        CGContextFillRect(ctx, br);
    }
}

- (void)drawTile3BandwidthInRect:(CGRect)tile store:(KMClusterStore *)store theme:(KMTheme *)theme ctx:(CGContextRef)ctx {
    CGFloat x = tile.origin.x + 10.0f;
    CGFloat y = tile.origin.y + 8.0f;
    CGFloat w = tile.size.width - 20.0f;

    [theme.textSecondary setFill];
    [@"实时吞吐" drawInRect:CGRectMake(x, y, w * 0.55f, 14.0f) withFont:[KMTheme boldFont:11.0f]];

    [theme.textMuted setFill];
    [[KMFormatters bandwidthRatingLabel:(double)(store.totalNetIn + store.totalNetOut)]
        drawInRect:CGRectMake(x + w * 0.45f, y, w * 0.55f, 13.0f)
          withFont:[KMTheme boldFont:9.5f]
     lineBreakMode:NSLineBreakByTruncatingTail
         alignment:NSTextAlignmentRight];

    // Dark recessed oscilloscope well
    CGRect scope = CGRectMake(x, y + 17.0f, w, 28.0f);
    [[UIColor colorWithRed:0.07f green:0.10f blue:0.14f alpha:1.0f] setFill];
    UIBezierPath *sp = [UIBezierPath bezierPathWithRoundedRect:scope cornerRadius:5.0f];
    [sp fill];
    [[UIColor colorWithWhite:1.0f alpha:0.12f] setStroke];
    sp.lineWidth = 0.8f;
    [sp stroke];

    NSArray *upHist = store.netUpHistory;
    NSArray *downHist = store.netDownHistory;
    double peak = 1024.0;
    for (NSNumber *n in upHist) peak = MAX(peak, [n doubleValue]);
    for (NSNumber *n in downHist) peak = MAX(peak, [n doubleValue]);

    [self drawWave:downHist peak:peak inRect:CGRectInset(scope, 4, 4) color:theme.amberColor ctx:ctx];
    [self drawWave:upHist peak:peak inRect:CGRectInset(scope, 4, 4) color:theme.greenColor ctx:ctx];

    NSString *upS = [NSString stringWithFormat:@"▲%@", [KMFormatters formatCompactSpeed:(double)store.totalNetOut]];
    NSString *dnS = [NSString stringWithFormat:@"▼%@", [KMFormatters formatCompactSpeed:(double)store.totalNetIn]];
    [theme.greenColor setFill];
    [upS drawInRect:CGRectMake(x, CGRectGetMaxY(scope) + 3.0f, w * 0.5f, 14.0f)
           withFont:[KMTheme monoBoldFont:10.0f] lineBreakMode:NSLineBreakByTruncatingTail];
    [theme.amberColor setFill];
    [dnS drawInRect:CGRectMake(x + w * 0.5f, CGRectGetMaxY(scope) + 3.0f, w * 0.5f, 14.0f)
           withFont:[KMTheme monoBoldFont:10.0f] lineBreakMode:NSLineBreakByTruncatingTail alignment:NSTextAlignmentRight];
}

- (void)drawWave:(NSArray *)arr peak:(double)peak inRect:(CGRect)r color:(UIColor *)color ctx:(CGContextRef)ctx {
    if (arr.count < 2) return;
    CGContextSaveGState(ctx);
    [color setStroke];
    CGContextSetLineWidth(ctx, 1.4f);
    CGContextBeginPath(ctx);
    for (NSUInteger i = 0; i < arr.count; i++) {
        CGFloat px = r.origin.x + (r.size.width * i) / (CGFloat)(arr.count - 1);
        double ratio = [arr[i] doubleValue] / peak;
        CGFloat py = CGRectGetMaxY(r) - (CGFloat)ratio * r.size.height;
        if (i == 0) CGContextMoveToPoint(ctx, px, py);
        else CGContextAddLineToPoint(ctx, px, py);
    }
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

- (void)drawTile4TrafficInRect:(CGRect)tile store:(KMClusterStore *)store theme:(KMTheme *)theme ctx:(CGContextRef)ctx {
    CGFloat x = tile.origin.x + 10.0f;
    CGFloat y = tile.origin.y + 8.0f;
    CGFloat w = tile.size.width - 20.0f;

    [theme.textSecondary setFill];
    [@"今日总流量" drawInRect:CGRectMake(x, y, w, 14.0f) withFont:[KMTheme boldFont:11.0f]];

    int64_t totalToday = store.totalTodayUp + store.totalTodayDown;
    [theme.textPrimary setFill];
    [[KMFormatters formatBytes:(double)totalToday decimals:1]
        drawInRect:CGRectMake(x, y + 17.0f, w, 22.0f)
          withFont:[KMTheme monoBoldFont:17.5f]
     lineBreakMode:NSLineBreakByTruncatingTail];

    NSString *upStr = [NSString stringWithFormat:@"▲ %@", [KMFormatters formatBytes:(double)store.totalTodayUp decimals:1]];
    NSString *dnStr = [NSString stringWithFormat:@"▼ %@", [KMFormatters formatBytes:(double)store.totalTodayDown decimals:1]];
    [theme.greenColor setFill];
    [upStr drawInRect:CGRectMake(x, tile.origin.y + tile.size.height - 20.0f, w * 0.5f, 14.0f)
             withFont:[KMTheme monoBoldFont:9.5f] lineBreakMode:NSLineBreakByTruncatingTail];
    [theme.amberColor setFill];
    [dnStr drawInRect:CGRectMake(x + w * 0.5f, tile.origin.y + tile.size.height - 20.0f, w * 0.5f, 14.0f)
             withFont:[KMTheme monoBoldFont:9.5f] lineBreakMode:NSLineBreakByTruncatingTail alignment:NSTextAlignmentRight];
}

- (void)drawTile5StabilityInRect:(CGRect)tile store:(KMClusterStore *)store theme:(KMTheme *)theme ctx:(CGContextRef)ctx {
    CGFloat x = tile.origin.x + 10.0f;
    CGFloat y = tile.origin.y + 8.0f;
    CGFloat w = tile.size.width - 20.0f;

    [theme.textSecondary setFill];
    [@"集群稳定度" drawInRect:CGRectMake(x, y, w, 14.0f) withFont:[KMTheme boldFont:11.0f]];

    double score = store.stabilityScore;
    NSString *grade = @"C";
    UIColor *gradeCol = theme.redColor;
    if (score >= 97.0) { grade = @"SSS"; gradeCol = [UIColor colorWithRed:0.88f green:0.58f blue:0.0f alpha:1.0f]; }
    else if (score >= 93.0) { grade = @"SS"; gradeCol = theme.greenColor; }
    else if (score >= 88.0) { grade = @"S"; gradeCol = theme.greenColor; }
    else if (score >= 80.0) { grade = @"A"; gradeCol = theme.blueColor; }
    else if (score >= 70.0) { grade = @"B"; gradeCol = theme.amberColor; }

    CGRect stamp = CGRectMake(x, y + 18.0f, 44.0f, 22.0f);
    [KMTheme drawRecessedWellInRect:stamp context:ctx theme:theme radius:5.0f];
    [gradeCol setFill];
    [grade drawInRect:CGRectMake(stamp.origin.x, stamp.origin.y + 2.0f, stamp.size.width, 18.0f)
             withFont:[KMTheme boldFont:14.0f]
        lineBreakMode:NSLineBreakByTruncatingTail
            alignment:NSTextAlignmentCenter];

    [theme.textPrimary setFill];
    [[NSString stringWithFormat:@"%.1f", score]
        drawInRect:CGRectMake(x + 50.0f, y + 17.0f, w - 50.0f, 22.0f)
          withFont:[KMTheme monoBoldFont:18.0f]
     lineBreakMode:NSLineBreakByTruncatingTail
         alignment:NSTextAlignmentRight];

    [theme.accentColor setFill];
    [@"稳定性排行 ▸" drawInRect:CGRectMake(x, tile.origin.y + tile.size.height - 20.0f, w, 14.0f)
                      withFont:[KMTheme boldFont:10.0f]
                 lineBreakMode:NSLineBreakByTruncatingTail];
}

@end

@interface KMKpiGridCell ()
@property (nonatomic, strong) KMKpiGridCanvasView *canvas;
@property (nonatomic, strong) UIButton *firstTileBtn;
@property (nonatomic, strong) UIButton *stabilityTileBtn;
@end

@implementation KMKpiGridCell

+ (CGFloat)rowHeight {
    return 4.0f + (74.0f * 3.0f) + (8.0f * 2.0f) + 6.0f; // 248pt
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = [UIColor clearColor];
    self.contentView.backgroundColor = [UIColor clearColor];

    _canvas = [[KMKpiGridCanvasView alloc] initWithFrame:self.contentView.bounds];
    _canvas.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.contentView addSubview:_canvas];

    _firstTileBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _firstTileBtn.backgroundColor = [UIColor clearColor];
    [_firstTileBtn addTarget:self action:@selector(firstTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_firstTileBtn];

    _stabilityTileBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _stabilityTileBtn.backgroundColor = [UIColor clearColor];
    [_stabilityTileBtn addTarget:self action:@selector(stabilityTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_stabilityTileBtn];

    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _canvas.frame = self.contentView.bounds;
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat tileW = (w - 28.0f) * 0.5f;
    _firstTileBtn.frame = CGRectMake(10.0f, 4.0f, tileW, 74.0f);
    _stabilityTileBtn.frame = CGRectMake(18.0f + tileW, 4.0f + 2.0f * 82.0f, tileW, 74.0f);
}

- (void)reloadDataFromStore {
    [_canvas setNeedsDisplay];
}

- (void)firstTapped {
    if (self.onFirstTileTapped) self.onFirstTileTapped();
}

- (void)stabilityTapped {
    if (self.onStabilityTileTapped) self.onStabilityTileTapped();
}

@end
