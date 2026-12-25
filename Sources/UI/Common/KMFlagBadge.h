#import <UIKit/UIKit.h>

@interface KMFlagBadge : NSObject

+ (UIImage *)flagImageForRegion:(NSString *)regionCode size:(CGSize)size;

@end

@interface KMFlagBadgeView : UIView

@property (nonatomic, copy) NSString *regionCode;

@end
