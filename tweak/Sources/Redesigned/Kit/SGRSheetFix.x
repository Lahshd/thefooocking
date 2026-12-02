#import "Core/SGCore.h"

%hook UISheetPresentationController

// This is called right before the bottom sheet lays out its views.
// We can use this to ensure the background isn't completely transparent.
- (void)containerViewWillLayoutSubviews {
    %orig;
    
    UIView *container = self.containerView;
    if (!container) return;

    // Check if the container or the presented view has a transparent background
    BOOL containerIsClear = !container.backgroundColor || [container.backgroundColor isEqual:[UIColor clearColor]];
    
    UIViewController *presentedVC = self.presentedViewController;
    BOOL viewIsClear = presentedVC && (!presentedVC.view.backgroundColor || [presentedVC.view.backgroundColor isEqual:[UIColor clearColor]]);

    // If they are clear (causing the bug), force a dark, opaque background
    if (containerIsClear || viewIsClear) {
        // Using a dark grey that matches Spotify's dark mode
        UIColor *solidDarkBackground = [UIColor colorWithRed:0.12 green:0.12 blue:0.12 alpha:1.0];
        
        if (containerIsClear) {
            container.backgroundColor = solidDarkBackground;
        }
        
        if (viewIsClear && presentedVC) {
            presentedVC.view.backgroundColor = solidDarkBackground;
        }
        
        // If you want to keep the "Glass" look but fix the bleed-through,
        // you could use a UIBlurEffect here instead of a solid color:
        /*
        if (containerIsClear) {
            UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
            blur.frame = container.bounds;
            blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [container insertSubview:blur atIndex:0];
        }
        */
    }
}

%end