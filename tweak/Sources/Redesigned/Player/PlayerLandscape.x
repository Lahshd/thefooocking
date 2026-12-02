#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "Shared/Player/PlayerState.h"
#import "Player.h"

static const CGFloat kSide = 32, kCoverGap = 16, kControlSide = 44, kColumnShare = 0.38;
static const NSTimeInterval kLandscapeRest = 4;

static UIWindow *sg_window;
static BOOL sg_shut;

#pragma mark - the screen

@interface SGRLandscapeLyricsController : UIViewController <SGPlayerStateObserver, UIGestureRecognizerDelegate>
@end

@implementation SGRLandscapeLyricsController {
    SGRArtworkField *_field;
    UIView *_motionPreview;
    UIImageView *_cover;
    SGMarqueeLabel *_title, *_artist;
    UIStackView *_controls;
    UIButton *_play, *_close;
    UIView *_stage;
    SGRKaraokeView *_lyrics;
    NSTimer *_rest;
    UITapGestureRecognizer *_hide;
    UIView *_shield;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return sg_window.rootViewController == self ? UIInterfaceOrientationMaskLandscape : UIInterfaceOrientationMaskPortrait;
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
    return YES;
}

static UIButton *controlButton(NSString *symbol, CGFloat size, NSString *label, SEL action, id target) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
    button.tintColor = UIColor.whiteColor;
    button.accessibilityLabel = label;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [button.widthAnchor constraintEqualToConstant:kControlSide].active = YES;
    [button.heightAnchor constraintEqualToConstant:kControlSide].active = YES;
    return button;
}

- (void)updatePlayButtonPaused:(BOOL)paused {
    NSString *symbol = paused ? @"play.fill" : @"pause.fill";
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightBold];
    UIImage *image = [UIImage systemImageNamed:symbol withConfiguration:config];
    [_play setImage:image forState:UIControlStateNormal];
    _play.accessibilityLabel = paused ? @"Play" : @"Pause";
}

- (void)applyFonts {
    _title.font = SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryExtraExtraExtraLarge);
    _artist.font = SGRFont(UIFontTextStyleCallout, UIFontWeightRegular, UIContentSizeCategoryExtraExtraExtraLarge);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self applyFonts];
    [self.view setNeedsLayout];
}

- (void)refreshMotionArtAnimated:(BOOL)animated {
    BOOL wantAnimated = (SGRPlayerBackground() == SGRPlayerBackgroundAnimated);
    __weak SGRLandscapeLyricsController *weakSelf = self;
    void (^arrived)(void) = !self.view.window ? nil : ^{
        SGRLandscapeLyricsController *strongSelf = weakSelf;
        if (strongSelf && strongSelf.view.window) [strongSelf refreshMotionArtAnimated:YES];
    };
    void (^apply)(void) = ^{
        [self->_motionPreview removeFromSuperview];
        self->_motionPreview = wantAnimated ? SGRPlayerMotionPreview(arrived) : nil;
        if (self->_motionPreview) {
            self->_motionPreview.frame = self.view.bounds;
            [self.view insertSubview:self->_motionPreview aboveSubview:self->_field];
        }
        self->_field.motionHeld = SGPlayerState().isPaused || self->_motionPreview != nil;
    };
    if (animated && self.view.window) {
        [UIView transitionWithView:self.view duration:SGRCrossfade
                           options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowAnimatedContent
                        animations:apply completion:nil];
    } else {
        apply();
    }
    [self.view setNeedsLayout];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;

    _field = [[SGRArtworkField alloc] initWithFrame:self.view.bounds];
    _field.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _field.showsBackdrop = YES;
    _field.fluid = YES;
    NSString *identity = nil;
    UIImage *art = SGRNowPlayingArtwork(NULL, &identity);
    if (art) [_field setArtwork:art identity:identity animated:NO];
    [self.view addSubview:_field];

    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = SGRRadiusArtwork;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _cover.image = art;
    [self.view addSubview:_cover];

    _title = [SGMarqueeLabel new];
    _title.textColor = UIColor.whiteColor;
    _artist = [SGMarqueeLabel new];
    _artist.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    [self applyFonts];
    [self.view addSubview:_title];
    [self.view addSubview:_artist];

    _close = controlButton(@"arrow.down.right.and.arrow.up.left", 17, @"Exit full screen", @selector(turnBack), self);
    [self.view addSubview:_close];

    _play = controlButton(@"pause.fill", 30, @"Pause", @selector(togglePlay), self);
    _controls = [[UIStackView alloc] initWithArrangedSubviews:@[
        controlButton(@"backward.fill", 24, @"Previous track", @selector(previous), self), _play,
        controlButton(@"forward.fill", 24, @"Next track", @selector(next), self),
    ]];
    _controls.distribution = UIStackViewDistributionEqualSpacing;
    _controls.alignment = UIStackViewAlignmentCenter;
    [self.view addSubview:_controls];

    _stage = [UIView new];
    [self.view addSubview:_stage];
    _lyrics = [[SGRKaraokeView alloc] initWithFrame:CGRectZero];
    _lyrics.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _lyrics.extrasEnabled = SGEnabled(SGRKeyPlayerTranslateButton);
    [_stage addSubview:_lyrics];
    __weak SGRLandscapeLyricsController *weakSelf = self;
    _lyrics.browsingBegan = ^{ [weakSelf rest]; };

    _hide = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(rest)];
    _hide.cancelsTouchesInView = NO;
    _hide.delegate = self;
    [self.view addGestureRecognizer:_hide];

    _shield = [[UIView alloc] initWithFrame:self.view.bounds];
    _shield.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _shield.accessibilityElementsHidden = YES;
    [_shield addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(wake)]];
    [_shield addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(wake)]];

    SGAddPlayerStateObserver(self);
    [self playerStateDidChange:SGPlayerState()];
    [self refreshMotionArtAnimated:NO];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(artworkChanged)
        name:SGRNowPlayingArtworkDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(wake)
        name:UIAccessibilityVoiceOverStatusDidChangeNotification object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_rest invalidate];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == _hide) {
        UIView *view = touch.view;
        while (view) {
            if (view == _controls || view == _close) return NO;
            view = view.superview;
        }
    }
    return YES;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = UIEdgeInsetsInsetRect(self.view.bounds, self.view.safeAreaInsets);
    CGFloat column = round(safe.size.width * kColumnShare);
    CGFloat left = CGRectGetMinX(safe) + kSide;
    CGFloat titleHeight = ceil(_title.font.lineHeight), artistHeight = ceil(_artist.font.lineHeight);
    CGFloat textHeight = MAX(titleHeight + artistHeight, kControlSide), controlsHeight = kControlSide;
    CGFloat side = MIN(column - kSide, safe.size.height - 2 * kSide - textHeight - controlsHeight - 2 * kCoverGap);
    CGFloat top = CGRectGetMidY(safe) - (side + kCoverGap + textHeight + kCoverGap + controlsHeight) / 2;
    _field.frame = self.view.bounds;
    if (_motionPreview) _motionPreview.frame = self.view.bounds;
    _cover.frame = CGRectMake(left, top, side, side);
    CGFloat textTop = CGRectGetMaxY(_cover.frame) + kCoverGap;
    CGFloat closeX = left + side - kControlSide + 8;
    _close.frame = CGRectMake(closeX, textTop + (textHeight - kControlSide) / 2, kControlSide, kControlSide);
    CGFloat labelWidth = MAX(0, closeX - left - 4);
    _title.frame = CGRectMake(left, textTop + (textHeight - titleHeight - artistHeight) / 2, labelWidth, titleHeight);
    _artist.frame = CGRectMake(left, CGRectGetMaxY(_title.frame), labelWidth, artistHeight);
    _controls.frame = CGRectMake(left + side * 0.1, textTop + textHeight + kCoverGap, side * 0.8, controlsHeight);
    CGFloat linesLeft = left + side + kSide;
    _stage.frame = CGRectMake(linesLeft, CGRectGetMinY(safe), CGRectGetMaxX(safe) - linesLeft, safe.size.height);
    _lyrics.frame = _stage.bounds;
    if (_shield.superview) {
        _shield.frame = self.view.bounds;
        [self.view insertSubview:_shield belowSubview:_controls];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self refreshMotionArtAnimated:NO];
    [self restartRest];
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    UIWindow *window = self.view.window;
    if (!window || window != sg_window || size.width <= size.height) return;
    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        window.alpha = 1;
    } completion:nil];
}

- (void)artworkChanged {
    NSString *identity = nil;
    UIImage *art = SGRNowPlayingArtwork(NULL, &identity);
    if (!art) return;
    UIImageView *cover = _cover;
    [UIView transitionWithView:cover duration:SGRCrossfade options:UIViewAnimationOptionTransitionCrossDissolve
        animations:^{ cover.image = art; } completion:nil];
    [_field setArtwork:art identity:identity animated:YES];
    [self refreshMotionArtAnimated:YES];
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!state) return;
    NSDictionary *metadata = [state.track.metadata isKindOfClass:NSDictionary.class] ? state.track.metadata : nil;
    NSDictionary *edit = SGTrackEditFor(SGURIString(state.track.URI), metadata[@"album_uri"]);
    NSString *title = edit[@"title"];
    NSString *artist = edit[@"artist"];
    _title.text = [title isKindOfClass:NSString.class] && title.length ? title : state.track.trackTitle;
    _artist.text = [artist isKindOfClass:NSString.class] && artist.length ? artist : state.track.artistName;
    [self updatePlayButtonPaused:state.isPaused];
    _field.motionHeld = state.isPaused || _motionPreview != nil;
    [self refreshMotionArtAnimated:NO];
    if (state.isPaused) [self setControlsShown:YES];
    else if (!_rest && !_shield.superview) [self restartRest];
}

#pragma mark - controls

- (id<SPTPlayer>)player {
    id player = SGKaraokePlayer();
    BOOL valid = [player conformsToProtocol:@protocol(SPTPlayer)] ||
                 ([player respondsToSelector:@selector(pause:)] && [player respondsToSelector:@selector(resume:)]);
    return valid ? player : nil;
}

- (void)togglePlay {
    id<SPTPlayer> player = self.player;
    BOOL currentlyPaused = SGPlayerState().isPaused;
    if (currentlyPaused) {
        if ([player respondsToSelector:@selector(resume:)]) [player resume:nil];
        [self updatePlayButtonPaused:NO];
    } else {
        if ([player respondsToSelector:@selector(pause:)]) [player pause:nil];
        [self updatePlayButtonPaused:YES];
    }
    [self restartRest];
}

- (void)previous {
    [self.player skipToPreviousTrackWithOptions:nil];
    [self restartRest];
}

- (void)next {
    [self.player skipToNextTrackWithOptions:nil];
    [self restartRest];
}

- (void)turnBack {
    sg_shut = YES;
    SGRPlayerShowLandscape(NO);
}

- (BOOL)accessibilityPerformEscape {
    [self turnBack];
    return YES;
}

- (void)rest {
    if (!UIAccessibilityIsVoiceOverRunning()) [self setControlsShown:NO];
}

- (void)wake {
    [self setControlsShown:YES];
}

- (void)setControlsShown:(BOOL)shown {
    [_rest invalidate];
    _rest = nil;
    _hide.enabled = shown;
    if (shown) {
        [_shield removeFromSuperview];
    } else if (!_shield.superview) {
        _shield.frame = self.view.bounds;
        [self.view insertSubview:_shield belowSubview:_controls];
    }
    SGRAnimate(shown ? SGRMotionRespond : SGRMotionFade, ^{
        for (UIView *view in @[self->_controls, self->_close, self->_title, self->_artist]) view.alpha = shown ? 1 : 0;
        self->_lyrics.extrasHidden = !shown;
    }, nil);
    if (shown) [self restartRest];
}

- (void)restartRest {
    [_rest invalidate];
    _rest = nil;
    if (!SGEnabled(SGRKeyLyricsLandscapeAutoHide) || SGPlayerState().isPaused || UIAccessibilityIsVoiceOverRunning()) return;
    __weak SGRLandscapeLyricsController *weakSelf = self;
    _rest = [NSTimer scheduledTimerWithTimeInterval:kLandscapeRest repeats:NO block:^(NSTimer *timer) {
        SGRLandscapeLyricsController *strongSelf = weakSelf;
        if (strongSelf.presentedViewController) [strongSelf restartRest];
        else [strongSelf rest];
    }];
}

@end

#pragma mark - exported functions

static UIWindowScene *sgActiveWindowScene(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] && scene.activationState == UISceneActivationStateForegroundActive) {
            return (UIWindowScene *)scene;
        }
    }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class]) {
            return (UIWindowScene *)scene;
        }
    }
    return nil;
}

static UIWindow *sgEnsureLandscapeWindow(void) {
    if (sg_window) return sg_window;
    UIWindowScene *scene = sgActiveWindowScene();
    if (!scene) return nil;
    UIWindow *window = [[UIWindow alloc] initWithWindowScene:scene];
    window.windowLevel = UIWindowLevelAlert + 1;
    window.backgroundColor = UIColor.blackColor;
    window.hidden = YES;
    window.rootViewController = [SGRLandscapeLyricsController new];
    sg_window = window;
    return sg_window;
}

void SGRPlayerShowLandscape(BOOL show) {
    void (^work)(void) = ^{
        UIWindow *window = sgEnsureLandscapeWindow();
        if (!window) return;
        if (show) {
            sg_shut = NO;
            if (![window.rootViewController isKindOfClass:SGRLandscapeLyricsController.class]) {
                window.rootViewController = [SGRLandscapeLyricsController new];
            }
            window.hidden = NO;
            [window makeKeyAndVisible];
            [window.rootViewController setNeedsUpdateOfSupportedInterfaceOrientations];
            if (@available(iOS 16.0, *)) {
                UIWindowScene *scene = window.windowScene ?: sgActiveWindowScene();
                if (scene) {
                    UIWindowSceneGeometryPreferencesIOS *prefs = [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskLandscape];
                    [scene requestGeometryUpdateWithPreferences:prefs errorHandler:nil];
                }
            }
            if ([window.rootViewController isKindOfClass:SGRLandscapeLyricsController.class]) {
                [(SGRLandscapeLyricsController *)window.rootViewController wake];
            }
        } else {
            window.hidden = YES;
            if (window.isKeyWindow) {
                [window resignKeyWindow];
            }
            if (@available(iOS 16.0, *)) {
                UIWindowScene *scene = window.windowScene ?: sgActiveWindowScene();
                if (scene) {
                    UIWindowSceneGeometryPreferencesIOS *prefs = [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskPortrait];
                    [scene requestGeometryUpdateWithPreferences:prefs errorHandler:nil];
                }
            }
        }
    };
    if (NSThread.isMainThread) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

void SGRPlayerLyricsOrientationChanged(void) {
    void (^work)(void) = ^{
        BOOL allowed = SGEnabled(SGRKeyLandscapeLyrics);
        if (!allowed && sg_window) {
            sg_shut = YES;
            sg_window.hidden = YES;
            if (sg_window.isKeyWindow) {
                [sg_window resignKeyWindow];
            }
        }
        if (@available(iOS 16.0, *)) {
            UIInterfaceOrientationMask mask = allowed ? UIInterfaceOrientationMaskAllButUpsideDown : UIInterfaceOrientationMaskPortrait;
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if ([scene isKindOfClass:UIWindowScene.class]) {
                    UIWindowSceneGeometryPreferencesIOS *prefs = [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:mask];
                    [(UIWindowScene *)scene requestGeometryUpdateWithPreferences:prefs errorHandler:nil];
                }
            }
        }
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                [window.rootViewController setNeedsUpdateOfSupportedInterfaceOrientations];
                [window.rootViewController.view setNeedsLayout];
            }
        }
    };
    if (NSThread.isMainThread) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}