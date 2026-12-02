#import <UIKit/UIKit.h>
#import "SGTheme3DOverlay.h"
#import "SGThemes3DPage.h"

static NSString *const kSG3DMenuEnabledKey = @"com.spotifyglass.taurus.theme3d.enabled";
static NSString *const kSG3DMenuSelectedKey = @"com.spotifyglass.taurus.theme3d.selected";
static const NSInteger kSG3DFloatingButtonTag = 93039;

static void SGApply3DThemeOverlayNow(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [SGThemes3DMenu attachOverlayToKeyWindow];
    });
}

@interface SGThemes3DNavHelper : NSObject
+ (nullable UIViewController *)topViewController;
+ (void)open3DThemesPage;
@end

@implementation SGThemes3DNavHelper

+ (nullable UIViewController *)topViewControllerFrom:(nullable UIViewController *)vc {
    if (!vc) return nil;
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *visible = [(UINavigationController *)vc visibleViewController];
        return [self topViewControllerFrom:visible ?: vc];
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = [(UITabBarController *)vc selectedViewController];
        return [self topViewControllerFrom:selected ?: vc];
    }
    if (vc.presentedViewController) {
        return [self topViewControllerFrom:vc.presentedViewController];
    }
    return vc;
}

+ (nullable UIViewController *)topViewController {
    if (![NSThread isMainThread]) return nil;

    UIWindow *targetWindow = nil;
    UIWindow *fallbackWindow = nil;

    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *win in windowScene.windows) {
            if (![win isKindOfClass:[UIWindow class]] || win.isHidden || win.alpha <= 0.01) continue;
            if (win.isKeyWindow) {
                targetWindow = win;
                break;
            }
            if (!fallbackWindow) {
                fallbackWindow = win;
            }
        }
        if (targetWindow) break;
    }

    UIWindow *chosen = targetWindow ?: fallbackWindow;
    if (!chosen || !chosen.rootViewController) return nil;
    return [self topViewControllerFrom:chosen.rootViewController];
}

+ (void)open3DThemesPage {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *topVC = [self topViewController];
        if (!topVC || !topVC.isViewLoaded || !topVC.view.window) return;

        UIViewController *page = [SGThemes3DMenu makePageViewController];
        if (!page) return;

        if (topVC.navigationController) {
            [topVC.navigationController pushViewController:page animated:YES];
        } else {
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
            nav.modalPresentationStyle = UIModalPresentationAutomatic;
            [topVC presentViewController:nav animated:YES completion:nil];
        }
    });
}

@end

@interface SG3DFloatingActionTarget : NSObject
+ (instancetype)sharedTarget;
- (void)tapped3DThemesButton:(id)sender;
@end

@implementation SG3DFloatingActionTarget

+ (instancetype)sharedTarget {
    static SG3DFloatingActionTarget *target = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        target = [[self alloc] init];
    });
    return target;
}

- (void)tapped3DThemesButton:(id)sender {
    [SGThemes3DNavHelper open3DThemesPage];
}

@end

static BOOL SGViewHasTaurusLabel(UIView *view, NSInteger depth) {
    if (!view || depth > 8) return NO;
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *txt = [(UILabel *)view text];
        if ([txt isEqualToString:@"taurus"] ||
            [txt isEqualToString:@"Audio effects"] ||
            [txt isEqualToString:@"AirPods gestures"]) {
            return YES;
        }
    }
    NSArray<UIView *> *subs = [view.subviews copy];
    for (UIView *sub in subs) {
        if (SGViewHasTaurusLabel(sub, depth + 1)) {
            return YES;
        }
    }
    return NO;
}

static NSString *SGCurrent3DThemeName(void) {
    NSString *selected = [[NSUserDefaults standardUserDefaults] stringForKey:kSG3DMenuSelectedKey];
    return (selected.length > 0) ? selected : @"Christmas";
}

static NSString *SGCurrent3DButtonTitle(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL enabled = [defaults boolForKey:kSG3DMenuEnabledKey];
    NSString *selected = SGCurrent3DThemeName();
    return enabled ? [NSString stringWithFormat:@"3D: %@", selected] : @"3D Themes";
}

static void SGConfigureStandardButton(UIButton *btn, NSString *titleText) {
    NSString *themeName = SGCurrent3DThemeName();
    UIColor *accent = [SGTheme3DOverlay accentColorForThemeNamed:themeName];
    UIColor *secondary = [SGTheme3DOverlay secondaryColorForThemeNamed:themeName];

    btn.backgroundColor = [accent colorWithAlphaComponent:0.22];
    btn.layer.cornerRadius = 16.0;
    btn.layer.borderWidth = 1.0;
    btn.layer.borderColor = [secondary colorWithAlphaComponent:0.55].CGColor;
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [btn setTitle:titleText forState:UIControlStateNormal];
}

static void SGAttachFloating3DButtonSafely(UIViewController *vc) {
    if (![NSThread isMainThread]) return;
    if (!vc || ![vc isKindOfClass:[UIViewController class]]) return;
    if ([vc isKindOfClass:[UINavigationController class]] || [vc isKindOfClass:[UITabBarController class]]) return;
    if (!vc.isViewLoaded || !vc.view || !vc.view.window) return;
    if (!SGViewHasTaurusLabel(vc.view, 0)) return;

    NSString *labelText = SGCurrent3DButtonTitle();
    UIView *existingView = [vc.view viewWithTag:kSG3DFloatingButtonTag];
    UIButton *existing = [existingView isKindOfClass:[UIButton class]] ? (UIButton *)existingView : nil;

    if (!existing) {
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
        btn.tag = kSG3DFloatingButtonTag;
        btn.translatesAutoresizingMaskIntoConstraints = NO;
        SGConfigureStandardButton(btn, labelText);
        [btn addTarget:[SG3DFloatingActionTarget sharedTarget]
                action:@selector(tapped3DThemesButton:)
      forControlEvents:UIControlEventTouchUpInside];

        [vc.view addSubview:btn];
        [NSLayoutConstraint activateConstraints:@[
            [btn.heightAnchor constraintEqualToConstant:34.0],
            [btn.widthAnchor constraintGreaterThanOrEqualToConstant:96.0],
            [btn.trailingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.trailingAnchor constant:-16.0],
            [btn.bottomAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.bottomAnchor constant:-76.0]
        ]];
        existing = btn;
    } else {
        SGConfigureStandardButton(existing, labelText);
    }

    [vc.view bringSubviewToFront:existing];
}

%hook UIViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if ([self isKindOfClass:[SGThemes3DPageViewController class]]) {
        return;
    }
    SGApply3DThemeOverlayNow();
}

%end

%hook UINavigationController

- (void)pushViewController:(UIViewController *)viewController animated:(BOOL)animated {
    %orig;
    __weak UIViewController *weakVC = viewController;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *strongVC = weakVC;
        if (!strongVC) return;
        SGAttachFloating3DButtonSafely(strongVC);
        SGApply3DThemeOverlayNow();
    });
}

%end

%hook UIWindow

- (void)makeKeyAndVisible {
    %orig;
    SGApply3DThemeOverlayNow();
}

%end
