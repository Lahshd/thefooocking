#import "Core/SGCore.h"
#import <MediaPlayer/MediaPlayer.h>

@interface SPTPlayerViewController : UIViewController
@end

static void SGRecursiveUpdatePlayButton(UIView *view, BOOL isPlaying) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:[UIButton class]]) {
            UIButton *btn = (UIButton *)subview;
            if ([btn.accessibilityLabel containsString:@"Play"] || [btn.accessibilityLabel containsString:@"Pause"]) {
                UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightBold];
                UIImage *newIcon = isPlaying ? [UIImage systemImageNamed:@"pause.fill" withConfiguration:config] : [UIImage systemImageNamed:@"play.fill" withConfiguration:config];
                [btn setImage:newIcon forState:UIControlStateNormal];
                btn.accessibilityLabel = isPlaying ? @"Pause" : @"Play";
            }
        }
        SGRecursiveUpdatePlayButton(subview, isPlaying);
    }
}

%hook SPTPlayerViewController 

- (void)viewDidLayoutSubviews {
    %orig;
    
    for (UIView *subview in self.view.subviews) {
        if ([subview isKindOfClass:[UIImageView class]] || [subview isKindOfClass:[UIButton class]]) {
            if (subview.frame.size.width > 100 && subview.frame.size.height > 100) {
                subview.hidden = YES; 
            }
        }
    }
    
    BOOL isPlaying = [MPMusicPlayerController systemMusicPlayer].playbackState == MPMusicPlaybackStatePlaying;
    SGRecursiveUpdatePlayButton(self.view, isPlaying);
}

%end

%hook UIView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hitView = %orig;
    
    if (hitView && [hitView isKindOfClass:[UIVisualEffectView class]]) {
        return nil;
    }
    
    return hitView;
}

%end

%ctor {
    %init;
    SGLog(@"[Taurus] PlayerFix loaded: Touch interception and Play/Pause state patched.");
}