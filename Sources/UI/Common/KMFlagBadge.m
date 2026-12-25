#import "KMFlagBadge.h"
#import "KMFormatters.h"
#import "KMTheme.h"

static UIColor *FCRGB(uint32_t hex) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0f
                           green:((hex >> 8) & 0xFF) / 255.0f
                            blue:(hex & 0xFF) / 255.0f
                           alpha:1.0f];
}

@implementation KMFlagBadge

+ (NSCache *)cache {
    static NSCache *c = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        c = [[NSCache alloc] init];
        c.countLimit = 128;
    });
    return c;
}

+ (void)drawHorizontalStripes:(NSArray *)colors inRect:(CGRect)rect ctx:(CGContextRef)ctx {
    CGFloat stripeH = rect.size.height / (CGFloat)colors.count;
    for (NSUInteger i = 0; i < colors.count; i++) {
        [(UIColor *)colors[i] setFill];
        CGContextFillRect(ctx, CGRectMake(rect.origin.x,
                                          rect.origin.y + i * stripeH,
                                          rect.size.width,
                                          stripeH + 0.5f));
    }
}

+ (void)drawVerticalStripes:(NSArray *)colors inRect:(CGRect)rect ctx:(CGContextRef)ctx {
    CGFloat stripeW = rect.size.width / (CGFloat)colors.count;
    for (NSUInteger i = 0; i < colors.count; i++) {
        [(UIColor *)colors[i] setFill];
        CGContextFillRect(ctx, CGRectMake(rect.origin.x + i * stripeW,
                                          rect.origin.y,
                                          stripeW + 0.5f,
                                          rect.size.height));
    }
}

+ (void)drawStarAtCenter:(CGPoint)center radius:(CGFloat)r color:(UIColor *)color ctx:(CGContextRef)ctx {
    [color setFill];
    CGContextBeginPath(ctx);
    for (int i = 0; i < 10; i++) {
        CGFloat angle = -M_PI_2 + i * (M_PI / 5.0);
        CGFloat rad = (i % 2 == 0) ? r : r * 0.42f;
        CGFloat x = center.x + cosf((float)angle) * rad;
        CGFloat y = center.y + sinf((float)angle) * rad;
        if (i == 0) CGContextMoveToPoint(ctx, x, y);
        else CGContextAddLineToPoint(ctx, x, y);
    }
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
}

+ (void)drawNordicCrossWithBg:(UIColor *)bg crossOuter:(UIColor *)outer crossInner:(UIColor *)inner inRect:(CGRect)r ctx:(CGContextRef)ctx {
    [bg setFill];
    CGContextFillRect(ctx, r);
    CGFloat cx = r.origin.x + r.size.width * 0.36f;
    CGFloat cy = CGRectGetMidY(r);
    if (outer) {
        [outer setFill];
        CGContextFillRect(ctx, CGRectMake(cx - r.size.height * 0.16f, r.origin.y, r.size.height * 0.32f, r.size.height));
        CGContextFillRect(ctx, CGRectMake(r.origin.x, cy - r.size.height * 0.16f, r.size.width, r.size.height * 0.32f));
    }
    [inner setFill];
    CGContextFillRect(ctx, CGRectMake(cx - r.size.height * 0.09f, r.origin.y, r.size.height * 0.18f, r.size.height));
    CGContextFillRect(ctx, CGRectMake(r.origin.x, cy - r.size.height * 0.09f, r.size.width, r.size.height * 0.18f));
}

+ (BOOL)drawFlagArtForCode:(NSString *)code inRect:(CGRect)r ctx:(CGContextRef)ctx {
    CGFloat w = r.size.width;
    CGFloat h = r.size.height;
    CGFloat x = r.origin.x;
    CGFloat y = r.origin.y;

    if ([code isEqualToString:@"US"]) {
        for (int i = 0; i < 7; i++) {
            [(i % 2 == 0) ? FCRGB(0xC62828) : [UIColor whiteColor] setFill];
            CGContextFillRect(ctx, CGRectMake(x, y + i * (h / 7.0f), w, h / 7.0f + 0.5f));
        }
        [FCRGB(0x1E3A7A) setFill];
        CGContextFillRect(ctx, CGRectMake(x, y, w * 0.44f, h * 0.55f));
        [[UIColor whiteColor] setFill];
        for (int row = 0; row < 3; row++) {
            for (int col = 0; col < 3; col++) {
                CGContextFillEllipseInRect(ctx, CGRectMake(x + 2.0f + col * (w * 0.12f), y + 1.6f + row * (h * 0.15f), 1.3f, 1.3f));
            }
        }
        return YES;
    }
    if ([code isEqualToString:@"HK"]) {
        [FCRGB(0xDE2910) setFill];
        CGContextFillRect(ctx, r);
        CGPoint c = CGPointMake(x + w * 0.5f, y + h * 0.5f);
        [[UIColor whiteColor] setFill];
        for (int i = 0; i < 5; i++) {
            double ang = -M_PI_2 + i * (2.0 * M_PI / 5.0);
            CGFloat px = c.x + cosf((float)ang) * (h * 0.2f);
            CGFloat py = c.y + sinf((float)ang) * (h * 0.2f);
            CGContextFillEllipseInRect(ctx, CGRectMake(px - h * 0.1f, py - h * 0.1f, h * 0.2f, h * 0.2f));
        }
        return YES;
    }
    if ([code isEqualToString:@"JP"]) {
        [[UIColor whiteColor] setFill];
        CGContextFillRect(ctx, r);
        [FCRGB(0xBC002D) setFill];
        CGFloat d = h * 0.58f;
        CGContextFillEllipseInRect(ctx, CGRectMake(x + (w - d) * 0.5f, y + (h - d) * 0.5f, d, d));
        return YES;
    }
    if ([code isEqualToString:@"SG"]) {
        [self drawHorizontalStripes:@[FCRGB(0xEF3340), [UIColor whiteColor]] inRect:r ctx:ctx];
        [[UIColor whiteColor] setFill];
        CGFloat cr = h * 0.26f;
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.14f, y + h * 0.11f, cr, cr));
        [FCRGB(0xEF3340) setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.19f, y + h * 0.11f, cr, cr));
        return YES;
    }
    if ([code isEqualToString:@"TW"]) {
        [FCRGB(0xE0252C) setFill];
        CGContextFillRect(ctx, r);
        [FCRGB(0x000095) setFill];
        CGContextFillRect(ctx, CGRectMake(x, y, w * 0.48f, h * 0.52f));
        [[UIColor whiteColor] setFill];
        CGFloat sd = h * 0.24f;
        CGContextFillEllipseInRect(ctx, CGRectMake(x + (w * 0.48f - sd) * 0.5f, y + (h * 0.52f - sd) * 0.5f, sd, sd));
        return YES;
    }
    if ([code isEqualToString:@"CN"]) {
        [FCRGB(0xDE2910) setFill];
        CGContextFillRect(ctx, r);
        [self drawStarAtCenter:CGPointMake(x + w * 0.22f, y + h * 0.30f) radius:h * 0.18f color:FCRGB(0xFFDE00) ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"KR"]) {
        [[UIColor whiteColor] setFill];
        CGContextFillRect(ctx, r);
        CGFloat d = h * 0.48f;
        CGRect circ = CGRectMake(x + (w - d) * 0.5f, y + (h - d) * 0.5f, d, d);
        [FCRGB(0xCD2E3A) setFill];
        CGContextFillEllipseInRect(ctx, circ);
        [FCRGB(0x0047A0) setFill];
        CGContextBeginPath(ctx);
        CGContextAddArc(ctx, CGRectGetMidX(circ), CGRectGetMidY(circ), d * 0.5f, 0, M_PI, 0);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
        [FCRGB(0x222222) setFill];
        CGContextFillRect(ctx, CGRectMake(x + w * 0.14f, y + h * 0.22f, w * 0.14f, h * 0.1f));
        CGContextFillRect(ctx, CGRectMake(x + w * 0.72f, y + h * 0.22f, w * 0.14f, h * 0.1f));
        return YES;
    }
    if ([code isEqualToString:@"GB"] || [code isEqualToString:@"UK"]) {
        [FCRGB(0x012169) setFill];
        CGContextFillRect(ctx, r);
        [[UIColor whiteColor] setStroke];
        CGContextSetLineWidth(ctx, h * 0.18f);
        CGContextMoveToPoint(ctx, x, y);
        CGContextAddLineToPoint(ctx, x + w, y + h);
        CGContextMoveToPoint(ctx, x + w, y);
        CGContextAddLineToPoint(ctx, x, y + h);
        CGContextStrokePath(ctx);
        [[UIColor whiteColor] setFill];
        CGContextFillRect(ctx, CGRectMake(x + w * 0.41f, y, w * 0.18f, h));
        CGContextFillRect(ctx, CGRectMake(x, y + h * 0.36f, w, h * 0.28f));
        [FCRGB(0xC8102E) setFill];
        CGContextFillRect(ctx, CGRectMake(x + w * 0.44f, y, w * 0.12f, h));
        CGContextFillRect(ctx, CGRectMake(x, y + h * 0.42f, w, h * 0.16f));
        return YES;
    }
    if ([code isEqualToString:@"DE"]) {
        [self drawHorizontalStripes:@[FCRGB(0x161616), FCRGB(0xDD0000), FCRGB(0xFFCE00)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"FR"]) {
        [self drawVerticalStripes:@[FCRGB(0x0055A4), [UIColor whiteColor], FCRGB(0xEF4135)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"NL"]) {
        [self drawHorizontalStripes:@[FCRGB(0xAE1C28), [UIColor whiteColor], FCRGB(0x21468B)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"IT"]) {
        [self drawVerticalStripes:@[FCRGB(0x009246), [UIColor whiteColor], FCRGB(0xCE2B37)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"IE"]) {
        [self drawVerticalStripes:@[FCRGB(0x169B62), [UIColor whiteColor], FCRGB(0xFF883E)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"RO"]) {
        [self drawVerticalStripes:@[FCRGB(0x002B7F), FCRGB(0xFCD116), FCRGB(0xCE1126)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"BE"]) {
        [self drawVerticalStripes:@[FCRGB(0x1A1A1A), FCRGB(0xFAE042), FCRGB(0xED2939)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"RU"]) {
        [self drawHorizontalStripes:@[[UIColor whiteColor], FCRGB(0x0039A6), FCRGB(0xD52B1E)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"UA"]) {
        [self drawHorizontalStripes:@[FCRGB(0x0057B7), FCRGB(0xFFD700)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"PL"]) {
        [self drawHorizontalStripes:@[[UIColor whiteColor], FCRGB(0xDC143C)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"ID"] || [code isEqualToString:@"MC"]) {
        [self drawHorizontalStripes:@[FCRGB(0xCE1126), [UIColor whiteColor]] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"AT"] || [code isEqualToString:@"LV"]) {
        [self drawHorizontalStripes:@[FCRGB(0xED2939), [UIColor whiteColor], FCRGB(0xED2939)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"ES"]) {
        [self drawHorizontalStripes:@[FCRGB(0xAA151B), FCRGB(0xF1BF00), FCRGB(0xF1BF00), FCRGB(0xAA151B)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"LU"]) {
        [self drawHorizontalStripes:@[FCRGB(0xEF3340), [UIColor whiteColor], FCRGB(0x00A3E0)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"BG"]) {
        [self drawHorizontalStripes:@[[UIColor whiteColor], FCRGB(0x00966E), FCRGB(0xD62612)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"HU"]) {
        [self drawHorizontalStripes:@[FCRGB(0xCE2939), [UIColor whiteColor], FCRGB(0x477050)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"CA"]) {
        [self drawVerticalStripes:@[FCRGB(0xFF0000), [UIColor whiteColor], [UIColor whiteColor], FCRGB(0xFF0000)] inRect:r ctx:ctx];
        [FCRGB(0xFF0000) setFill];
        CGFloat d = h * 0.34f;
        CGContextFillRect(ctx, CGRectMake(x + (w - d) * 0.5f, y + (h - d) * 0.5f, d, d));
        return YES;
    }
    if ([code isEqualToString:@"CH"]) {
        [FCRGB(0xD52B1E) setFill];
        CGContextFillRect(ctx, r);
        [[UIColor whiteColor] setFill];
        CGContextFillRect(ctx, CGRectMake(x + w * 0.42f, y + h * 0.2f, w * 0.16f, h * 0.6f));
        CGContextFillRect(ctx, CGRectMake(x + w * 0.30f, y + h * 0.38f, w * 0.40f, h * 0.24f));
        return YES;
    }
    if ([code isEqualToString:@"SE"]) {
        [self drawNordicCrossWithBg:FCRGB(0x006AA7) crossOuter:nil crossInner:FCRGB(0xFECC00) inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"FI"]) {
        [self drawNordicCrossWithBg:[UIColor whiteColor] crossOuter:nil crossInner:FCRGB(0x003580) inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"DK"]) {
        [self drawNordicCrossWithBg:FCRGB(0xC60C30) crossOuter:nil crossInner:[UIColor whiteColor] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"NO"]) {
        [self drawNordicCrossWithBg:FCRGB(0xBA0C2F) crossOuter:[UIColor whiteColor] crossInner:FCRGB(0x00205B) inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"AU"] || [code isEqualToString:@"NZ"]) {
        [FCRGB(0x012169) setFill];
        CGContextFillRect(ctx, r);
        [FCRGB(0xC8102E) setFill];
        CGContextFillRect(ctx, CGRectMake(x + w * 0.18f, y, w * 0.08f, h * 0.46f));
        CGContextFillRect(ctx, CGRectMake(x, y + h * 0.18f, w * 0.44f, h * 0.10f));
        [[UIColor whiteColor] setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.68f, y + h * 0.25f, 2.0f, 2.0f));
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.78f, y + h * 0.56f, 2.0f, 2.0f));
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.62f, y + h * 0.68f, 2.0f, 2.0f));
        return YES;
    }
    if ([code isEqualToString:@"IN"]) {
        [self drawHorizontalStripes:@[FCRGB(0xFF9933), [UIColor whiteColor], FCRGB(0x138808)] inRect:r ctx:ctx];
        [FCRGB(0x000080) setFill];
        CGFloat d = h * 0.26f;
        CGContextFillEllipseInRect(ctx, CGRectMake(x + (w - d) * 0.5f, y + (h - d) * 0.5f, d, d));
        return YES;
    }
    if ([code isEqualToString:@"TH"]) {
        [self drawHorizontalStripes:@[FCRGB(0xA51931), [UIColor whiteColor], FCRGB(0x2D2A4A), FCRGB(0x2D2A4A), [UIColor whiteColor], FCRGB(0xA51931)] inRect:r ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"MY"]) {
        [self drawHorizontalStripes:@[FCRGB(0xCC0001), [UIColor whiteColor], FCRGB(0xCC0001), [UIColor whiteColor], FCRGB(0xCC0001), [UIColor whiteColor]] inRect:r ctx:ctx];
        [FCRGB(0x010066) setFill];
        CGContextFillRect(ctx, CGRectMake(x, y, w * 0.5f, h * 0.54f));
        [FCRGB(0xFFCC00) setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.12f, y + h * 0.14f, h * 0.28f, h * 0.28f));
        return YES;
    }
    if ([code isEqualToString:@"VN"]) {
        [FCRGB(0xDA251D) setFill];
        CGContextFillRect(ctx, r);
        [self drawStarAtCenter:CGPointMake(x + w * 0.5f, y + h * 0.5f) radius:h * 0.28f color:FCRGB(0xFFFF00) ctx:ctx];
        return YES;
    }
    if ([code isEqualToString:@"PH"]) {
        [self drawHorizontalStripes:@[FCRGB(0x0038A8), FCRGB(0xCE1126)] inRect:r ctx:ctx];
        [[UIColor whiteColor] setFill];
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, x, y);
        CGContextAddLineToPoint(ctx, x + w * 0.44f, y + h * 0.5f);
        CGContextAddLineToPoint(ctx, x, y + h);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
        return YES;
    }
    if ([code isEqualToString:@"TR"]) {
        [FCRGB(0xE30A17) setFill];
        CGContextFillRect(ctx, r);
        [[UIColor whiteColor] setFill];
        CGFloat d = h * 0.48f;
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.22f, y + (h - d) * 0.5f, d, d));
        [FCRGB(0xE30A17) setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(x + w * 0.30f, y + (h - d * 0.8f) * 0.5f, d * 0.8f, d * 0.8f));
        return YES;
    }
    if ([code isEqualToString:@"BR"]) {
        [FCRGB(0x009C3B) setFill];
        CGContextFillRect(ctx, r);
        [FCRGB(0xFFDF00) setFill];
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, x + w * 0.5f, y + h * 0.14f);
        CGContextAddLineToPoint(ctx, x + w * 0.86f, y + h * 0.5f);
        CGContextAddLineToPoint(ctx, x + w * 0.5f, y + h * 0.86f);
        CGContextAddLineToPoint(ctx, x + w * 0.14f, y + h * 0.5f);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
        [FCRGB(0x002776) setFill];
        CGFloat d = h * 0.32f;
        CGContextFillEllipseInRect(ctx, CGRectMake(x + (w - d) * 0.5f, y + (h - d) * 0.5f, d, d));
        return YES;
    }
    if ([code isEqualToString:@"AE"]) {
        [self drawHorizontalStripes:@[FCRGB(0x00732F), [UIColor whiteColor], FCRGB(0x161616)] inRect:r ctx:ctx];
        [FCRGB(0xFF0000) setFill];
        CGContextFillRect(ctx, CGRectMake(x, y, w * 0.25f, h));
        return YES;
    }
    if ([code isEqualToString:@"ZA"]) {
        [self drawHorizontalStripes:@[FCRGB(0xE03C31), [UIColor whiteColor], FCRGB(0x001489)] inRect:r ctx:ctx];
        [FCRGB(0x007749) setFill];
        CGContextFillRect(ctx, CGRectMake(x, y + h * 0.35f, w, h * 0.3f));
        return YES;
    }
    return NO;
}

+ (UIImage *)flagImageForRegion:(NSString *)regionCode size:(CGSize)size {
    NSString *code = [KMFormatters normalizeRegionCode:regionCode];
    CGFloat scale = [UIScreen mainScreen].scale;
    NSString *key = [NSString stringWithFormat:@"%@|%.0fx%.0f@%.0f", code, size.width, size.height, scale];
    UIImage *cached = [[self cache] objectForKey:key];
    if (cached) return cached;

    UIGraphicsBeginImageContextWithOptions(size, NO, scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    CGRect box = CGRectInset(CGRectMake(0, 0, size.width, size.height), 0.5f, 0.5f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:2.5f];
    CGContextSaveGState(ctx);
    [path addClip];

    BOOL drewArt = [self drawFlagArtForCode:code inRect:box ctx:ctx];
    if (!drewArt) {
        // Stamped metallic plate with region letters
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        NSArray *colors = @[(id)FCRGB(0x52647D).CGColor, (id)FCRGB(0x2E3B4E).CGColor];
        CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(0, size.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        NSString *label = code.length > 3 ? [code substringToIndex:3] : code;
        UIFont *font = [KMTheme boldFont:MAX(7.0f, floorf(size.height * 0.56f))];
        CGSize ts = [label sizeWithFont:font];
        [[UIColor whiteColor] setFill];
        [label drawAtPoint:CGPointMake(floorf((size.width - ts.width) * 0.5f),
                                       floorf((size.height - ts.height) * 0.5f))
                  withFont:font];
    }

    // Classic iOS 6 glossy top glass sheen
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *sheenColors = @[
        (id)[UIColor colorWithWhite:1.0f alpha:0.30f].CGColor,
        (id)[UIColor colorWithWhite:1.0f alpha:0.04f].CGColor
    ];
    CGGradientRef sheen = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)sheenColors, NULL);
    CGContextDrawLinearGradient(ctx, sheen, CGPointMake(0, 0), CGPointMake(0, size.height * 0.55f), 0);
    CGGradientRelease(sheen);
    CGColorSpaceRelease(cs);

    CGContextRestoreGState(ctx);

    [[UIColor colorWithWhite:0.0f alpha:0.36f] setStroke];
    path.lineWidth = 0.8f;
    [path stroke];

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (img) [[self cache] setObject:img forKey:key];
    return img;
}

@end

@implementation KMFlagBadgeView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
    }
    return self;
}

- (void)setRegionCode:(NSString *)regionCode {
    if ([_regionCode isEqualToString:regionCode]) return;
    _regionCode = [regionCode copy];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    UIImage *img = [KMFlagBadge flagImageForRegion:self.regionCode size:self.bounds.size];
    [img drawInRect:self.bounds];
}

@end
