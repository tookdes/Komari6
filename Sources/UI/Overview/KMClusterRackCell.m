#import "KMClusterRackCell.h"
#import "KMClusterStore.h"
#import "KMFormatters.h"
#import "KMTheme.h"

static const NSInteger kRackCols = 12;

@interface KMClusterRackCanvasView : UIView
@property (nonatomic, copy) void (^onTapIndex)(NSInteger index);
@end

@implementation KMClusterRackCanvasView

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
    NSArray *bundles = store.bundles;

    CGRect rack = CGRectMake(10.0f, 4.0f, self.bounds.size.width - 20.0f, self.bounds.size.height - 8.0f);
    // Anodized dark steel chassis regardless of light/dark theme for authentic rack look
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rack cornerRadius:10.0f];
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1.5f), 3.0f, [UIColor colorWithWhite:0 alpha:0.25f].CGColor);
    [[UIColor colorWithRed:0.09f green:0.11f blue:0.15f alpha:1.0f] setFill];
    [path fill];
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);

    [path addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *gradCols = @[
        (id)[UIColor colorWithRed:0.16f green:0.19f blue:0.24f alpha:1.0f].CGColor,
        (id)[UIColor colorWithRed:0.10f green:0.12f blue:0.16f alpha:1.0f].CGColor
    ];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)gradCols, NULL);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, CGRectGetMinY(rack)), CGPointMake(0, CGRectGetMaxY(rack)), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // Metallic top bevel highlight
    [[UIColor colorWithWhite:1.0f alpha:0.18f] setFill];
    CGContextFillRect(ctx, CGRectMake(rack.origin.x, rack.origin.y + 0.5f, rack.size.width, 1.0f));
    CGContextRestoreGState(ctx);

    [[UIColor colorWithRed:0.04f green:0.05f blue:0.08f alpha:1.0f] setStroke];
    path.lineWidth = 1.0f;
    [path stroke];

    CGFloat left = rack.origin.x + 12.0f;
    CGFloat right = CGRectGetMaxX(rack) - 12.0f;
    CGFloat innerW = right - left;
    CGFloat y = rack.origin.y + 10.0f;

    // Header: Percentage readout + status badge + bandwidth lamp
    NSString *pctStr = [NSString stringWithFormat:@"%.1f%%", store.onlineRatio * 100.0];
    [[UIColor colorWithRed:0.22f green:0.90f blue:0.65f alpha:1.0f] setFill];
    [pctStr drawInRect:CGRectMake(left, y, 84.0f, 24.0f)
              withFont:[KMTheme monoBoldFont:20.0f]
         lineBreakMode:NSLineBreakByTruncatingTail];

    NSString *ratioSub = [NSString stringWithFormat:@"机柜矩阵 · %ld/%ld 在线",
                          (long)store.onlineCount, (long)store.totalCount];
    [[UIColor colorWithWhite:0.78f alpha:1.0f] setFill];
    [ratioSub drawInRect:CGRectMake(left + 84.0f, y + 4.0f, innerW - 160.0f, 16.0f)
                withFont:[KMTheme boldFont:11.0f]
           lineBreakMode:NSLineBreakByTruncatingTail];

    // Right rating lamp pill
    NSString *bwRating = [KMFormatters bandwidthRatingLabel:(double)(store.totalNetIn + store.totalNetOut)];
    if (store.offlineCount > 0) {
        bwRating = [NSString stringWithFormat:@"%ld 离线", (long)store.offlineCount];
    }
    CGRect lamp = CGRectMake(right - 74.0f, y + 2.0f, 74.0f, 20.0f);
    [[UIColor colorWithWhite:0.0f alpha:0.35f] setFill];
    UIBezierPath *lp = [UIBezierPath bezierPathWithRoundedRect:lamp cornerRadius:10.0f];
    [lp fill];
    [(store.offlineCount > 0 ? theme.redColor : theme.cyanColor) setStroke];
    lp.lineWidth = 0.8f;
    [lp stroke];
    [(store.offlineCount > 0 ? [UIColor colorWithRed:1.0f green:0.45f blue:0.50f alpha:1.0f]
                             : [UIColor colorWithRed:0.45f green:0.92f blue:0.98f alpha:1.0f]) setFill];
    [bwRating drawInRect:CGRectMake(lamp.origin.x + 4.0f, lamp.origin.y + 3.0f, lamp.size.width - 8.0f, 14.0f)
                withFont:[KMTheme boldFont:10.0f]
           lineBreakMode:NSLineBreakByTruncatingTail
               alignment:NSTextAlignmentCenter];

    y += 30.0f;

    // 12-column spherical LED matrix inside recessed dark slot
    NSInteger slots = MAX(24, ((NSInteger)bundles.count + kRackCols - 1) / kRackCols * kRackCols);
    NSInteger rows = slots / kRackCols;
    CGFloat slotY = y;
    CGFloat stepX = innerW / (CGFloat)kRackCols;
    CGFloat rowH = 24.0f;

    for (NSInteger r = 0; r < rows; r++) {
        for (NSInteger c = 0; c < kRackCols; c++) {
            NSInteger idx = r * kRackCols + c;
            CGPoint center = CGPointMake(left + (c + 0.5f) * stepX, slotY + r * rowH + rowH * 0.5f);

            // Socket ring
            [[UIColor colorWithWhite:0.0f alpha:0.45f] setFill];
            CGContextFillEllipseInRect(ctx, CGRectMake(center.x - 7.5f, center.y - 7.5f, 15.0f, 15.0f));
            [[UIColor colorWithWhite:1.0f alpha:0.09f] setStroke];
            CGContextStrokeEllipseInRect(ctx, CGRectMake(center.x - 7.5f, center.y - 7.5f, 15.0f, 15.0f));

            if (idx < (NSInteger)bundles.count) {
                KMNodeBundle *b = bundles[(NSUInteger)idx];
                KMNodeStatus *st = b.status;
                UIColor *ledCol = nil;
                if (!b.isOnline || !st) {
                    ledCol = [UIColor colorWithRed:0.95f green:0.24f blue:0.32f alpha:1.0f];
                } else if (st.cpu >= 80.0 || (st.netIn + st.netOut) >= 10 * 1024 * 1024) {
                    ledCol = [UIColor colorWithRed:1.0f green:0.74f blue:0.20f alpha:1.0f];
                } else if ((st.netIn + st.netOut) >= 512 * 1024) {
                    ledCol = [UIColor colorWithRed:0.24f green:0.84f blue:0.96f alpha:1.0f];
                } else {
                    ledCol = [UIColor colorWithRed:0.18f green:0.88f blue:0.60f alpha:1.0f];
                }
                [KMTheme drawGlowLEDAtCenter:center radius:5.2f color:ledCol active:YES context:ctx];
            } else {
                // Empty dark bulb
                [[UIColor colorWithRed:0.14f green:0.17f blue:0.21f alpha:1.0f] setFill];
                CGContextFillEllipseInRect(ctx, CGRectMake(center.x - 4.5f, center.y - 4.5f, 9.0f, 9.0f));
            }
        }
    }

    // Legend & hint line at bottom
    CGFloat footerY = CGRectGetMaxY(rack) - 20.0f;
    [[UIColor colorWithWhite:0.60f alpha:1.0f] setFill];
    [@"● 正常  ● 活跃  ● 高负载  ● 离线 · 点按节点灯珠查看详情"
        drawInRect:CGRectMake(left, footerY, innerW, 14.0f)
          withFont:[KMTheme regularFont:9.5f]
     lineBreakMode:NSLineBreakByTruncatingTail];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];
    UITouch *touch = [touches anyObject];
    if (!touch || !self.onTapIndex) return;
    CGPoint pt = [touch locationInView:self];

    CGRect rack = CGRectMake(10.0f, 4.0f, self.bounds.size.width - 20.0f, self.bounds.size.height - 8.0f);
    CGFloat left = rack.origin.x + 12.0f;
    CGFloat right = CGRectGetMaxX(rack) - 12.0f;
    CGFloat innerW = right - left;
    CGFloat slotY = rack.origin.y + 40.0f;
    CGFloat stepX = innerW / (CGFloat)kRackCols;
    CGFloat rowH = 24.0f;

    if (pt.x < left || pt.x > right || pt.y < slotY) return;
    NSInteger col = (NSInteger)floor((pt.x - left) / stepX);
    NSInteger row = (NSInteger)floor((pt.y - slotY) / rowH);
    if (col < 0 || col >= kRackCols || row < 0) return;

    NSInteger idx = row * kRackCols + col;
    NSArray *bundles = [KMClusterStore sharedStore].bundles;
    if (idx >= 0 && idx < (NSInteger)bundles.count) {
        self.onTapIndex(idx);
    }
}

@end

@interface KMClusterRackCell ()
@property (nonatomic, strong) KMClusterRackCanvasView *canvas;
@end

@implementation KMClusterRackCell

+ (CGFloat)heightForNodeCount:(NSInteger)nodeCount {
    NSInteger slots = MAX(24, (nodeCount + kRackCols - 1) / kRackCols * kRackCols);
    NSInteger rows = slots / kRackCols;
    return 8.0f + 40.0f + rows * 24.0f + 26.0f;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = [UIColor clearColor];
    self.contentView.backgroundColor = [UIColor clearColor];

    _canvas = [[KMClusterRackCanvasView alloc] initWithFrame:self.contentView.bounds];
    _canvas.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    __weak typeof(self) weakSelf = self;
    _canvas.onTapIndex = ^(NSInteger idx) {
        NSArray *bundles = [KMClusterStore sharedStore].bundles;
        if (idx >= 0 && idx < (NSInteger)bundles.count && weakSelf.onSelectNode) {
            KMNodeBundle *b = bundles[(NSUInteger)idx];
            if (b.info) weakSelf.onSelectNode(b.info);
        }
    };
    [self.contentView addSubview:_canvas];
    return self;
}

- (void)reloadFromStore {
    [_canvas setNeedsDisplay];
}

@end
