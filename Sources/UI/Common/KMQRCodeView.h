#import <UIKit/UIKit.h>

@interface KMQRCodeView : UIView

@property (nonatomic, copy) NSString *text;

+ (UIImage *)qrImageForText:(NSString *)text size:(CGFloat)pixelSize;

@end
