#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LCThemeMode) {
    LCThemeModeDark = 0,
    LCThemeModeLight = 1,
    LCThemeModeSystem = 2
};

@interface LCTheme : NSObject

+ (LCThemeMode)currentMode;
+ (void)setMode:(LCThemeMode)mode;
+ (BOOL)isDarkEffective;

+ (UIColor *)backgroundPrimary;
+ (UIColor *)backgroundElevated;
+ (UIColor *)backgroundGrouped;
+ (UIColor *)userBubbleColor;
+ (UIColor *)assistantBubbleColor;
+ (UIColor *)thoughtBubbleColor;
+ (UIColor *)codeBackgroundColor;
+ (UIColor *)borderColor;

+ (UIColor *)textPrimary;
+ (UIColor *)textSecondary;
+ (UIColor *)textOnUserBubble;

+ (UIColor *)accentBlue;
+ (UIColor *)accentGreen;
+ (UIColor *)accentAmber;
+ (UIColor *)accentRed;
+ (UIColor *)accentPurple;

+ (UIFont *)monoFontOfSize:(CGFloat)size;
+ (NSLayoutYAxisAnchor *)safeTopAnchorForViewController:(UIViewController *)vc;
+ (NSLayoutYAxisAnchor *)safeBottomAnchorForViewController:(UIViewController *)vc;
+ (UITableViewStyle)preferredGroupedTableStyle;

@end

NS_ASSUME_NONNULL_END
