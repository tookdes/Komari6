#import <UIKit/UIKit.h>
#import "KMAppSettings.h"

@interface KMTheme : NSObject

@property (nonatomic, assign, readonly) KMSkinType skin;
@property (nonatomic, assign, readonly) BOOL isDark;

@property (nonatomic, strong, readonly) UIColor *canvasColor;
@property (nonatomic, strong, readonly) UIColor *cardTopColor;
@property (nonatomic, strong, readonly) UIColor *cardBottomColor;
@property (nonatomic, strong, readonly) UIColor *cardBorderColor;
@property (nonatomic, strong, readonly) UIColor *cardInnerHighlightColor;

@property (nonatomic, strong, readonly) UIColor *wellTopColor;
@property (nonatomic, strong, readonly) UIColor *wellBottomColor;
@property (nonatomic, strong, readonly) UIColor *wellBorderColor;

@property (nonatomic, strong, readonly) UIColor *textPrimary;
@property (nonatomic, strong, readonly) UIColor *textSecondary;
@property (nonatomic, strong, readonly) UIColor *textMuted;
@property (nonatomic, strong, readonly) UIColor *hairlineColor;

@property (nonatomic, strong, readonly) UIColor *navTintColor;
@property (nonatomic, strong, readonly) UIColor *navBarTopColor;
@property (nonatomic, strong, readonly) UIColor *navBarBottomColor;

@property (nonatomic, strong, readonly) UIColor *accentColor;
@property (nonatomic, strong, readonly) UIColor *accentDarkColor;
@property (nonatomic, strong, readonly) UIColor *greenColor;
@property (nonatomic, strong, readonly) UIColor *amberColor;
@property (nonatomic, strong, readonly) UIColor *redColor;
@property (nonatomic, strong, readonly) UIColor *blueColor;
@property (nonatomic, strong, readonly) UIColor *purpleColor;
@property (nonatomic, strong, readonly) UIColor *cyanColor;

+ (instancetype)current;
+ (instancetype)themeForSkin:(KMSkinType)skin;

+ (UIFont *)regularFont:(CGFloat)size;
+ (UIFont *)boldFont:(CGFloat)size;
+ (UIFont *)mediumFont:(CGFloat)size;
+ (UIFont *)monoFont:(CGFloat)size;
+ (UIFont *)monoBoldFont:(CGFloat)size;

+ (UIColor *)usageColorForPercent:(double)pct;
+ (UIColor *)pingColorForName:(NSString *)name index:(NSInteger)index;
+ (UIColor *)tierColorForCode:(NSString *)code;

- (void)applyToNavigationBar:(UINavigationBar *)navBar;
- (void)applyToTabBar:(UITabBar *)tabBar;
- (void)applyTableViewStyle:(UITableView *)tableView;
- (void)applyToSearchBar:(UISearchBar *)searchBar;
- (void)styleGroupedCell:(UITableViewCell *)cell;
- (void)willDisplayGroupedCell:(UITableViewCell *)cell;
- (UIView *)groupedHeaderViewForTableView:(UITableView *)tableView title:(NSString *)title height:(CGFloat *)outHeight;
- (UIView *)groupedFooterViewForTableView:(UITableView *)tableView title:(NSString *)title height:(CGFloat *)outHeight;

- (UITextField *)themedTextFieldWithPlaceholder:(NSString *)placeholder
                                           text:(NSString *)text
                                   keyboardType:(UIKeyboardType)kb
                                         secure:(BOOL)secure
                                  textAlignment:(NSTextAlignment)align;

+ (UITableViewCell *)formInputCellWithLabel:(NSString *)labelText
                                  textField:(UITextField *)textField
                                 labelWidth:(CGFloat)labelWidth
                                      theme:(KMTheme *)theme;

- (UIImage *)glossyButtonImageWithTopColor:(UIColor *)top
                               bottomColor:(UIColor *)bottom
                               borderColor:(UIColor *)border
                                    radius:(CGFloat)radius;

+ (void)drawEmbossedPanelInRect:(CGRect)rect
                        context:(CGContextRef)ctx
                          theme:(KMTheme *)theme
                         radius:(CGFloat)radius;

+ (void)drawRecessedWellInRect:(CGRect)rect
                       context:(CGContextRef)ctx
                         theme:(KMTheme *)theme
                        radius:(CGFloat)radius;

+ (void)drawAquaProgressInRect:(CGRect)rect
                       percent:(double)pct
                     fillColor:(UIColor *)color
                         theme:(KMTheme *)theme
                       context:(CGContextRef)ctx;

+ (void)drawGlowLEDAtCenter:(CGPoint)center
                     radius:(CGFloat)radius
                      color:(UIColor *)color
                     active:(BOOL)active
                    context:(CGContextRef)ctx;

@end
