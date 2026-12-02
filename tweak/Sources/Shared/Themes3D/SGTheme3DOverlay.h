#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SGTheme3DOverlay : NSObject

+ (NSArray<NSString *> *)availableThemes;
+ (NSArray<NSString *> *)availableThemeNames;
+ (UIColor *)accentColorForThemeNamed:(nullable NSString *)themeName;
+ (UIColor *)secondaryColorForThemeNamed:(nullable NSString *)themeName;
+ (void)applyThemeNamed:(nullable NSString *)themeName toView:(nullable UIView *)hostView;
+ (void)applyThemeNamed:(nullable NSString *)themeName toView:(nullable UIView *)hostView enabled:(BOOL)enabled;
+ (void)removeFromView:(nullable UIView *)hostView;

@end

NS_ASSUME_NONNULL_END
