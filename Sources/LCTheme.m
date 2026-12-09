#import "LCTheme.h"

static NSString *const kLCThemeModeKey = @"litechat.themeMode";

@implementation LCTheme

+ (LCThemeMode)currentMode {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:kLCThemeModeKey] == nil) {
        return LCThemeModeDark;
    }
    NSInteger v = [ud integerForKey:kLCThemeModeKey];
    if (v < LCThemeModeDark || v > LCThemeModeSystem) return LCThemeModeDark;
    return (LCThemeMode)v;
}

+ (void)setMode:(LCThemeMode)mode {
    [[NSUserDefaults standardUserDefaults] setInteger:(NSInteger)mode forKey:kLCThemeModeKey];
}

+ (BOOL)isDarkEffective {
    LCThemeMode mode = [self currentMode];
    if (mode == LCThemeModeDark) return YES;
    if (mode == LCThemeModeLight) return NO;
#if defined(__IPHONE_13_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_13_0
    if (@available(iOS 13.0, *)) {
        UIUserInterfaceStyle style = [UITraitCollection currentTraitCollection].userInterfaceStyle;
        return style == UIUserInterfaceStyleDark;
    }
#endif
    return YES;
}

+ (UIColor *)backgroundPrimary {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.067 green:0.075 blue:0.094 alpha:1.0]
        : [UIColor colorWithRed:0.973 green:0.976 blue:0.988 alpha:1.0];
}

+ (UIColor *)backgroundElevated {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.110 green:0.122 blue:0.153 alpha:1.0]
        : [UIColor colorWithRed:1.000 green:1.000 blue:1.000 alpha:1.0];
}

+ (UIColor *)backgroundGrouped {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.055 green:0.063 blue:0.078 alpha:1.0]
        : [UIColor colorWithRed:0.949 green:0.953 blue:0.969 alpha:1.0];
}

+ (UIColor *)userBubbleColor {
    return [UIColor colorWithRed:0.165 green:0.420 blue:0.960 alpha:1.0];
}

+ (UIColor *)assistantBubbleColor {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.125 green:0.137 blue:0.173 alpha:1.0]
        : [UIColor colorWithRed:0.929 green:0.937 blue:0.957 alpha:1.0];
}

+ (UIColor *)thoughtBubbleColor {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.145 green:0.129 blue:0.204 alpha:1.0]
        : [UIColor colorWithRed:0.937 green:0.922 blue:0.976 alpha:1.0];
}

+ (UIColor *)codeBackgroundColor {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.082 green:0.090 blue:0.114 alpha:1.0]
        : [UIColor colorWithRed:0.890 green:0.902 blue:0.925 alpha:1.0];
}

+ (UIColor *)borderColor {
    return [self isDarkEffective]
        ? [UIColor colorWithWhite:1.0 alpha:0.12]
        : [UIColor colorWithWhite:0.0 alpha:0.10];
}

+ (UIColor *)textPrimary {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.945 green:0.957 blue:0.976 alpha:1.0]
        : [UIColor colorWithRed:0.082 green:0.094 blue:0.125 alpha:1.0];
}

+ (UIColor *)textSecondary {
    return [self isDarkEffective]
        ? [UIColor colorWithRed:0.596 green:0.635 blue:0.710 alpha:1.0]
        : [UIColor colorWithRed:0.392 green:0.427 blue:0.494 alpha:1.0];
}

+ (UIColor *)textOnUserBubble {
    return [UIColor whiteColor];
}

+ (UIColor *)accentBlue {
    return [UIColor colorWithRed:0.220 green:0.525 blue:0.980 alpha:1.0];
}

+ (UIColor *)accentGreen {
    return [UIColor colorWithRed:0.188 green:0.765 blue:0.486 alpha:1.0];
}

+ (UIColor *)accentAmber {
    return [UIColor colorWithRed:0.957 green:0.651 blue:0.165 alpha:1.0];
}

+ (UIColor *)accentRed {
    return [UIColor colorWithRed:0.937 green:0.314 blue:0.333 alpha:1.0];
}

+ (UIColor *)accentPurple {
    return [UIColor colorWithRed:0.635 green:0.467 blue:0.988 alpha:1.0];
}

+ (UIFont *)monoFontOfSize:(CGFloat)size {
    UIFont *f = [UIFont fontWithName:@"Menlo" size:size];
    if (f) return f;
    f = [UIFont fontWithName:@"Courier" size:size];
    return f ?: [UIFont systemFontOfSize:size];
}

+ (NSLayoutYAxisAnchor *)safeTopAnchorForViewController:(UIViewController *)vc {
#if defined(__IPHONE_11_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_11_0
    if (@available(iOS 11.0, *)) {
        return vc.view.safeAreaLayoutGuide.topAnchor;
    }
#endif
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return vc.topLayoutGuide.bottomAnchor;
#pragma clang diagnostic pop
}

+ (NSLayoutYAxisAnchor *)safeBottomAnchorForViewController:(UIViewController *)vc {
#if defined(__IPHONE_11_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_11_0
    if (@available(iOS 11.0, *)) {
        return vc.view.safeAreaLayoutGuide.bottomAnchor;
    }
#endif
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return vc.bottomLayoutGuide.topAnchor;
#pragma clang diagnostic pop
}

+ (UITableViewStyle)preferredGroupedTableStyle {
#if defined(__IPHONE_13_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_13_0
    if (@available(iOS 13.0, *)) {
        return UITableViewStyleInsetGrouped;
    }
#endif
    return UITableViewStyleGrouped;
}

@end
