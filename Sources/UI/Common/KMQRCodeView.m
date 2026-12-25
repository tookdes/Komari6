#import "KMQRCodeView.h"
#import "KMTheme.h"
#include "qrcodegen.h"

@implementation KMQRCodeView

+ (UIImage *)qrImageForText:(NSString *)text size:(CGFloat)pixelSize {
    if (text.length == 0 || pixelSize <= 16.0f) return nil;
    const char *utf8 = [text UTF8String];
    if (!utf8) return nil;

    uint8_t tempBuffer[qrcodegen_BUFFER_LEN_MAX];
    uint8_t qrcode[qrcodegen_BUFFER_LEN_MAX];
    bool ok = qrcodegen_encodeText(utf8, tempBuffer, qrcode,
                                   qrcodegen_Ecc_MEDIUM,
                                   qrcodegen_VERSION_MIN,
                                   qrcodegen_VERSION_MAX,
                                   qrcodegen_Mask_AUTO,
                                   true);
    if (!ok) return nil;

    int modules = qrcodegen_getSize(qrcode);
    int quiet = 4;
    int total = modules + quiet * 2;

    CGFloat scale = [UIScreen mainScreen].scale;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(pixelSize, pixelSize), YES, scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    [[UIColor whiteColor] setFill];
    CGContextFillRect(ctx, CGRectMake(0, 0, pixelSize, pixelSize));

    CGFloat modSize = pixelSize / (CGFloat)total;
    [[UIColor colorWithWhite:0.08f alpha:1.0f] setFill];
    for (int y = 0; y < modules; y++) {
        for (int x = 0; x < modules; x++) {
            if (qrcodegen_getModule(qrcode, x, y)) {
                CGRect r = CGRectMake((x + quiet) * modSize,
                                      (y + quiet) * modSize,
                                      ceilf(modSize),
                                      ceilf(modSize));
                CGContextFillRect(ctx, r);
            }
        }
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
    }
    return self;
}

- (void)setText:(NSString *)text {
    if ([_text isEqualToString:text]) return;
    _text = [text copy];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    KMTheme *theme = [KMTheme current];
    [KMTheme drawEmbossedPanelInRect:self.bounds context:ctx theme:theme radius:10.0f];

    CGFloat pad = 12.0f;
    CGFloat side = MIN(self.bounds.size.width - pad * 2.0f, self.bounds.size.height - pad * 2.0f);
    if (side <= 20.0f) return;

    CGRect qrRect = CGRectMake(floorf((self.bounds.size.width - side) * 0.5f),
                               floorf((self.bounds.size.height - side) * 0.5f),
                               side, side);
    UIImage *img = [KMQRCodeView qrImageForText:self.text size:side];
    if (img) {
        [img drawInRect:qrRect];
        [[UIColor colorWithWhite:0.82f alpha:1.0f] setStroke];
        CGContextStrokeRectWithWidth(ctx, qrRect, 1.0f);
    }
}

@end
