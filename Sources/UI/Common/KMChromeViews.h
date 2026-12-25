#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, KMGlossyButtonStyle) {
    KMGlossyButtonStyleSilver = 0,
    KMGlossyButtonStyleCobalt,
    KMGlossyButtonStyleEmerald,
    KMGlossyButtonStyleRuby
};

@interface KMNavTitleView : UIButton

- (void)updateWithTitle:(NSString *)title subtitle:(NSString *)subtitle dotColor:(UIColor *)dotColor;

@end

@interface KMStatusPillView : UIView

- (void)updateWithText:(NSString *)text dotColor:(UIColor *)dotColor;

@end

@interface KMRegionFilterStrip : UIView

@property (nonatomic, copy) void (^onSelectFilter)(NSString *regionCode, BOOL offlineOnly);

- (void)updateWithRegions:(NSArray *)sortedRegions
               totalCount:(NSInteger)totalCount
             offlineCount:(NSInteger)offlineCount
           selectedRegion:(NSString *)selectedRegion
              offlineOnly:(BOOL)offlineOnly;

@end

@interface KMGlossyButton : UIButton

+ (instancetype)buttonWithTitle:(NSString *)title style:(KMGlossyButtonStyle)style;
- (void)applyStyle:(KMGlossyButtonStyle)style;

@end
