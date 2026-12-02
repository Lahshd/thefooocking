#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "Shared/ImmersiveUI/SGRImmersiveUIConfig.h"

static void SGRApplyQueueTintToView(UIView *view) {
    if (!view || view.hidden || view.alpha < 0.01) return;
    SGRImmersiveUIConfig *cfg = [SGRImmersiveUIConfig sharedConfig];
    if (!cfg.isEnabled || !cfg.queueTintEnabled) return;

    NSString *cls = NSStringFromClass(view.class);
    if ([cls containsString:@"Queue"] || [cls containsString:@"UpNext"] || [cls containsString:@"NowPlaying"]) {
        UIColor *surface = cfg.accentSurfaceColor ?: [UIColor colorWithRed:0.16 green:0.10 blue:0.12 alpha:1.0];
        if (![view isKindOfClass:UIScrollView.class]) {
            view.backgroundColor = surface;
        }
    }
    for (UIView *sub in view.subviews) {
        SGRApplyQueueTintToView(sub);
    }
}

%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (self.isViewLoaded) {
        SGRApplyQueueTintToView(self.view);
    }
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (self.isViewLoaded) {
        SGRApplyQueueTintToView(self.view);
    }
}

%end

%ctor {
    %init;
    [[NSNotificationCenter defaultCenter] addObserverForName:SGRImmersiveUIConfigDidChangeNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification * _Nonnull note) {
        for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *window in scene.windows) {
                if (window.rootViewController && window.rootViewController.isViewLoaded) {
                    SGRApplyQueueTintToView(window.rootViewController.view);
                }
            }
        }
    }];
}
