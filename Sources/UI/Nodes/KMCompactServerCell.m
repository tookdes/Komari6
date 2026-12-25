#import "KMCompactServerCell.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"
#import "KMFormatters.h"

@interface KMCompactCanvasView : UIView
@property (nonatomic, strong) KMNodeBundle *bundle;
@end

@implementation KMCompactCanvasView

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
    BOOL online = self.bundle.isOnline && st != nil;

    CGRect card = CGRectMake(10.0f, 3.0f, self.bounds.size.width - 20.0f, self.bounds.size.height - 6.0f);
    [KMTheme drawEmbossedPanelInRect:card context:ctx theme:theme radius:7.0f];

    CGFloat left = card.origin.x + 10.0f;
    CGFloat right = CGRectGetMaxX(card) - 10.0f;
    CGFloat innerW = right - left;

    [KMTheme drawGlowLEDAtCenter:CGPointMake(left + 4.0f, card.origin.y + 15.0f)
                          radius:3.5f
                           color:online ? theme.greenColor : theme.redColor
                          active:online
                         context:ctx];

    UIImage *flag = [KMFlagBadge flagImageForRegion:info.regionCode size:CGSizeMake(18.0f, 13.0f)];
    [flag drawInRect:CGRectMake(left + 12.0f, card.origin.y + 8.5f, 18.0f, 13.0f)];

    NSString *rightBadge = online ? [NSString stringWithFormat:@"在线 %@", [KMFormatters formatUptime:st.uptime]] : @"离线";
    [(online ? theme.textMuted : theme.redColor) setFill];
    [rightBadge drawInRect:CGRectMake(right - 84.0f, card.origin.y + 8.0f, 84.0f, 15.0f)
                  withFont:[KMTheme boldFont:10.5f]
             lineBreakMode:NSLineBreakByTruncatingTail
                 alignment:NSTextAlignmentRight];

    [theme.textPrimary setFill];
    NSString *name = info.name.length > 0 ? info.name : info.uuid;
    [name drawInRect:CGRectMake(left + 35.0f, card.origin.y + 6.5f, innerW - 35.0f - 86.0f, 17.0f)
            withFont:[KMTheme boldFont:13.0f]
       lineBreakMode:NSLineBreakByTruncatingTail];

    NSString *sub = online
        ? [NSString stringWithFormat:@"CPU %.0f%% · 内存 %.0f%% · ▲%@ ▼%@",
           st.cpu,
           [st ramPercentWithFallback:info.memTotal],
           [KMFormatters formatCompactSpeed:(double)st.netOut],
           [KMFormatters formatCompactSpeed:(double)st.netIn]]
        : [NSString stringWithFormat:@"%@ · %ldC · %@",
           info.regionCode, (long)MAX(1, info.cpuCores), [KMFormatters osMicroTag:info.os]];

    [theme.textSecondary setFill];
    [sub drawInRect:CGRectMake(left + 12.0f, card.origin.y + 27.0f, innerW - 14.0f, 14.0f)
           withFont:[KMTheme monoFont:10.5f]
      lineBreakMode:NSLineBreakByTruncatingTail];
}

@end

@interface KMCompactServerCell ()
@property (nonatomic, strong) KMCompactCanvasView *canvas;
@end

@implementation KMCompactServerCell

+ (CGFloat)rowHeight {
    return 54.0f;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = [UIColor clearColor];
    self.contentView.backgroundColor = [UIColor clearColor];
    _canvas = [[KMCompactCanvasView alloc] initWithFrame:self.contentView.bounds];
    _canvas.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.contentView addSubview:_canvas];
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _canvas.bundle = nil;
}

- (void)configureWithBundle:(KMNodeBundle *)bundle {
    _canvas.bundle = bundle;
    [_canvas setNeedsDisplay];
}

@end
