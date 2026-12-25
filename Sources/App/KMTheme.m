#import "KMTheme.h"
#import "KMClusterStore.h"
#import "KMCompat.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *KMRGB(uint32_t hex) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0f
                           green:((hex >> 8) & 0xFF) / 255.0f
                            blue:(hex & 0xFF) / 255.0f
                           alpha:1.0f];
}

static UIColor *KMRGBA(uint32_t hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0f
                           green:((hex >> 8) & 0xFF) / 255.0f
                            blue:(hex & 0xFF) / 255.0f
                           alpha:alpha];
}

@interface KMTheme ()
@property (nonatomic, assign, readwrite) KMSkinType skin;
@property (nonatomic, assign, readwrite) BOOL isDark;
@property (nonatomic, strong, readwrite) UIColor *canvasColor;
@property (nonatomic, strong, readwrite) UIColor *cardTopColor;
@property (nonatomic, strong, readwrite) UIColor *cardBottomColor;
@property (nonatomic, strong, readwrite) UIColor *cardBorderColor;
@property (nonatomic, strong, readwrite) UIColor *cardInnerHighlightColor;
@property (nonatomic, strong, readwrite) UIColor *wellTopColor;
@property (nonatomic, strong, readwrite) UIColor *wellBottomColor;
@property (nonatomic, strong, readwrite) UIColor *wellBorderColor;
@property (nonatomic, strong, readwrite) UIColor *textPrimary;
@property (nonatomic, strong, readwrite) UIColor *textSecondary;
@property (nonatomic, strong, readwrite) UIColor *textMuted;
@property (nonatomic, strong, readwrite) UIColor *hairlineColor;
@property (nonatomic, strong, readwrite) UIColor *navTintColor;
@property (nonatomic, strong, readwrite) UIColor *navBarTopColor;
@property (nonatomic, strong, readwrite) UIColor *navBarBottomColor;
@property (nonatomic, strong, readwrite) UIColor *accentColor;
@property (nonatomic, strong, readwrite) UIColor *accentDarkColor;
@property (nonatomic, strong, readwrite) UIColor *greenColor;
@property (nonatomic, strong, readwrite) UIColor *amberColor;
@property (nonatomic, strong, readwrite) UIColor *redColor;
@property (nonatomic, strong, readwrite) UIColor *blueColor;
@property (nonatomic, strong, readwrite) UIColor *purpleColor;
@property (nonatomic, strong, readwrite) UIColor *cyanColor;
@property (nonatomic, strong) UIImage *cachedNavImage;
@property (nonatomic, strong) UIImage *cachedTabImage;
@end

@implementation KMTheme

+ (instancetype)current {
    KMSkinType skin = [KMClusterStore sharedStore].settings.skin;
    return [self themeForSkin:skin];
}

+ (instancetype)themeForSkin:(KMSkinType)skin {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSMutableDictionary alloc] init];
    });
    @synchronized (cache) {
        NSNumber *key = @(skin);
        KMTheme *existing = cache[key];
        if (!existing) {
            existing = [[KMTheme alloc] initWithSkin:skin];
            cache[key] = existing;
        }
        return existing;
    }
}

+ (UIImage *)patternImageForSkin:(KMSkinType)skin {
    CGFloat w = 32.0f;
    CGFloat h = 32.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(w, h), YES, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    if (skin == KMSkinDarkRack) {
        [KMRGB(0x141820) setFill];
        CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
        // Subtle anodized aluminum micro-grain & pinholes
        CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.025f).CGColor);
        for (int y = 0; y < 32; y += 2) {
            CGContextFillRect(ctx, CGRectMake(0, y, w, 0.5f));
        }
        CGContextSetFillColorWithColor(ctx, KMRGBA(0x000000, 0.25f).CGColor);
        for (int y = 1; y < 32; y += 4) {
            for (int x = (y % 8 == 1 ? 2 : 0); x < 32; x += 4) {
                CGContextFillRect(ctx, CGRectMake(x, y, 1.0f, 1.0f));
            }
        }
    } else if (skin == KMSkinEmeraldLinen) {
        [KMRGB(0xD5E1DD) setFill];
        CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
        CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.16f).CGColor);
        for (int i = 0; i < 32; i += 4) {
            CGContextFillRect(ctx, CGRectMake(0, i, w, 1.0f));
            CGContextFillRect(ctx, CGRectMake(i + 1, 0, 1.0f, h));
        }
        CGContextSetFillColorWithColor(ctx, KMRGBA(0x173B30, 0.05f).CGColor);
        for (int i = 2; i < 32; i += 4) {
            CGContextFillRect(ctx, CGRectMake(0, i, w, 1.0f));
        }
    } else {
        // Classic Brushed Silver / Steel Pinstripe Linen
        [KMRGB(0xDCE3EC) setFill];
        CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
        CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.24f).CGColor);
        for (int x = 0; x < 32; x += 6) {
            CGContextFillRect(ctx, CGRectMake(x, 0, 1.5f, h));
        }
        CGContextSetFillColorWithColor(ctx, KMRGBA(0x8FA0B8, 0.09f).CGColor);
        for (int x = 3; x < 32; x += 6) {
            CGContextFillRect(ctx, CGRectMake(x, 0, 1.5f, h));
        }
        CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.10f).CGColor);
        for (int y = 0; y < 32; y += 4) {
            CGContextFillRect(ctx, CGRectMake(0, y, w, 0.5f));
        }
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (instancetype)initWithSkin:(KMSkinType)skin {
    self = [super init];
    if (!self) return nil;
    _skin = skin;
    UIImage *pat = [KMTheme patternImageForSkin:skin];
    _canvasColor = [UIColor colorWithPatternImage:pat];

    if (skin == KMSkinDarkRack) {
        _isDark = YES;
        _cardTopColor = KMRGB(0x28303D);
        _cardBottomColor = KMRGB(0x1C222C);
        _cardBorderColor = KMRGB(0x0D1117);
        _cardInnerHighlightColor = KMRGBA(0xFFFFFF, 0.12f);

        _wellTopColor = KMRGB(0x0E1319);
        _wellBottomColor = KMRGB(0x171D26);
        _wellBorderColor = KMRGB(0x090C10);

        _textPrimary = KMRGB(0xEEF4FC);
        _textSecondary = KMRGB(0x9FB0C4);
        _textMuted = KMRGB(0x6D7E94);
        _hairlineColor = KMRGBA(0xFFFFFF, 0.10f);

        _navTintColor = KMRGB(0x222934);
        _navBarTopColor = KMRGB(0x36404F);
        _navBarBottomColor = KMRGB(0x1A2029);

        _accentColor = KMRGB(0x22D39A);
        _accentDarkColor = KMRGB(0x0F8A62);
        _greenColor = KMRGB(0x22D39A);
        _amberColor = KMRGB(0xFFB733);
        _redColor = KMRGB(0xFF5468);
        _blueColor = KMRGB(0x47A3FF);
        _purpleColor = KMRGB(0xA689FF);
        _cyanColor = KMRGB(0x3CD3E8);
    } else if (skin == KMSkinEmeraldLinen) {
        _isDark = NO;
        _cardTopColor = KMRGB(0xFFFFFF);
        _cardBottomColor = KMRGB(0xF0F6F3);
        _cardBorderColor = KMRGB(0xA9BEB6);
        _cardInnerHighlightColor = KMRGBA(0xFFFFFF, 0.92f);

        _wellTopColor = KMRGB(0xDCE7E2);
        _wellBottomColor = KMRGB(0xEAF1EE);
        _wellBorderColor = KMRGB(0x9FB6AD);

        _textPrimary = KMRGB(0x142A23);
        _textSecondary = KMRGB(0x47655C);
        _textMuted = KMRGB(0x708D84);
        _hairlineColor = KMRGB(0xCBDAD4);

        _navTintColor = KMRGB(0x1B5446);
        _navBarTopColor = KMRGB(0x2F7B68);
        _navBarBottomColor = KMRGB(0x17483B);

        _accentColor = KMRGB(0x0E8E64);
        _accentDarkColor = KMRGB(0x096647);
        _greenColor = KMRGB(0x0F9B65);
        _amberColor = KMRGB(0xD97706);
        _redColor = KMRGB(0xD93848);
        _blueColor = KMRGB(0x1B6FD8);
        _purpleColor = KMRGB(0x7848D6);
        _cyanColor = KMRGB(0x008BA3);
    } else {
        // KMSkinClassicSilver (Classic iOS 6 Steel Blue & Brushed Silver)
        _isDark = NO;
        _cardTopColor = KMRGB(0xFFFFFF);
        _cardBottomColor = KMRGB(0xEEF2F7);
        _cardBorderColor = KMRGB(0xA6B3C4);
        _cardInnerHighlightColor = KMRGBA(0xFFFFFF, 0.95f);

        _wellTopColor = KMRGB(0xD8E0EB);
        _wellBottomColor = KMRGB(0xE8EEF5);
        _wellBorderColor = KMRGB(0x9DAAC0);

        _textPrimary = KMRGB(0x1B2533);
        _textSecondary = KMRGB(0x4C5C70);
        _textMuted = KMRGB(0x77869A);
        _hairlineColor = KMRGB(0xCFD7E2);

        _navTintColor = KMRGB(0x3E5D85);
        _navBarTopColor = KMRGB(0x6D89AF);
        _navBarBottomColor = KMRGB(0x3B587E);

        _accentColor = KMRGB(0x1D6FD8);
        _accentDarkColor = KMRGB(0x124EA3);
        _greenColor = KMRGB(0x14935E);
        _amberColor = KMRGB(0xD97A0C);
        _redColor = KMRGB(0xCF3242);
        _blueColor = KMRGB(0x1D6FD8);
        _purpleColor = KMRGB(0x6E44CE);
        _cyanColor = KMRGB(0x00849C);
    }
    return self;
}

+ (UIFont *)safeFontWithName:(NSString *)name fallback:(UIFont *)fallback size:(CGFloat)size {
    UIFont *f = [UIFont fontWithName:name size:size];
    return f ? f : fallback;
}

+ (UIFont *)regularFont:(CGFloat)size {
    return [self safeFontWithName:@"HelveticaNeue" fallback:[UIFont systemFontOfSize:size] size:size];
}

+ (UIFont *)boldFont:(CGFloat)size {
    return [self safeFontWithName:@"HelveticaNeue-Bold" fallback:[UIFont boldSystemFontOfSize:size] size:size];
}

+ (UIFont *)mediumFont:(CGFloat)size {
    UIFont *f = [UIFont fontWithName:@"HelveticaNeue-Medium" size:size];
    if (f) return f;
    return [self boldFont:size];
}

+ (UIFont *)monoFont:(CGFloat)size {
    UIFont *f = [UIFont fontWithName:@"Menlo-Regular" size:size];
    if (f) return f;
    return [self safeFontWithName:@"CourierNewPSMT" fallback:[UIFont systemFontOfSize:size] size:size];
}

+ (UIFont *)monoBoldFont:(CGFloat)size {
    UIFont *f = [UIFont fontWithName:@"Menlo-Bold" size:size];
    if (f) return f;
    return [self safeFontWithName:@"CourierNewPS-BoldMT" fallback:[UIFont boldSystemFontOfSize:size] size:size];
}

+ (UIColor *)usageColorForPercent:(double)pct {
    if (pct >= 85.0) return KMRGB(0xD93848);
    if (pct >= 65.0) return KMRGB(0xD97A0C);
    return KMRGB(0x149A64);
}

+ (UIColor *)pingColorForName:(NSString *)name index:(NSInteger)index {
    NSString *lower = [name lowercaseString];
    if (KMStringContains(lower, @"ct") || KMStringContains(lower, @"telecom") || [name rangeOfString:@"电信"].location != NSNotFound) {
        return KMRGB(0x1D78DC);
    }
    if (KMStringContains(lower, @"cu") || KMStringContains(lower, @"unicom") || [name rangeOfString:@"联通"].location != NSNotFound) {
        return KMRGB(0xEA7C14);
    }
    if (KMStringContains(lower, @"cm") || KMStringContains(lower, @"mobile") || [name rangeOfString:@"移动"].location != NSNotFound) {
        return KMRGB(0x109E69);
    }
    NSArray *palette = @[
        KMRGB(0x1D78DC),
        KMRGB(0xEA7C14),
        KMRGB(0x109E69),
        KMRGB(0x7B52D4),
        KMRGB(0x008BA8),
        KMRGB(0xD93860)
    ];
    return palette[ABS(index) % palette.count];
}

+ (UIColor *)tierColorForCode:(NSString *)code {
    if ([code isEqualToString:@"S"]) return KMRGB(0xD98A00);
    if ([code isEqualToString:@"A"]) return KMRGB(0x109E69);
    if ([code isEqualToString:@"B"]) return KMRGB(0x1D78DC);
    if ([code isEqualToString:@"C"]) return KMRGB(0x6D53C9);
    if ([code isEqualToString:@"D"]) return KMRGB(0xD93848);
    return KMRGB(0x7A8899);
}

- (UIImage *)glossyBarImageWithHeight:(CGFloat)height top:(UIColor *)top bottom:(UIColor *)bottom {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(4.0f, height), YES, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(id)top.CGColor, (id)bottom.CGColor];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(0, height), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // Classic iOS 6 upper specular glass sheen
    CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.16f).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, 4.0f, floorf(height * 0.45f)));
    // Top hairline & bottom dark edge
    CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.25f).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, 4.0f, 1.0f));
    CGContextSetFillColorWithColor(ctx, KMRGBA(0x000000, 0.45f).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, height - 1.0f, 4.0f, 1.0f));

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(0, 1, 0, 1) resizingMode:UIImageResizingModeStretch];
}

- (void)applyToNavigationBar:(UINavigationBar *)navBar {
    if (!navBar) return;
    navBar.barStyle = UIBarStyleBlack;
    navBar.tintColor = self.navTintColor;
    if (!self.cachedNavImage) {
        self.cachedNavImage = [self glossyBarImageWithHeight:44.0f top:self.navBarTopColor bottom:self.navBarBottomColor];
    }
    [navBar setBackgroundImage:self.cachedNavImage forBarMetrics:UIBarMetricsDefault];
    [navBar setTitleTextAttributes:@{
        UITextAttributeTextColor: [UIColor whiteColor],
        UITextAttributeTextShadowColor: KMRGBA(0x000000, 0.6f),
        UITextAttributeTextShadowOffset: [NSValue valueWithUIOffset:UIOffsetMake(0, -1)],
        UITextAttributeFont: [KMTheme boldFont:17.0f]
    }];
}

- (void)applyToTabBar:(UITabBar *)tabBar {
    if (!tabBar) return;
    if (!self.cachedTabImage) {
        UIColor *top = (_skin == KMSkinEmeraldLinen) ? KMRGB(0x1C3B33) : KMRGB(0x2B3038);
        UIColor *bot = (_skin == KMSkinEmeraldLinen) ? KMRGB(0x0E211C) : KMRGB(0x101318);
        self.cachedTabImage = [self glossyBarImageWithHeight:49.0f top:top bottom:bot];
    }
    [tabBar setBackgroundImage:self.cachedTabImage];
    tabBar.tintColor = KMRGB(0x252B33);
    tabBar.selectedImageTintColor = (_skin == KMSkinDarkRack) ? KMRGB(0x36E3AE) :
                                    (_skin == KMSkinEmeraldLinen) ? KMRGB(0x47E6B0) : KMRGB(0x52B4FF);
}

- (void)applyTableViewStyle:(UITableView *)tableView {
    if (!tableView) return;
    if (tableView.style == UITableViewStyleGrouped) {
        UIView *bg = [[UIView alloc] initWithFrame:tableView.bounds];
        bg.backgroundColor = self.canvasColor;
        bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        tableView.backgroundView = bg;
        tableView.separatorStyle = self.isDark ? UITableViewCellSeparatorStyleSingleLine : UITableViewCellSeparatorStyleSingleLineEtched;
    } else {
        tableView.backgroundView = nil;
    }
    tableView.backgroundColor = self.canvasColor;
    tableView.separatorColor = self.hairlineColor;
}

- (void)styleGroupedCell:(UITableViewCell *)cell {
    if (!cell) return;
    cell.backgroundColor = self.isDark ? self.cardBottomColor : [UIColor whiteColor];
    cell.textLabel.textColor = self.textPrimary;
    cell.detailTextLabel.textColor = self.textSecondary;
}

- (void)willDisplayGroupedCell:(UITableViewCell *)cell {
    if (!cell) return;
    cell.backgroundColor = self.isDark ? self.cardBottomColor : [UIColor whiteColor];
    // Q27: iOS 6 system Disclosure/Checkmark are dark bitmaps; replace with light indicators in Dark mode
    if (self.isDark) {
        if (!cell.accessoryView &&
            (cell.accessoryType == UITableViewCellAccessoryDisclosureIndicator ||
             cell.accessoryType == UITableViewCellAccessoryCheckmark)) {
            UILabel *acc = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 18, 22)];
            acc.tag = 8801;
            acc.backgroundColor = [UIColor clearColor];
            acc.textAlignment = NSTextAlignmentRight;
            if (cell.accessoryType == UITableViewCellAccessoryCheckmark) {
                acc.font = [KMTheme boldFont:16.0f];
                acc.textColor = self.accentColor;
                acc.text = @"✓";
            } else {
                acc.font = [KMTheme boldFont:17.0f];
                acc.textColor = self.textSecondary;
                acc.text = @"›";
            }
            cell.accessoryView = acc;
        }
    } else if (cell.accessoryView && cell.accessoryView.tag == 8801) {
        cell.accessoryView = nil;
    }
}

- (UIView *)groupedHeaderViewForTableView:(UITableView *)tableView title:(NSString *)title height:(CGFloat *)outHeight {
    if (!self.isDark || title.length == 0) {
        if (outHeight) *outHeight = UITableViewAutomaticDimension;
        return nil;
    }
    CGFloat w = MAX(320.0f, tableView.bounds.size.width);
    UIFont *font = [KMTheme boldFont:14.0f];
    CGSize ts = [title sizeWithFont:font constrainedToSize:CGSizeMake(w - 36.0f, 80.0f) lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat h = ceilf(ts.height) + 18.0f;
    if (outHeight) *outHeight = h;

    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    v.backgroundColor = [UIColor clearColor];
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(18.0f, 10.0f, w - 36.0f, ceilf(ts.height))];
    lbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    lbl.backgroundColor = [UIColor clearColor];
    lbl.numberOfLines = 0;
    lbl.font = font;
    lbl.textColor = self.textSecondary;
    lbl.shadowColor = [UIColor blackColor];
    lbl.shadowOffset = CGSizeMake(0, -1);
    lbl.text = title;
    [v addSubview:lbl];
    return v;
}

- (UIView *)groupedFooterViewForTableView:(UITableView *)tableView title:(NSString *)title height:(CGFloat *)outHeight {
    if (!self.isDark || title.length == 0) {
        if (outHeight) *outHeight = UITableViewAutomaticDimension;
        return nil;
    }
    CGFloat w = MAX(320.0f, tableView.bounds.size.width);
    UIFont *font = [KMTheme regularFont:12.0f];
    CGSize ts = [title sizeWithFont:font constrainedToSize:CGSizeMake(w - 36.0f, 140.0f) lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat h = ceilf(ts.height) + 16.0f;
    if (outHeight) *outHeight = h;

    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    v.backgroundColor = [UIColor clearColor];
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(18.0f, 6.0f, w - 36.0f, ceilf(ts.height))];
    lbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    lbl.backgroundColor = [UIColor clearColor];
    lbl.numberOfLines = 0;
    lbl.font = font;
    lbl.textColor = self.textMuted;
    lbl.shadowColor = [UIColor blackColor];
    lbl.shadowOffset = CGSizeMake(0, -1);
    lbl.text = title;
    [v addSubview:lbl];
    return v;
}

- (void)applyToSearchBar:(UISearchBar *)searchBar {
    if (!searchBar) return;
    searchBar.tintColor = self.navTintColor;
    if (self.isDark) {
        // Dark anodized search bar backdrop + recessed dark input well
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(4.0f, 44.0f), YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        [self.navBarBottomColor setFill];
        CGContextFillRect(ctx, CGRectMake(0, 0, 4.0f, 44.0f));
        [self.hairlineColor setFill];
        CGContextFillRect(ctx, CGRectMake(0, 43.0f, 4.0f, 1.0f));
        UIImage *bg = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        [searchBar setBackgroundImage:[bg resizableImageWithCapInsets:UIEdgeInsetsMake(1, 1, 1, 1) resizingMode:UIImageResizingModeStretch]];

        UIGraphicsBeginImageContextWithOptions(CGSizeMake(24.0f, 28.0f), NO, 0.0f);
        CGContextRef fctx = UIGraphicsGetCurrentContext();
        [KMTheme drawRecessedWellInRect:CGRectMake(0, 0, 24.0f, 28.0f) context:fctx theme:self radius:14.0f];
        UIImage *fieldImg = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        [searchBar setSearchFieldBackgroundImage:[fieldImg resizableImageWithCapInsets:UIEdgeInsetsMake(13, 11, 13, 11) resizingMode:UIImageResizingModeStretch]
                                        forState:UIControlStateNormal];
    } else {
        [searchBar setBackgroundImage:nil];
        [searchBar setSearchFieldBackgroundImage:nil forState:UIControlStateNormal];
    }

    // Style internal UITextField cleanly for both light and dark themes
    NSMutableArray *stack = [NSMutableArray arrayWithObject:searchBar];
    while (stack.count > 0) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        if ([v isKindOfClass:[UITextField class]]) {
            UITextField *tf = (UITextField *)v;
            tf.textColor = self.isDark ? self.textPrimary : KMRGB(0x1B2533);
            tf.keyboardAppearance = self.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
            if (self.isDark && searchBar.placeholder.length > 0) {
                tf.attributedPlaceholder = [[NSAttributedString alloc] initWithString:searchBar.placeholder
                                                                           attributes:@{NSForegroundColorAttributeName: self.textMuted}];
            }
        }
        [stack addObjectsFromArray:v.subviews];
    }
}

- (UITextField *)themedTextFieldWithPlaceholder:(NSString *)placeholder
                                           text:(NSString *)text
                                   keyboardType:(UIKeyboardType)kb
                                         secure:(BOOL)secure
                                  textAlignment:(NSTextAlignment)align {
    UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 180.0f, 30.0f)];
    tf.borderStyle = UITextBorderStyleNone;
    tf.backgroundColor = [UIColor clearColor];
    // Critical on iOS 6: borderless UITextField defaults to Top alignment, causing text to sit high!
    tf.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    tf.textAlignment = align;
    tf.font = [KMTheme regularFont:14.0f];
    tf.textColor = self.textPrimary;
    tf.keyboardType = kb;
    tf.secureTextEntry = secure;
    tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    tf.returnKeyType = UIReturnKeyDone;
    tf.keyboardAppearance = self.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    tf.text = text ?: @"";
    if (placeholder.length > 0) {
        if (self.isDark) {
            tf.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder
                                                                       attributes:@{NSForegroundColorAttributeName: self.textMuted}];
        } else {
            tf.placeholder = placeholder;
        }
    }
    return tf;
}

+ (UITableViewCell *)formInputCellWithLabel:(NSString *)labelText
                                  textField:(UITextField *)textField
                                 labelWidth:(CGFloat)labelWidth
                                      theme:(KMTheme *)theme {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [theme styleGroupedCell:cell];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    CGFloat cellW = MAX(280.0f, cell.contentView.bounds.size.width);
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(12.0f, 0.0f, labelWidth, 44.0f)];
    lbl.autoresizingMask = UIViewAutoresizingFlexibleRightMargin;
    lbl.backgroundColor = [UIColor clearColor];
    lbl.font = [KMTheme boldFont:14.0f];
    lbl.textColor = theme.textPrimary;
    lbl.text = labelText ?: @"";
    [cell.contentView addSubview:lbl];

    if (textField) {
        [textField removeFromSuperview];
        textField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        textField.textColor = theme.textPrimary;
        textField.keyboardAppearance = theme.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
        if (theme.isDark && textField.placeholder.length > 0 && !textField.attributedPlaceholder) {
            textField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:textField.placeholder
                                                                              attributes:@{NSForegroundColorAttributeName: theme.textMuted}];
        }
        CGFloat x = 12.0f + labelWidth + 8.0f;
        textField.frame = CGRectMake(x, 7.0f, MAX(80.0f, cellW - x - 10.0f), 30.0f);
        textField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [cell.contentView addSubview:textField];
    }
    return cell;
}

- (UIImage *)glossyButtonImageWithTopColor:(UIColor *)top
                               bottomColor:(UIColor *)bottom
                               borderColor:(UIColor *)border
                                    radius:(CGFloat)radius {
    CGFloat w = MAX(24.0f, radius * 2.0f + 4.0f);
    CGFloat h = MAX(24.0f, radius * 2.0f + 4.0f);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(w, h), NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    CGRect outer = CGRectMake(0.5f, 0.5f, w - 1.0f, h - 1.0f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:outer cornerRadius:radius];
    CGContextSaveGState(ctx);
    [path addClip];

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(id)top.CGColor, (id)bottom.CGColor];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(0, h), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // Top half glass dome gloss
    CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.22f).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 1.0f, w, floorf(h * 0.45f)));
    CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.35f).CGColor);
    CGContextFillRect(ctx, CGRectMake(1.0f, 1.0f, w - 2.0f, 1.0f));
    CGContextRestoreGState(ctx);

    [border setStroke];
    path.lineWidth = 1.0f;
    [path stroke];

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    // Q31: clamp caps strictly below floor(dim/2) so pill/circle corners never distort
    CGFloat capX = MIN(radius + 1.0f, floorf(w * 0.5f) - 1.0f);
    CGFloat capY = MIN(radius + 1.0f, floorf(h * 0.5f) - 1.0f);
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(capY, capX, capY, capX)
                               resizingMode:UIImageResizingModeStretch];
}

+ (void)drawEmbossedPanelInRect:(CGRect)rect
                        context:(CGContextRef)ctx
                          theme:(KMTheme *)theme
                         radius:(CGFloat)radius {
    if (rect.size.width <= 2 || rect.size.height <= 2) return;
    CGContextSaveGState(ctx);

    CGRect box = CGRectInset(rect, 0.5f, 0.5f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:radius];

    // Drop shadow
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1.5f), 2.5f, KMRGBA(0x000000, theme.isDark ? 0.45f : 0.14f).CGColor);
    [theme.cardBottomColor setFill];
    [path fill];
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);

    // Gradient body
    CGContextSaveGState(ctx);
    [path addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(id)theme.cardTopColor.CGColor, (id)theme.cardBottomColor.CGColor];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(ctx, grad,
                                CGPointMake(0, CGRectGetMinY(box)),
                                CGPointMake(0, CGRectGetMaxY(box)),
                                0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // Inner specular top highlight line
    CGContextSetFillColorWithColor(ctx, theme.cardInnerHighlightColor.CGColor);
    CGContextFillRect(ctx, CGRectMake(CGRectGetMinX(box) + 2, CGRectGetMinY(box) + 1.0f, box.size.width - 4, 1.0f));
    CGContextRestoreGState(ctx);

    // Outer metallic border
    [theme.cardBorderColor setStroke];
    path.lineWidth = 1.0f;
    [path stroke];

    CGContextRestoreGState(ctx);
}

+ (void)drawRecessedWellInRect:(CGRect)rect
                       context:(CGContextRef)ctx
                         theme:(KMTheme *)theme
                        radius:(CGFloat)radius {
    if (rect.size.width <= 2 || rect.size.height <= 2) return;
    CGContextSaveGState(ctx);

    CGRect box = CGRectInset(rect, 0.5f, 0.5f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:radius];

    // Bottom etched white catchlight below well
    UIBezierPath *lip = [UIBezierPath bezierPathWithRoundedRect:CGRectOffset(box, 0, 1.0f) cornerRadius:radius];
    [KMRGBA(0xFFFFFF, theme.isDark ? 0.08f : 0.65f) setStroke];
    lip.lineWidth = 1.0f;
    [lip stroke];

    CGContextSaveGState(ctx);
    [path addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(id)theme.wellTopColor.CGColor, (id)theme.wellBottomColor.CGColor];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(ctx, grad,
                                CGPointMake(0, CGRectGetMinY(box)),
                                CGPointMake(0, CGRectGetMaxY(box)),
                                0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // Top inner shadow rim
    CGContextSetFillColorWithColor(ctx, KMRGBA(0x000000, theme.isDark ? 0.45f : 0.18f).CGColor);
    CGContextFillRect(ctx, CGRectMake(CGRectGetMinX(box), CGRectGetMinY(box), box.size.width, 1.5f));
    CGContextRestoreGState(ctx);

    [theme.wellBorderColor setStroke];
    path.lineWidth = 0.8f;
    [path stroke];

    CGContextRestoreGState(ctx);
}

+ (void)drawAquaProgressInRect:(CGRect)rect
                       percent:(double)pct
                     fillColor:(UIColor *)color
                         theme:(KMTheme *)theme
                       context:(CGContextRef)ctx {
    CGFloat radius = floorf(rect.size.height * 0.5f);
    [self drawRecessedWellInRect:rect context:ctx theme:theme radius:radius];

    double clamped = MAX(0.0, MIN(100.0, pct));
    if (clamped <= 0.1) return;

    CGRect inner = CGRectInset(rect, 1.5f, 1.5f);
    CGFloat fillW = MAX(inner.size.height, inner.size.width * (CGFloat)(clamped / 100.0));
    if (fillW > inner.size.width) fillW = inner.size.width;
    CGRect fillRect = CGRectMake(inner.origin.x, inner.origin.y, fillW, inner.size.height);

    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    UIColor *topTint = [UIColor colorWithRed:MIN(1.0f, r + 0.18f) green:MIN(1.0f, g + 0.18f) blue:MIN(1.0f, b + 0.18f) alpha:1.0f];
    UIColor *botTint = [UIColor colorWithRed:MAX(0.0f, r - 0.18f) green:MAX(0.0f, g - 0.18f) blue:MAX(0.0f, b - 0.18f) alpha:1.0f];

    CGContextSaveGState(ctx);
    UIBezierPath *fillPath = [UIBezierPath bezierPathWithRoundedRect:fillRect cornerRadius:floorf(inner.size.height * 0.5f)];
    [fillPath addClip];

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(id)topTint.CGColor, (id)color.CGColor, (id)botTint.CGColor];
    CGFloat locs[] = {0.0f, 0.48f, 1.0f};
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, locs);
    CGContextDrawLinearGradient(ctx, grad,
                                CGPointMake(0, CGRectGetMinY(fillRect)),
                                CGPointMake(0, CGRectGetMaxY(fillRect)),
                                0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // Classic Aqua glass highlight bar across top 45%
    CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.36f).CGColor);
    CGContextFillRect(ctx, CGRectMake(fillRect.origin.x, fillRect.origin.y, fillRect.size.width, fillRect.size.height * 0.44f));
    CGContextRestoreGState(ctx);
}

+ (void)drawGlowLEDAtCenter:(CGPoint)center
                     radius:(CGFloat)radius
                      color:(UIColor *)color
                     active:(BOOL)active
                    context:(CGContextRef)ctx {
    CGContextSaveGState(ctx);
    if (active) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        NSArray *haloColors = @[
            (id)[color colorWithAlphaComponent:0.42f].CGColor,
            (id)[color colorWithAlphaComponent:0.0f].CGColor
        ];
        CGGradientRef halo = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)haloColors, NULL);
        CGContextDrawRadialGradient(ctx, halo, center, radius * 0.4f, center, radius * 2.1f, 0);
        CGGradientRelease(halo);
        CGColorSpaceRelease(cs);
    }

    CGRect circle = CGRectMake(center.x - radius, center.y - radius, radius * 2.0f, radius * 2.0f);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    UIColor *dark = [UIColor colorWithRed:MAX(0, r * 0.55f) green:MAX(0, g * 0.55f) blue:MAX(0, b * 0.55f) alpha:1.0f];

    CGContextAddEllipseInRect(ctx, circle);
    CGContextClip(ctx);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(id)color.CGColor, (id)dark.CGColor];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawRadialGradient(ctx, grad,
                                CGPointMake(center.x - radius * 0.25f, center.y - radius * 0.3f), 0,
                                center, radius, 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // Specular jewel catchlight
    if (active) {
        CGContextSetFillColorWithColor(ctx, KMRGBA(0xFFFFFF, 0.78f).CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(center.x - radius * 0.42f, center.y - radius * 0.52f, radius * 0.55f, radius * 0.36f));
    }
    CGContextRestoreGState(ctx);
}

@end
