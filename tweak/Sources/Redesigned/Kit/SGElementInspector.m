#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "SGElementInspector.h"

@interface SGInspectorOverlayWindow : UIWindow
@property (nonatomic, strong) UIView *highlightBox;
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UITextView *infoText;
@property (nonatomic, weak) UIView *selectedView;
@property (nonatomic) BOOL pickMode;
@end

static SGInspectorOverlayWindow *sg_inspectorWin = nil;

static UIWindowScene *SGActiveScene(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) {
                return (UIWindowScene *)s;
            }
        }
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:UIWindowScene.class]) {
                return (UIWindowScene *)s;
            }
        }
    }
    return nil;
}

static UIWindow *SGMainKeyWindow(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) {
                if (w != sg_inspectorWin && !w.hidden && w.alpha > 0.01 && w.isKeyWindow) return w;
            }
            for (UIWindow *w in ws.windows) {
                if (w != sg_inspectorWin && !w.hidden && w.alpha > 0.01) return w;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return UIApplication.sharedApplication.keyWindow;
#pragma clang diagnostic pop
}

static UIView *SGDeepestHitView(UIView *root, CGPoint ptInRoot, UIView *ignore) {
    if (!root || root == ignore || root.hidden || root.alpha < 0.01) return nil;
    if (![root pointInside:ptInRoot withEvent:nil]) return nil;
    for (UIView *sub in [root.subviews reverseObjectEnumerator]) {
        CGPoint p = [root convertPoint:ptInRoot toView:sub];
        UIView *hit = SGDeepestHitView(sub, p, ignore);
        if (hit) return hit;
    }
    return root;
}

static NSString *SGViewReport(UIView *v) {
    if (!v) return @"No view selected.";
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    [lines addObject:[NSString stringWithFormat:@"Class: %@", NSStringFromClass(v.class)]];
    [lines addObject:[NSString stringWithFormat:@"Frame: (%.1f, %.1f) %.1fx%.1f", v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height]];
    [lines addObject:[NSString stringWithFormat:@"Bounds: (%.1f, %.1f) %.1fx%.1f", v.bounds.origin.x, v.bounds.origin.y, v.bounds.size.width, v.bounds.size.height]];
    [lines addObject:[NSString stringWithFormat:@"Hidden: %@ | Alpha: %.2f | Clips: %@", v.hidden ? @"YES" : @"NO", v.alpha, v.clipsToBounds ? @"YES" : @"NO"]];
    if (v.accessibilityIdentifier.length) {
        [lines addObject:[NSString stringWithFormat:@"ID: %@", v.accessibilityIdentifier]];
    }
    if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) {
        [lines addObject:[NSString stringWithFormat:@"Text: %@", ((UILabel *)v).text]];
    } else if ([v isKindOfClass:UIButton.class]) {
        NSString *bt = [((UIButton *)v) titleForState:UIControlStateNormal];
        if (bt.length) [lines addObject:[NSString stringWithFormat:@"Button: %@", bt]];
    } else if ([v isKindOfClass:UICollectionView.class]) {
        UICollectionView *cv = (UICollectionView *)v;
        NSInteger items = 0;
        for (NSInteger s = 0; s < cv.numberOfSections; s++) items += [cv numberOfItemsInSection:s];
        [lines addObject:[NSString stringWithFormat:@"CollectionView: %ld secs, %ld items, %lu vis", (long)cv.numberOfSections, (long)items, (unsigned long)cv.visibleCells.count]];
    } else if ([v isKindOfClass:UITableView.class]) {
        UITableView *tv = (UITableView *)v;
        NSInteger rows = 0;
        for (NSInteger s = 0; s < tv.numberOfSections; s++) rows += [tv numberOfRowsInSection:s];
        [lines addObject:[NSString stringWithFormat:@"TableView: %ld secs, %ld rows, %lu vis", (long)tv.numberOfSections, (long)rows, (unsigned long)tv.visibleCells.count]];
    }

    NSMutableArray<NSString *> *chain = [NSMutableArray array];
    for (UIView *cur = v.superview; cur; cur = cur.superview) {
        [chain addObject:NSStringFromClass(cur.class)];
        if (chain.count >= 6) break;
    }
    if (chain.count) {
        [lines addObject:[NSString stringWithFormat:@"Supers: %@", [chain componentsJoinedByString:@" -> "]]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

@implementation SGInspectorOverlayWindow

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    [self setupInspectorUIWithWidth:frame.size.width];
    return self;
}

- (instancetype)initWithWindowScene:(UIWindowScene *)windowScene API_AVAILABLE(ios(13.0)) {
    if (!(self = [super initWithWindowScene:windowScene])) return nil;
    self.frame = windowScene.coordinateSpace.bounds;
    [self setupInspectorUIWithWidth:self.bounds.size.width];
    return self;
}

- (void)setupInspectorUIWithWidth:(CGFloat)w {
    self.backgroundColor = UIColor.clearColor;
    self.windowLevel = UIWindowLevelAlert + 100;
    self.pickMode = YES;

    _highlightBox = [[UIView alloc] initWithFrame:CGRectZero];
    _highlightBox.layer.borderColor = UIColor.systemRedColor.CGColor;
    _highlightBox.layer.borderWidth = 2.0;
    _highlightBox.backgroundColor = [[UIColor systemRedColor] colorWithAlphaComponent:0.15];
    _highlightBox.userInteractionEnabled = NO;
    _highlightBox.hidden = YES;
    [self addSubview:_highlightBox];

    CGFloat panelW = w - 24;
    _panelView = [[UIView alloc] initWithFrame:CGRectMake(12, 54, panelW, 210)];
    _panelView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.92];
    _panelView.layer.cornerRadius = 12;
    _panelView.layer.borderWidth = 1;
    _panelView.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.2].CGColor;
    [self addSubview:_panelView];

    UIButton *pickBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    pickBtn.frame = CGRectMake(10, 8, 76, 28);
    [pickBtn setTitle:@"Pick: ON" forState:UIControlStateNormal];
    pickBtn.tintColor = UIColor.systemGreenColor;
    pickBtn.tag = 101;
    [pickBtn addTarget:self action:@selector(togglePick:) forControlEvents:UIControlEventTouchUpInside];
    [_panelView addSubview:pickBtn];

    UIButton *parentBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    parentBtn.frame = CGRectMake(92, 8, 66, 28);
    [parentBtn setTitle:@"Super" forState:UIControlStateNormal];
    parentBtn.tintColor = UIColor.systemCyanColor;
    [parentBtn addTarget:self action:@selector(selectSuper) forControlEvents:UIControlEventTouchUpInside];
    [_panelView addSubview:parentBtn];

    UIButton *hideBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    hideBtn.frame = CGRectMake(164, 8, 76, 28);
    [hideBtn setTitle:@"Hide/Show" forState:UIControlStateNormal];
    hideBtn.tintColor = UIColor.systemYellowColor;
    [hideBtn addTarget:self action:@selector(toggleSelectedHidden) forControlEvents:UIControlEventTouchUpInside];
    [_panelView addSubview:hideBtn];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(panelW - 58, 8, 48, 28);
    [closeBtn setTitle:@"Close" forState:UIControlStateNormal];
    closeBtn.tintColor = UIColor.systemRedColor;
    [closeBtn addTarget:self action:@selector(closeInspector) forControlEvents:UIControlEventTouchUpInside];
    [_panelView addSubview:closeBtn];

    _infoText = [[UITextView alloc] initWithFrame:CGRectMake(10, 40, panelW - 20, 160)];
    _infoText.editable = NO;
    _infoText.backgroundColor = UIColor.clearColor;
    _infoText.textColor = UIColor.whiteColor;
    _infoText.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    _infoText.text = @"Tap any element on screen to inspect it.";
    [_panelView addSubview:_infoText];
}

- (void)togglePick:(UIButton *)sender {
    self.pickMode = !self.pickMode;
    [sender setTitle:(self.pickMode ? @"Pick: ON" : @"Pick: OFF") forState:UIControlStateNormal];
    sender.tintColor = self.pickMode ? UIColor.systemGreenColor : UIColor.systemGrayColor;
}

- (void)selectSuper {
    if (self.selectedView.superview) {
        [self inspectView:self.selectedView.superview];
    }
}

- (void)toggleSelectedHidden {
    if (!self.selectedView) return;
    self.selectedView.hidden = !self.selectedView.hidden;
    [self inspectView:self.selectedView];
}

- (void)closeInspector {
    SGShowElementInspector(NO);
}

- (void)inspectView:(UIView *)view {
    self.selectedView = view;
    if (!view || !view.window) {
        self.highlightBox.hidden = YES;
        self.infoText.text = @"Selected view is no longer in a window.";
        return;
    }
    CGRect rectInSelf = [view convertRect:view.bounds toView:self];
    self.highlightBox.frame = rectInSelf;
    self.highlightBox.hidden = NO;
    self.infoText.text = SGViewReport(view);
    NSLog(@"[SGElement] %@", [self.infoText.text stringByReplacingOccurrencesOfString:@"\n" withString:@" | "]);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (CGRectContainsPoint(self.panelView.frame, point)) return YES;
    if (!self.pickMode) return NO;
    UIWindow *targetWin = SGMainKeyWindow();
    if (!targetWin) return NO;
    CGPoint ptInTarget = [self convertPoint:point toView:targetWin];
    UIView *hit = SGDeepestHitView(targetWin, ptInTarget, nil);
    if (hit) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self inspectView:hit];
        });
    }
    return NO;
}

@end

void SGShowElementInspector(BOOL show) {
    dispatch_block_t work = ^{
        if (!show) {
            sg_inspectorWin.hidden = YES;
            sg_inspectorWin = nil;
            return;
        }
        if (!sg_inspectorWin) {
            UIWindowScene *ws = SGActiveScene();
            CGRect bounds = ws ? ws.coordinateSpace.bounds : UIScreen.mainScreen.bounds;
            if (@available(iOS 13.0, *)) {
                sg_inspectorWin = ws ? [[SGInspectorOverlayWindow alloc] initWithWindowScene:ws] : [[SGInspectorOverlayWindow alloc] initWithFrame:bounds];
            } else {
                sg_inspectorWin = [[SGInspectorOverlayWindow alloc] initWithFrame:bounds];
            }
        }
        sg_inspectorWin.hidden = NO;
        [sg_inspectorWin makeKeyAndVisible];
    };
    if (NSThread.isMainThread) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

void SGToggleElementInspector(void) {
    BOOL currentlyShown = (sg_inspectorWin && !sg_inspectorWin.hidden);
    SGShowElementInspector(!currentlyShown);
}

void SGInspectTargetView(UIView *target) {
    SGShowElementInspector(YES);
    dispatch_async(dispatch_get_main_queue(), ^{
        [sg_inspectorWin inspectView:target];
    });
}
