#import "KMServerCardCell.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"
#import "KMFormatters.h"
#import "KMCompat.h"
#include <math.h>

@interface KMServerCardCanvasView : UIView
@property (nonatomic, strong) KMNodeBundle *bundle;
@property (nonatomic, strong) KMNodeDailyTraffic *todayTraffic;
@end

@implementation KMServerCardCanvasView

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
    if (!self.bundle || !self.bundle.info) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    KMTheme *theme = [KMTheme current];
    KMNodeInfo *info = self.bundle.info;
    KMNodeStatus *st = self.bundle.status;
    BOOL online = self.bundle.isOnline;

    CGRect card = CGRectMake(10.0f, 5.0f, self.bounds.size.width - 20.0f, self.bounds.size.height - 10.0f);
    [KMTheme drawEmbossedPanelInRect:card context:ctx theme:theme radius:10.0f];

    CGFloat left = card.origin.x + 12.0f;
    CGFloat right = CGRectGetMaxX(card) - 12.0f;
    CGFloat innerW = right - left;
    CGFloat y = card.origin.y + 10.0f;

    // 1. Flag + Glowing LED + Node Name + OS Micro Badge (leave space on right for Today Traffic btn)
    UIImage *flag = [KMFlagBadge flagImageForRegion:info.regionCode size:CGSizeMake(20.0f, 14.0f)];
    [flag drawInRect:CGRectMake(left, y + 2.0f, 20.0f, 14.0f)];

    UIColor *ledCol = online ? theme.greenColor : theme.redColor;
    [KMTheme drawGlowLEDAtCenter:CGPointMake(left + 29.0f, y + 9.0f) radius:4.0f color:ledCol active:online context:ctx];

    NSString *osTag = [KMFormatters osMicroTag:info.os];
    UIFont *tagFont = [KMTheme boldFont:9.5f];
    CGSize tagSize = [osTag sizeWithFont:tagFont];
    CGFloat tagW = MAX(32.0f, tagSize.width + 10.0f);
    CGFloat rightReserved = 32.0f + tagW + 6.0f; // traffic icon button + os tag

    NSString *name = info.name.length > 0 ? info.name : info.uuid;
    UIFont *nameFont = [KMTheme boldFont:14.5f];
    [theme.textPrimary setFill];
    [name drawInRect:CGRectMake(left + 38.0f, y - 0.5f, MAX(40.0f, innerW - 38.0f - rightReserved), 20.0f)
            withFont:nameFont
       lineBreakMode:NSLineBreakByTruncatingTail];

    CGRect osRect = CGRectMake(right - 30.0f - tagW, y + 1.0f, tagW, 17.0f);
    [KMTheme drawRecessedWellInRect:osRect context:ctx theme:theme radius:4.0f];
    [theme.textSecondary setFill];
    [osTag drawInRect:CGRectMake(osRect.origin.x + 2.0f, osRect.origin.y + 2.0f, osRect.size.width - 4.0f, 14.0f)
             withFont:tagFont
        lineBreakMode:NSLineBreakByTruncatingTail
            alignment:NSTextAlignmentCenter];

    y += 24.0f;

    // 2. Subtitle: specs + region / host remark
    NSString *spec = [NSString stringWithFormat:@"%ldC · %@ · %@%@",
                      (long)MAX(1, info.cpuCores),
                      [KMFormatters formatBytes:(double)info.memTotal decimals:0],
                      info.regionCode,
                      info.virtualization.length > 0 ? [NSString stringWithFormat:@" · %@", info.virtualization] : @""];
    [theme.textMuted setFill];
    [spec drawInRect:CGRectMake(left, y, innerW, 14.0f)
            withFont:[KMTheme regularFont:10.5f]
       lineBreakMode:NSLineBreakByTruncatingTail];
    y += 17.0f;

    // Hairline
    CGContextSetFillColorWithColor(ctx, theme.hairlineColor.CGColor);
    CGContextFillRect(ctx, CGRectMake(left, y, innerW, 1.0f));
    y += 7.0f;

    if (online && st) {
        // 3. 2x2 Aqua Vital Meters: CPU, RAM, Disk, Load
        CGFloat colGap = 12.0f;
        CGFloat colW = (innerW - colGap) * 0.5f;
        double cpuPct = st.cpu;
        double ramPct = [st ramPercentWithFallback:info.memTotal];
        double diskPct = [st diskPercentWithFallback:info.diskTotal];
        double loadPct = MIN(100.0, st.load1 * 25.0);

        [self drawVitalBarAtX:left y:y width:colW
                        label:@"处理器"
                        value:[KMFormatters formatPercent:cpuPct decimals:1]
                      percent:cpuPct
                        color:[KMTheme usageColorForPercent:cpuPct]
                        theme:theme ctx:ctx];

        [self drawVitalBarAtX:left + colW + colGap y:y width:colW
                        label:@"内存"
                        value:[KMFormatters formatPercent:ramPct decimals:1]
                      percent:ramPct
                        color:[KMTheme usageColorForPercent:ramPct]
                        theme:theme ctx:ctx];
        y += 28.0f;

        [self drawVitalBarAtX:left y:y width:colW
                        label:@"磁盘"
                        value:[KMFormatters formatPercent:diskPct decimals:1]
                      percent:diskPct
                        color:[KMTheme usageColorForPercent:diskPct]
                        theme:theme ctx:ctx];

        [self drawVitalBarAtX:left + colW + colGap y:y width:colW
                        label:@"负载"
                        value:[NSString stringWithFormat:@"%.2f", st.load1]
                      percent:loadPct
                        color:theme.blueColor
                        theme:theme ctx:ctx];
        y += 30.0f;

        // 4. Recessed Speed & 14-LED Activity Meter Well
        CGRect speedWell = CGRectMake(left, y, innerW, 28.0f);
        [KMTheme drawRecessedWellInRect:speedWell context:ctx theme:theme radius:6.0f];

        UIFont *mono = [KMTheme monoBoldFont:11.0f];
        NSString *upStr = [NSString stringWithFormat:@"▲ %@", [KMFormatters formatCompactSpeed:(double)st.netOut]];
        NSString *downStr = [NSString stringWithFormat:@"▼ %@", [KMFormatters formatCompactSpeed:(double)st.netIn]];
        [theme.greenColor setFill];
        [upStr drawInRect:CGRectMake(speedWell.origin.x + 8.0f, speedWell.origin.y + 6.0f, 88.0f, 16.0f)
                 withFont:mono lineBreakMode:NSLineBreakByTruncatingTail];
        [theme.amberColor setFill];
        [downStr drawInRect:CGRectMake(speedWell.origin.x + 94.0f, speedWell.origin.y + 6.0f, 88.0f, 16.0f)
                   withFont:mono lineBreakMode:NSLineBreakByTruncatingTail];

        // 14-dot LED speed activity meter on the right of the well
        double totalSpeed = (double)(st.netIn + st.netOut);
        NSInteger activeLeds = 0;
        if (totalSpeed > 512.0) {
            double lg = log10(totalSpeed / 1024.0); // 1KB=0, 1MB=3, 100MB=5
            activeLeds = (NSInteger)lround(MAX(1.0, MIN(14.0, (lg + 0.5) * 2.5)));
        }
        CGFloat ledStep = 6.5f;
        CGFloat ledsStartX = CGRectGetMaxX(speedWell) - 8.0f - (14 * ledStep) + 2.0f;
        if (ledsStartX > speedWell.origin.x + 178.0f) {
            CGFloat ledY = CGRectGetMidY(speedWell);
            for (int i = 0; i < 14; i++) {
                BOOL lit = (i < activeLeds);
                UIColor *c = (i >= 11) ? theme.redColor : ((i >= 8) ? theme.amberColor : theme.greenColor);
                CGFloat cx = ledsStartX + i * ledStep;
                if (lit) {
                    [c setFill];
                    CGContextFillEllipseInRect(ctx, CGRectMake(cx - 2.0f, ledY - 3.5f, 4.0f, 7.0f));
                } else {
                    [[UIColor colorWithWhite:(theme.isDark ? 1.0f : 0.0f) alpha:0.12f] setFill];
                    CGContextFillEllipseInRect(ctx, CGRectMake(cx - 1.8f, ledY - 3.0f, 3.6f, 6.0f));
                }
            }
        }
        y += 34.0f;
    } else {
        // Offline recessed banner
        CGRect offBox = CGRectMake(left, y, innerW, 40.0f);
        [KMTheme drawRecessedWellInRect:offBox context:ctx theme:theme radius:6.0f];
        [theme.redColor setFill];
        [@"主机离线 · 等待探针上报" drawInRect:CGRectMake(offBox.origin.x + 10.0f, offBox.origin.y + 11.0f, offBox.size.width - 20.0f, 18.0f)
                                   withFont:[KMTheme boldFont:12.5f]
                              lineBreakMode:NSLineBreakByTruncatingTail
                                  alignment:NSTextAlignmentCenter];
        y += 46.0f;
    }

    // 5. Cumulative / Quota Traffic + 22-Segment Tube
    if (st) {
        int64_t used = [KMFormatters computeUsedTrafficUp:st.netTotalUp down:st.netTotalDown limitType:info.trafficLimitType];
        NSString *cumStr = [NSString stringWithFormat:@"总流 ▲%@ ▼%@",
                            [KMFormatters formatBytes:(double)st.netTotalUp decimals:1],
                            [KMFormatters formatBytes:(double)st.netTotalDown decimals:1]];
        [theme.textSecondary setFill];
        [cumStr drawInRect:CGRectMake(left, y, innerW * 0.60f, 14.0f)
                  withFont:[KMTheme regularFont:10.5f]
             lineBreakMode:NSLineBreakByTruncatingTail];

        NSString *rightStat = @"";
        UIColor *rightCol = theme.textMuted;
        if (info.trafficLimit > 0) {
            double pct = self.bundle.trafficPct;
            rightStat = [NSString stringWithFormat:@"配额 %.0f%%", pct];
            rightCol = [KMTheme usageColorForPercent:pct];
        } else if (self.todayTraffic) {
            rightStat = [NSString stringWithFormat:@"今日 %@", [KMFormatters formatBytes:(double)self.todayTraffic.totalBytes decimals:1]];
            rightCol = theme.blueColor;
        } else {
            rightStat = [KMFormatters formatBytes:(double)used decimals:1];
        }
        [rightCol setFill];
        [rightStat drawInRect:CGRectMake(left + innerW * 0.56f, y, innerW * 0.44f, 14.0f)
                     withFont:[KMTheme boldFont:10.5f]
                lineBreakMode:NSLineBreakByTruncatingTail
                    alignment:NSTextAlignmentRight];
        y += 16.0f;

        if (info.trafficLimit > 0) {
            CGRect segWell = CGRectMake(left, y, innerW, 10.0f);
            [KMTheme drawRecessedWellInRect:segWell context:ctx theme:theme radius:4.0f];
            NSInteger totalSegs = 22;
            NSInteger filledSegs = (NSInteger)lround((MAX(0.0, MIN(100.0, self.bundle.trafficPct)) / 100.0) * totalSegs);
            CGFloat pad = 3.0f;
            CGFloat gap = 2.0f;
            CGFloat segW = (innerW - pad * 2.0f - (totalSegs - 1) * gap) / totalSegs;
            UIColor *segColor = [KMTheme usageColorForPercent:self.bundle.trafficPct];
            for (NSInteger s = 0; s < totalSegs; s++) {
                CGRect sr = CGRectMake(left + pad + s * (segW + gap), y + 2.5f, segW, 5.0f);
                if (s < filledSegs) {
                    [segColor setFill];
                } else {
                    [[UIColor colorWithWhite:(theme.isDark ? 1.0f : 0.0f) alpha:0.10f] setFill];
                }
                CGContextFillRect(ctx, sr);
            }
            y += 15.0f;
        }
    }

    // 6. Ping Stat Row (up to 3 carriers)
    if (online && st && st.ping.count > 0) {
        NSArray *keys = [[st.ping allKeys] sortedArrayUsingSelector:@selector(compare:)];
        NSInteger showCount = MIN(3, (NSInteger)keys.count);
        CGFloat pillGap = 6.0f;
        CGFloat pillW = (innerW - (showCount - 1) * pillGap) / (CGFloat)showCount;
        for (NSInteger i = 0; i < showCount; i++) {
            KMPingStat *ps = st.ping[keys[(NSUInteger)i]];
            CGRect pr = CGRectMake(left + i * (pillW + pillGap), y, pillW, 20.0f);
            [KMTheme drawRecessedWellInRect:pr context:ctx theme:theme radius:5.0f];
            UIColor *pc = [KMTheme pingColorForName:ps.name index:i];
            [KMTheme drawGlowLEDAtCenter:CGPointMake(pr.origin.x + 8.0f, CGRectGetMidY(pr))
                                  radius:2.8f color:pc active:YES context:ctx];
            NSString *pingText = [NSString stringWithFormat:@"%@ %ldms%@",
                                  ps.name.length > 4 ? [ps.name substringToIndex:4] : ps.name,
                                  (long)ps.latest,
                                  ps.loss > 0.5 ? [NSString stringWithFormat:@" %.0f%%", ps.loss] : @""];
            [(ps.loss >= 5.0 ? theme.redColor : theme.textPrimary) setFill];
            [pingText drawInRect:CGRectMake(pr.origin.x + 14.0f, pr.origin.y + 3.0f, pr.size.width - 17.0f, 14.0f)
                        withFont:[KMTheme regularFont:10.0f]
                   lineBreakMode:NSLineBreakByTruncatingTail];
        }
        y += 25.0f;
    }

    // 7. Etched Footer: Uptime + Expiry badge
    CGContextSetFillColorWithColor(ctx, theme.hairlineColor.CGColor);
    CGContextFillRect(ctx, CGRectMake(left, y, innerW, 1.0f));
    y += 5.0f;

    NSString *upText = (online && st) ? [NSString stringWithFormat:@"运行 %@", [KMFormatters formatUptime:st.uptime]]
                                      : @"离线状态";
    [(online ? theme.textSecondary : theme.redColor) setFill];
    [upText drawInRect:CGRectMake(left, y, innerW * 0.5f, 14.0f)
              withFont:[KMTheme regularFont:10.5f]
         lineBreakMode:NSLineBreakByTruncatingTail];

    BOOL hasExp = NO;
    NSInteger expDays = [KMFormatters daysUntilExpiry:info.expiredAt hasDate:&hasExp];
    NSString *expLabel = [KMFormatters formatExpiryLabel:info.expiredAt autoRenewal:info.autoRenewal];
    UIColor *expCol = theme.textMuted;
    if (hasExp && !info.autoRenewal) {
        if (expDays <= 0) expCol = theme.redColor;
        else if (expDays <= 7) expCol = theme.amberColor;
    }
    [expCol setFill];
    [expLabel drawInRect:CGRectMake(left + innerW * 0.45f, y, innerW * 0.55f, 14.0f)
                withFont:[KMTheme boldFont:10.5f]
           lineBreakMode:NSLineBreakByTruncatingTail
               alignment:NSTextAlignmentRight];
}

- (void)drawVitalBarAtX:(CGFloat)x
                      y:(CGFloat)y
                  width:(CGFloat)w
                  label:(NSString *)label
                  value:(NSString *)value
                percent:(double)pct
                  color:(UIColor *)color
                  theme:(KMTheme *)theme
                    ctx:(CGContextRef)ctx {
    [theme.textSecondary setFill];
    [label drawInRect:CGRectMake(x, y, w * 0.48f, 14.0f)
             withFont:[KMTheme regularFont:11.0f]
        lineBreakMode:NSLineBreakByTruncatingTail];

    [theme.textPrimary setFill];
    [value drawInRect:CGRectMake(x + w * 0.40f, y, w * 0.60f, 14.0f)
             withFont:[KMTheme monoBoldFont:11.0f]
        lineBreakMode:NSLineBreakByTruncatingTail
            alignment:NSTextAlignmentRight];

    [KMTheme drawAquaProgressInRect:CGRectMake(x, y + 15.0f, w, 9.0f)
                            percent:pct
                          fillColor:color
                              theme:theme
                            context:ctx];
}

@end

@interface KMServerCardCell ()
@property (nonatomic, strong) KMServerCardCanvasView *canvasView;
@property (nonatomic, strong) UIButton *todayTrafficButton;
@property (nonatomic, strong) KMNodeInfo *currentNode;
@end

@implementation KMServerCardCell

+ (CGFloat)heightForBundle:(KMNodeBundle *)bundle
              todayTraffic:(KMNodeDailyTraffic *)todayTraffic
                     width:(CGFloat)width {
    if (!bundle || !bundle.info) return 120.0f;
    BOOL online = bundle.isOnline && bundle.status != nil;
    CGFloat h = 10.0f; // card top padding + outer top margin
    h += 10.0f; // top inner padding
    h += 24.0f; // header
    h += 17.0f; // spec
    h += 8.0f;  // hairline
    h += online ? (28.0f + 30.0f + 34.0f) : 46.0f; // vitals + speed OR offline
    if (bundle.status) {
        h += 16.0f; // cum traffic text
        if (bundle.info.trafficLimit > 0) h += 15.0f; // 22-segment bar
    }
    if (online && bundle.status && bundle.status.ping.count > 0) {
        h += 25.0f;
    }
    h += 24.0f; // footer + bottom margin
    return h;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = [UIColor clearColor];
    self.contentView.backgroundColor = [UIColor clearColor];

    _canvasView = [[KMServerCardCanvasView alloc] initWithFrame:self.contentView.bounds];
    _canvasView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.contentView addSubview:_canvasView];

    _todayTrafficButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _todayTrafficButton.titleLabel.font = [KMTheme boldFont:10.0f];
    [_todayTrafficButton addTarget:self action:@selector(trafficTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_todayTrafficButton];

    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _canvasView.frame = self.contentView.bounds;
    CGFloat w = self.contentView.bounds.size.width;
    _todayTrafficButton.frame = CGRectMake(w - 48.0f, 13.0f, 28.0f, 22.0f);
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _currentNode = nil;
    _canvasView.bundle = nil;
    _canvasView.todayTraffic = nil;
    _onTodayTrafficTapped = nil;
}

- (void)configureWithBundle:(KMNodeBundle *)bundle todayTraffic:(KMNodeDailyTraffic *)todayTraffic {
    _currentNode = bundle.info;
    _canvasView.bundle = bundle;
    _canvasView.todayTraffic = todayTraffic;
    [_canvasView setNeedsDisplay];

    KMTheme *theme = [KMTheme current];
    UIImage *bg = [theme glossyButtonImageWithTopColor:theme.cardTopColor
                                           bottomColor:theme.cardBottomColor
                                           borderColor:theme.cardBorderColor
                                                radius:5.0f];
    [_todayTrafficButton setBackgroundImage:bg forState:UIControlStateNormal];
    [_todayTrafficButton setTitle:@"峰" forState:UIControlStateNormal];
    [_todayTrafficButton setTitleColor:theme.blueColor forState:UIControlStateNormal];
}

- (void)trafficTapped {
    if (self.onTodayTrafficTapped && self.currentNode) {
        self.onTodayTrafficTapped(self.currentNode);
    }
}

@end
