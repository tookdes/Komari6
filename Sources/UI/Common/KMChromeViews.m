#import "KMChromeViews.h"
#import "KMTheme.h"
#import "KMFlagBadge.h"
#import "KMFormatters.h"
#import "KMCompat.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

@interface KMNavTitleView ()
@property (nonatomic, strong) UILabel *titleLbl;
@property (nonatomic, strong) UILabel *subtitleLbl;
@property (nonatomic, strong) UIView *dotView;
@end

@implementation KMNavTitleView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.16f];
    self.layer.cornerRadius = 6.0f;
    self.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.18f].CGColor;
    self.layer.borderWidth = 0.8f;

    _titleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLbl.backgroundColor = [UIColor clearColor];
    _titleLbl.textColor = [UIColor whiteColor];
    _titleLbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.6f];
    _titleLbl.shadowOffset = CGSizeMake(0, -1);
    _titleLbl.font = [KMTheme boldFont:14.0f];
    _titleLbl.textAlignment = NSTextAlignmentCenter;
    _titleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    _titleLbl.userInteractionEnabled = NO;
    [self addSubview:_titleLbl];

    _dotView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 6, 6)];
    _dotView.layer.cornerRadius = 3.0f;
    _dotView.userInteractionEnabled = NO;
    [self addSubview:_dotView];

    _subtitleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
    _subtitleLbl.backgroundColor = [UIColor clearColor];
    _subtitleLbl.textColor = [UIColor colorWithWhite:0.92f alpha:0.95f];
    _subtitleLbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.55f];
    _subtitleLbl.shadowOffset = CGSizeMake(0, -0.5f);
    _subtitleLbl.font = [KMTheme regularFont:10.0f];
    _subtitleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    _subtitleLbl.userInteractionEnabled = NO;
    [self addSubview:_subtitleLbl];

    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    _titleLbl.frame = CGRectMake(8, 2, w - 16, 17);

    CGSize subSize = [_subtitleLbl.text sizeWithFont:_subtitleLbl.font
                                            forWidth:w - 22
                                       lineBreakMode:NSLineBreakByTruncatingTail];
    CGFloat totalSubW = 6.0f + 4.0f + subSize.width;
    CGFloat startX = MAX(6.0f, floorf((w - totalSubW) * 0.5f));
    _dotView.frame = CGRectMake(startX, 22, 6, 6);
    _subtitleLbl.frame = CGRectMake(startX + 10.0f, 18, MIN(subSize.width + 2, w - startX - 12), 14);
}

- (void)updateWithTitle:(NSString *)title subtitle:(NSString *)subtitle dotColor:(UIColor *)dotColor {
    NSString *display = title.length > 0 ? title : @"Komari 面板";
    _titleLbl.text = [display stringByAppendingString:@" ▾"];
    _subtitleLbl.text = subtitle ?: @"";
    _dotView.backgroundColor = dotColor ?: [UIColor colorWithRed:0.2f green:0.9f blue:0.6f alpha:1.0f];
    [self setNeedsLayout];
}

@end

@interface KMStatusPillView ()
@property (nonatomic, strong) UIView *ledDot;
@property (nonatomic, strong) UILabel *textLbl;
@end

@implementation KMStatusPillView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor clearColor];
    self.opaque = NO;

    _ledDot = [[UIView alloc] initWithFrame:CGRectMake(9, 7, 7, 7)];
    _ledDot.layer.cornerRadius = 3.5f;
    [self addSubview:_ledDot];

    _textLbl = [[UILabel alloc] initWithFrame:CGRectZero];
    _textLbl.backgroundColor = [UIColor clearColor];
    _textLbl.font = [KMTheme boldFont:11.0f];
    [self addSubview:_textLbl];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _ledDot.frame = CGRectMake(8, floorf((self.bounds.size.height - 7.0f) * 0.5f), 7, 7);
    _textLbl.frame = CGRectMake(19, 0, self.bounds.size.width - 26, self.bounds.size.height);
}

- (void)updateWithText:(NSString *)text dotColor:(UIColor *)dotColor {
    _textLbl.text = text ?: @"";
    _textLbl.textColor = [KMTheme current].textSecondary;
    _ledDot.backgroundColor = dotColor ?: [KMTheme current].greenColor;
    [self setNeedsDisplay];
    [self setNeedsLayout];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [KMTheme drawRecessedWellInRect:self.bounds context:ctx theme:[KMTheme current] radius:self.bounds.size.height * 0.5f];
}

@end

@interface KMRegionFilterStrip ()
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, copy) NSString *selectedRegion;
@property (nonatomic, assign) BOOL offlineOnly;
@end

@implementation KMRegionFilterStrip

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor clearColor];
    _scrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
    _scrollView.showsHorizontalScrollIndicator = NO;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.alwaysBounceHorizontal = YES;
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_scrollView];
    return self;
}

- (UIButton *)buildChipWithTitle:(NSString *)title
                      regionCode:(NSString *)regionCode
                        selected:(BOOL)selected
                           alert:(BOOL)alert
                             tag:(NSInteger)tag {
    KMTheme *theme = [KMTheme current];
    UIFont *font = [KMTheme boldFont:11.5f];
    CGSize ts = [title sizeWithFont:font];
    BOOL hasFlag = (regionCode.length > 0);
    CGFloat w = 10.0f + (hasFlag ? 22.0f : 0.0f) + ts.width + 10.0f;
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(0, 4, w, 26);
    btn.tag = tag;

    UIColor *top = selected ? (alert ? [UIColor colorWithRed:0.88f green:0.25f blue:0.32f alpha:1.0f]
                                     : [UIColor colorWithRed:0.15f green:0.55f blue:0.92f alpha:1.0f])
                            : theme.cardTopColor;
    UIColor *bot = selected ? (alert ? [UIColor colorWithRed:0.65f green:0.12f blue:0.18f alpha:1.0f]
                                     : theme.accentDarkColor)
                            : theme.cardBottomColor;
    UIColor *bdr = selected ? (alert ? [UIColor colorWithRed:0.45f green:0.08f blue:0.12f alpha:1.0f]
                                     : theme.accentDarkColor)
                            : theme.cardBorderColor;
    UIImage *bg = [theme glossyButtonImageWithTopColor:top bottomColor:bot borderColor:bdr radius:13.0f];
    [btn setBackgroundImage:bg forState:UIControlStateNormal];

    if (hasFlag) {
        KMFlagBadgeView *flag = [[KMFlagBadgeView alloc] initWithFrame:CGRectMake(7, 7, 17, 12)];
        flag.regionCode = regionCode;
        flag.userInteractionEnabled = NO;
        [btn addSubview:flag];
        btn.contentEdgeInsets = UIEdgeInsetsMake(0, 20, 0, 0);
    }

    btn.titleLabel.font = font;
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:selected ? [UIColor whiteColor] : theme.textPrimary forState:UIControlStateNormal];
    if (selected) {
        [btn setTitleShadowColor:[UIColor colorWithWhite:0 alpha:0.4f] forState:UIControlStateNormal];
        btn.titleLabel.shadowOffset = CGSizeMake(0, -0.5f);
    }
    return btn;
}

- (void)updateWithRegions:(NSArray *)sortedRegions
               totalCount:(NSInteger)totalCount
             offlineCount:(NSInteger)offlineCount
           selectedRegion:(NSString *)selectedRegion
              offlineOnly:(BOOL)offlineOnly {
    _selectedRegion = [selectedRegion copy];
    _offlineOnly = offlineOnly;

    for (UIView *v in _scrollView.subviews) [v removeFromSuperview];

    CGFloat x = 10.0f;
    // 1. All chip
    NSString *allTitle = [NSString stringWithFormat:@"全部 %ld", (long)totalCount];
    UIButton *allBtn = [self buildChipWithTitle:allTitle
                                     regionCode:nil
                                       selected:(!offlineOnly && selectedRegion.length == 0)
                                          alert:NO
                                            tag:-1];
    allBtn.frame = CGRectMake(x, 4, allBtn.frame.size.width, 26);
    [allBtn addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_scrollView addSubview:allBtn];
    x += allBtn.frame.size.width + 6.0f;

    // 2. Offline chip if any offline
    if (offlineCount > 0) {
        NSString *offTitle = [NSString stringWithFormat:@"离线 %ld", (long)offlineCount];
        UIButton *offBtn = [self buildChipWithTitle:offTitle
                                         regionCode:nil
                                           selected:offlineOnly
                                              alert:YES
                                                tag:-2];
        offBtn.frame = CGRectMake(x, 4, offBtn.frame.size.width, 26);
        [offBtn addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:offBtn];
        x += offBtn.frame.size.width + 6.0f;
    }

    // 3. Region chips
    for (NSInteger i = 0; i < (NSInteger)sortedRegions.count; i++) {
        NSDictionary *item = sortedRegions[i];
        NSString *code = KMSafeStringOrEmpty(item[@"code"]);
        NSInteger count = KMSafeInt(item[@"count"], 0);
        NSString *title = [NSString stringWithFormat:@"%@ %ld", code, (long)count];
        BOOL sel = (!offlineOnly && [selectedRegion isEqualToString:code]);
        UIButton *btn = [self buildChipWithTitle:title regionCode:code selected:sel alert:NO tag:i];
        btn.frame = CGRectMake(x, 4, btn.frame.size.width, 26);
        objc_setAssociatedObject(btn, "regionCode", code, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [btn addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:btn];
        x += btn.frame.size.width + 6.0f;
    }

    _scrollView.contentSize = CGSizeMake(MAX(x + 4.0f, self.bounds.size.width), 34.0f);
}

- (void)chipTapped:(UIButton *)sender {
    if (!self.onSelectFilter) return;
    if (sender.tag == -1) {
        self.onSelectFilter(nil, NO);
    } else if (sender.tag == -2) {
        self.onSelectFilter(nil, YES);
    } else {
        NSString *code = objc_getAssociatedObject(sender, "regionCode");
        self.onSelectFilter(code, NO);
    }
}

@end

@implementation KMGlossyButton

+ (instancetype)buttonWithTitle:(NSString *)title style:(KMGlossyButtonStyle)style {
    KMGlossyButton *btn = [KMGlossyButton buttonWithType:UIButtonTypeCustom];
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [KMTheme boldFont:14.0f];
    btn.titleLabel.shadowOffset = CGSizeMake(0, -1);
    [btn applyStyle:style];
    return btn;
}

- (void)applyStyle:(KMGlossyButtonStyle)style {
    KMTheme *theme = [KMTheme current];
    UIColor *top = nil, *bot = nil, *bdr = nil, *txt = [UIColor whiteColor], *shd = [UIColor colorWithWhite:0 alpha:0.45f];
    switch (style) {
        case KMGlossyButtonStyleCobalt:
            top = [UIColor colorWithRed:0.24f green:0.58f blue:0.95f alpha:1.0f];
            bot = [UIColor colorWithRed:0.10f green:0.35f blue:0.72f alpha:1.0f];
            bdr = [UIColor colorWithRed:0.06f green:0.22f blue:0.50f alpha:1.0f];
            break;
        case KMGlossyButtonStyleEmerald:
            top = [UIColor colorWithRed:0.18f green:0.74f blue:0.52f alpha:1.0f];
            bot = [UIColor colorWithRed:0.07f green:0.46f blue:0.31f alpha:1.0f];
            bdr = [UIColor colorWithRed:0.04f green:0.30f blue:0.20f alpha:1.0f];
            break;
        case KMGlossyButtonStyleRuby:
            top = [UIColor colorWithRed:0.90f green:0.28f blue:0.34f alpha:1.0f];
            bot = [UIColor colorWithRed:0.65f green:0.12f blue:0.18f alpha:1.0f];
            bdr = [UIColor colorWithRed:0.45f green:0.07f blue:0.11f alpha:1.0f];
            break;
        case KMGlossyButtonStyleSilver:
        default:
            top = theme.isDark ? [UIColor colorWithRed:0.28f green:0.33f blue:0.40f alpha:1.0f]
                               : [UIColor colorWithRed:0.99f green:0.99f blue:1.0f alpha:1.0f];
            bot = theme.isDark ? [UIColor colorWithRed:0.16f green:0.20f blue:0.26f alpha:1.0f]
                               : [UIColor colorWithRed:0.84f green:0.88f blue:0.93f alpha:1.0f];
            bdr = theme.cardBorderColor;
            txt = theme.textPrimary;
            shd = theme.isDark ? [UIColor colorWithWhite:0 alpha:0.5f] : [UIColor whiteColor];
            break;
    }

    UIImage *normal = [theme glossyButtonImageWithTopColor:top bottomColor:bot borderColor:bdr radius:8.0f];
    UIImage *down = [theme glossyButtonImageWithTopColor:bot bottomColor:top borderColor:bdr radius:8.0f];
    [self setBackgroundImage:normal forState:UIControlStateNormal];
    [self setBackgroundImage:down forState:UIControlStateHighlighted];
    [self setTitleColor:txt forState:UIControlStateNormal];
    [self setTitleShadowColor:shd forState:UIControlStateNormal];
}

@end
