#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRRepaint.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Redesigned/Kit/SGRBridges.h"
#import "Redesigned/Kit/SGRRestyle.h"
#import "Redesigned/Navbar/Navbar.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "Shared/Player/NowPlayingExtras.h"
#import "Shared/Player/PlayerEvents.h"
#import "Shared/Player/PlayerState.h"
#import "NowPlayingBar.h"
#import <objc/message.h>
#import <objc/runtime.h>

UIView *SGRFindByIdentifier(UIView *root, NSString *identifier, const void *cacheKey);

static const CGFloat kCardRadius = 24;
static char kGlassKey, kProgressViewKey, kProgressAlphaKey, kNowPlayingBarTitleKey, kNowPlayingBarArtistKey;
static __weak UIVisualEffectView *sg_cardGlass;
static __weak UIView *sg_cardArtwork;
static __weak UIView *sg_cardContent;
static __weak UIView *sg_progressLine;
static __weak UIView *sg_miniProgressView;
static __weak UIViewController *sg_container;
static BOOL sg_docked;
static CGRect sg_dockRow;   // window coordinates
static __weak UIView *sg_dockHost;
static NSTimer *sg_progressTimer;

static void sgr_hideStrayPlayingSongInView(UIView *root) {
    if (!root) return;

    SGForEachView(root, ^(UIView *sub) {
        if (![sub isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)sub;
        if (![label.text isEqualToString:@"Playing Song"]) return;

        label.text = @"";
        label.attributedText = nil;
        label.hidden = YES;
        label.alpha = 0;
        label.accessibilityElementsHidden = YES;

        UIView *container = label.superview;
        for (NSInteger depth = 0; depth < 2 && container && container != root; depth++) {
            BOOL isCompactPill = container.bounds.size.height > 0 &&
                                 container.bounds.size.height <= 48 &&
                                 container.bounds.size.width > 0 &&
                                 container.bounds.size.width < root.bounds.size.width * 0.65;
            if (isCompactPill) {
                container.hidden = YES;
                container.alpha = 0;
                container.userInteractionEnabled = NO;
                container.accessibilityElementsHidden = YES;
            }
            container = container.superview;
        }
    });
}

CGRect SGRNowPlayingCardFrameIn(UIView *host, CGFloat *radius) {
    UIVisualEffectView *glass = sg_cardGlass;
    if (!glass.superview || !glass.window || !host) return CGRectNull;
    if (radius) *radius = MIN(kCardRadius, glass.bounds.size.height / 2);
    return [host convertRect:glass.bounds fromView:glass];
}

CGRect SGRNowPlayingArtworkFrameIn(UIView *host) {
    UIView *artwork = sg_cardArtwork;
    if (!artwork.window || !host) return CGRectNull;
    return [host convertRect:artwork.bounds fromView:artwork];
}

static UIView *detectColoredCard(UIView *bar) {
    __block UIView *best = nil;
    __block CGFloat bestArea = 0;
    SGForEachView(bar, ^(UIView *v) {
        if ([v isKindOfClass:UIVisualEffectView.class] || SGKeepsColor(v) || !SGLooksLikeCard(v, v.layer.backgroundColor)) return;
        CGFloat area = v.bounds.size.width * v.bounds.size.height;
        if (area > bestArea) { bestArea = area; best = v; }
    });
    return best;
}

// Fallback when nothing is painted: the box around artwork, text and the small buttons.
static CGRect contentBounds(UIView *bar, UIView *target) {
    __block CGRect box = CGRectNull;
    SGForEachView(bar, ^(UIView *v) {
        if (v.hidden || v.alpha == 0) return;
        CGFloat width = v.bounds.size.width;
        BOOL content = ([v isKindOfClass:UIImageView.class] && width >= 20 && width <= 120)
            || [v isKindOfClass:UILabel.class]
            || ([v isKindOfClass:UIControl.class] && width <= 100);
        if (content) box = CGRectUnion(box, SGFrameIn(v, target));
    });
    return CGRectIsNull(box) ? box : CGRectInset(box, -10, -8);
}

static void roundView(UIView *view, CGFloat radius) {
    view.layer.cornerRadius = radius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
}

static CGFloat progressThickness(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    return [defaults objectForKey:SGRKeyNowPlayingProgressThickness]
        ? MIN(5, MAX(0, [defaults doubleForKey:SGRKeyNowPlayingProgressThickness])) : 0;
}

@interface SGRMiniProgressView : UIView
- (void)setProgress:(CGFloat)progress thickness:(CGFloat)thickness;
@end

@implementation SGRMiniProgressView {
    UIView *_track;
    UIView *_fill;
    CGFloat _progress;
    CGFloat _thickness;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.isAccessibilityElement = NO;
    self.clipsToBounds = YES;
    self.layer.masksToBounds = YES;
    _track = [UIView new];
    _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.24];
    _fill = [UIView new];
    _fill.backgroundColor = UIColor.whiteColor;
    [self addSubview:_track];
    [self addSubview:_fill];
    return self;
}

- (void)setProgress:(CGFloat)progress thickness:(CGFloat)thickness {
    _progress = MIN(1, MAX(0, progress));
    _thickness = MIN(5, MAX(0, thickness));
    BOOL visible = _thickness > 0;
    self.hidden = !visible;
    _track.hidden = !visible;
    _fill.hidden = !visible || _progress <= 0.001;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat horizontalInset = 18;
    CGFloat width = MAX(0, self.bounds.size.width - horizontalInset * 2);
    CGFloat fillY = self.bounds.size.height - 6 - _thickness / 2;
    _track.frame = CGRectMake(horizontalInset, fillY, width, _thickness);
    _fill.frame = CGRectMake(horizontalInset, fillY, width * _progress, _thickness);
    _track.layer.cornerRadius = _thickness / 2;
    _fill.layer.cornerRadius = _thickness / 2;
}
@end

static BOOL isProgressLine(UIView *view, UIView *card) {
    if (view == card || !view.superview) return NO;
    CGSize size = view.bounds.size;
    if (size.height <= 0 || size.height > 10 || size.width < MAX(200, card.bounds.size.width * 0.7)) return NO;
    CGRect frame = [view convertRect:view.bounds toView:card];
    return CGRectGetMaxY(frame) >= card.bounds.size.height - 14;
}

static void updateMiniProgress(void) {
    UIView *line = sg_progressLine;
    UIView *custom = sg_miniProgressView;
    if (!custom) return;
    BOOL transitioning = !SGIsInside(custom, sgr_nowPlayingRoot) || SGPlayerTransitionEnds() > 0;
    if (line) {
        NSNumber *originalAlpha = objc_getAssociatedObject(line, &kProgressAlphaKey);
        BOOL hideOriginal = !transitioning && SGIsInside(line, sgr_nowPlayingRoot);
        if (originalAlpha) line.alpha = hideOriginal ? 0 : originalAlpha.doubleValue;
    }
    CGFloat thick = progressThickness();
    custom.hidden = transitioning || thick <= 0;
    if (transitioning || thick <= 0) return;

    SPTPlayerState *state = SGPlayerState();
    double position = state.isPaused ? state.positionAsOfTimestamp : state.position;
    CGFloat progress = state.duration > 0 ? (CGFloat)(position / state.duration) : 0;
    [(SGRMiniProgressView *)custom setProgress:progress thickness:thick];
}

static void ensureMiniProgress(UIView *card) {
    __block UIView *line = nil;
    SGForEachView(card, ^(UIView *view) {
        if (!line && isProgressLine(view, card)) line = view;
    });

    if (sg_progressLine && sg_progressLine != line) {
        NSNumber *oldAlpha = objc_getAssociatedObject(sg_progressLine, &kProgressAlphaKey);
        if (oldAlpha) sg_progressLine.alpha = oldAlpha.doubleValue;
    }
    sg_progressLine = line;
    if (line && !objc_getAssociatedObject(line, &kProgressAlphaKey)) {
        objc_setAssociatedObject(line, &kProgressAlphaKey, @(line.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    SGRMiniProgressView *progress = objc_getAssociatedObject(card, &kProgressViewKey);
    if (!progress) {
        progress = [[SGRMiniProgressView alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(card, &kProgressViewKey, progress, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (progress.superview != card) [card addSubview:progress];
    [card bringSubviewToFront:progress];
    progress.frame = card.bounds;
    progress.clipsToBounds = YES;
    progress.layer.masksToBounds = YES;
    progress.layer.cornerRadius = MIN(kCardRadius, card.bounds.size.height / 2);
    progress.layer.cornerCurve = kCACornerCurveContinuous;
    sg_miniProgressView = progress;
    updateMiniProgress();
    if (!sg_progressTimer) {
        sg_progressTimer = [NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) {
            updateMiniProgress();
        }];
        [NSRunLoop.mainRunLoop addTimer:sg_progressTimer forMode:NSRunLoopCommonModes];
    }
}

static UIImage *customCardCover(void) {
    SPTPlayerTrack *track = SGPlayerState().track;
    NSString *uri = SGURIString(track.URI);
    if (!uri.length) return nil;
    NSDictionary *metadata = [track respondsToSelector:@selector(metadata)] ? track.metadata : nil;
    NSString *albumURI = [metadata[@"album_uri"] isKindOfClass:NSString.class] ? metadata[@"album_uri"] : nil;
    NSString *path = SGTrackArtworkCoverPath(SGTrackEditFor(uri, albumURI));
    return path.length ? [UIImage imageWithContentsOfFile:path] : nil;
}

static void restyleCardContent(UIView *card) {
    if (!card || !SGIsInside(card, sgr_nowPlayingRoot)) return;
    sg_cardContent = card;
    UIImage *customCover = customCardCover();
    SPTPlayerTrack *track = SGPlayerState().track;
    if (track) {
        NSDictionary *metadata = [track.metadata isKindOfClass:NSDictionary.class] ? track.metadata : nil;
        NSString *albumURI = [metadata[@"album_uri"] isKindOfClass:NSString.class] ? metadata[@"album_uri"] : nil;
        NSDictionary *edit = SGTrackEditFor(SGURIString(track.URI), albumURI);
        NSString *titleText = [edit[@"title"] isKindOfClass:NSString.class] && ((NSString *)edit[@"title"]).length ? edit[@"title"] : track.trackTitle;
        NSString *artistText = [edit[@"artist"] isKindOfClass:NSString.class] && ((NSString *)edit[@"artist"]).length ? edit[@"artist"] : track.artistName;
        UILabel *title = (UILabel *)SGRFindByIdentifier(card, @"now-playing-title-label", &kNowPlayingBarTitleKey);
        UILabel *artist = (UILabel *)SGRFindByIdentifier(card, @"now-playing-subtitle-label", &kNowPlayingBarArtistKey);
        if ([title isKindOfClass:UILabel.class] && titleText.length && ![title.text isEqualToString:titleText]) title.text = titleText;
        if ([artist isKindOfClass:UILabel.class] && artistText.length && ![artist.text isEqualToString:artistText]) artist.text = artistText;
        if (!title || !artist) {
            NSMutableArray<UILabel *> *labels = [NSMutableArray array];
            SGForEachView(card, ^(UIView *v) {
                if ([v isKindOfClass:UILabel.class] && v.window && ((UILabel *)v).text.length) [labels addObject:(UILabel *)v];
            });
            [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
                CGRect af = [a convertRect:a.bounds toView:card];
                CGRect bf = [b convertRect:b.bounds toView:card];
                return af.origin.y < bf.origin.y ? NSOrderedAscending : (af.origin.y > bf.origin.y ? NSOrderedDescending : NSOrderedSame);
            }];
            if ([title isKindOfClass:UILabel.class]) {
                // Identified title handled above.
            } else if (titleText.length && labels.count > 0) labels.firstObject.text = titleText;
            if ([artist isKindOfClass:UILabel.class]) {
                // Identified artist handled above.
            } else if (artistText.length && labels.count > 1) labels[1].text = artistText;
        }
    }
    if (customCover) {
        SGForEachView(card, ^(UIView *v) {
            if ([v isKindOfClass:UIImageView.class]) {
                UIImageView *image = (UIImageView *)v;
                if (CGRectGetWidth(image.bounds) >= 36 && CGRectGetWidth(image.bounds) <= 500) {
                    image.image = customCover;
                    image.contentMode = UIViewContentModeScaleAspectFill;
                    image.clipsToBounds = YES;
                }
            }
        });
    }
    SGForEachView(card, ^(UIView *v) {
        CGSize size = v.bounds.size;
        BOOL square = size.width >= 36 && size.width <= 48 && fabs(size.width - size.height) < 1;
        if (!square || v.layer.cornerRadius <= 0) return;
        CGFloat radius = SGFlag(SGRKeyNowPlayingRoundedArtwork, NO) ? MIN(9, size.width * 0.22) : size.width / 2;
        UIView *outer = v;
        for (UIView *u = v; u && u != card && CGSizeEqualToSize(u.bounds.size, size); u = u.superview) {
            roundView(u, radius);
            u.clipsToBounds = YES;
            outer = u;
        }
        sg_cardArtwork = outer;
    });
    ensureMiniProgress(card);
}

#pragma mark - docked beside the tab bar's buttons

static const CGFloat kPillHeight = 48, kPillInset = 4, kPillGap = 10, kToggleWidth = 44;

@interface SGRMiniPlayer : UIVisualEffectView
@property (nonatomic, readonly) UIImageView *cover;
@property (nonatomic, readonly) UILabel *title;
@property (nonatomic, readonly) UIView *titleClip;
@property (nonatomic, readonly) UIButton *toggle;
@property (nonatomic, readonly) UIButton *open;
@property (nonatomic) BOOL paused;
- (void)showTitle:(NSString *)title cover:(UIImage *)cover paused:(BOOL)paused;
- (void)resumeMarquee;
@end

static void openPlayer(void);
static void togglePlayback(void);

@implementation SGRMiniPlayer {
    NSString *_marqueeKey;
}

- (instancetype)init {
    UIVisualEffect *effect = SGGlassEffect();
    if ([effect respondsToSelector:@selector(setInteractive:)]) ((void (*)(id, SEL, BOOL))objc_msgSend)(effect, @selector(setInteractive:), YES);
    if (!(self = [super initWithEffect:effect])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    SGShapeGlass(self, kPillHeight / 2, YES);

    _open = [UIButton buttonWithType:UIButtonTypeCustom];
    [_open addTarget:self action:@selector(opened) forControlEvents:UIControlEventTouchUpInside];
    _open.accessibilityTraits = UIAccessibilityTraitButton;
    [self.contentView addSubview:_open];

    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _cover.userInteractionEnabled = NO;
    [self.contentView addSubview:_cover];

    _titleClip = [UIView new];
    _titleClip.clipsToBounds = YES;
    _titleClip.userInteractionEnabled = NO;
    [self.contentView addSubview:_titleClip];
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _title.textColor = SGRPrimary();
    _title.lineBreakMode = NSLineBreakByTruncatingTail;
    _title.numberOfLines = 1;
    _title.userInteractionEnabled = NO;
    [_titleClip addSubview:_title];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resumeMarquee) name:UIApplicationDidBecomeActiveNotification object:nil];

    _toggle = [UIButton buttonWithType:UIButtonTypeCustom];
    _toggle.tintColor = SGRPrimary();
    [_toggle addTarget:self action:@selector(toggled) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_toggle];
    [self setPaused:YES];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat side = bounds.size.height - 2 * kPillInset;
    _open.frame = bounds;
    BOOL rounded = SGFlag(SGRKeyNowPlayingRoundedArtwork, NO);
    CGFloat coverX = kPillInset + (rounded ? 2 : 0);
    _cover.frame = CGRectMake(coverX, kPillInset, side, side);
    _cover.layer.cornerRadius = rounded ? MIN(9, side * 0.22) : side / 2;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    CGFloat toggleWidth = MIN(kToggleWidth, bounds.size.width / 3);
    _toggle.frame = CGRectMake(bounds.size.width - toggleWidth - 6, 0, toggleWidth, bounds.size.height);
    CGFloat left = CGRectGetMaxX(_cover.frame) + kPillGap;
    _titleClip.frame = CGRectMake(left, 0, MAX(0, CGRectGetMinX(_toggle.frame) - kPillGap - left), bounds.size.height);
    [self layoutTitle];
}

static const CGFloat kMarqueeSpeed = 32, kMarqueePause = 1.4, kMarqueeFade = 18;

- (void)layoutTitle {
    CGFloat clip = _titleClip.bounds.size.width, height = _titleClip.bounds.size.height;
    CGFloat text = ceil([_title.text ?: @"" sizeWithAttributes:@{NSFontAttributeName: _title.font}].width);
    BOOL overflows = text > clip + 0.5 && clip > 0;
    BOOL moves = overflows && !UIAccessibilityIsReduceMotionEnabled();
    CGRect frame = CGRectMake(0, 0, moves ? text : clip, height);
    NSString *key = [NSString stringWithFormat:@"%@|%.1f|%d", _title.text, clip, moves];
    if (!CGRectEqualToRect(_title.frame, frame)) _title.frame = frame;
    BOOL running = [_title.layer animationForKey:@"marquee"] != nil;
    if ([key isEqualToString:_marqueeKey] && running == moves) return;
    _marqueeKey = key;
    [_title.layer removeAnimationForKey:@"marquee"];
    if (moves) {
        CAGradientLayer *mask = [CAGradientLayer layer];
        mask.frame = _titleClip.bounds;
        mask.startPoint = CGPointMake(0, 0.5);
        mask.endPoint = CGPointMake(1, 0.5);
        mask.colors = @[(id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
        mask.locations = @[@0, @(MAX(0.5, 1 - kMarqueeFade / clip)), @1];
        _titleClip.layer.mask = mask;
    } else {
        _titleClip.layer.mask = nil;
    }
    if (!moves) return;
    CGFloat travel = text - clip + kMarqueeFade / 2;
    CGFloat run = travel / kMarqueeSpeed, total = 2 * kMarqueePause + 2 * run;
    CAKeyframeAnimation *slide = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    slide.values = @[@0, @0, @(-travel), @(-travel), @0];
    slide.keyTimes = @[@0, @(kMarqueePause / total), @((kMarqueePause + run) / total), @((2 * kMarqueePause + run) / total), @1];
    slide.timingFunctions = @[
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
    ];
    slide.duration = total;
    slide.repeatCount = HUGE_VALF;
    slide.removedOnCompletion = NO;
    [_title.layer addAnimation:slide forKey:@"marquee"];
}

- (void)resumeMarquee {
    _marqueeKey = nil;
    [self setNeedsLayout];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    UIImage *glyph = [UIImage systemImageNamed:paused ? @"play.fill" : @"pause.fill" withConfiguration:config];
    if (_toggle.currentImage != glyph) [_toggle setImage:glyph forState:UIControlStateNormal];
    _toggle.accessibilityLabel = paused ? @"Play" : @"Pause";
}

- (void)showTitle:(NSString *)title cover:(UIImage *)cover paused:(BOOL)paused {
    if (title.length && ![_title.text isEqualToString:title]) {
        _title.text = title;
        [self setNeedsLayout];
    }
    _open.accessibilityLabel = _title.text;
    if (_cover.image != cover) _cover.image = cover;
    if (_paused != paused) {
        [UIView transitionWithView:_toggle duration:SGRReduceMotion() ? 0 : 0.15 options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ [self setPaused:paused]; } completion:nil];
    }
}
- (void)opened { openPlayer(); }
- (void)toggled { togglePlayback(); }
@end

static SGRMiniPlayer *sg_mini;
static void refreshMini(void);

static SGRMiniPlayer *miniPlayer(void) {
    if (!sg_mini) {
        sg_mini = [SGRMiniPlayer new];
        sg_mini.alpha = 0;
        sg_mini.userInteractionEnabled = NO;
    }
    return sg_mini;
}

static UIImage *cardCover(void) {
    __block UIImage *image = nil;
    SGForEachView(sg_cardArtwork, ^(UIView *v) {
        if (!image && [v isKindOfClass:UIImageView.class]) image = ((UIImageView *)v).image;
    });
    return image;
}

static UIImage *currentCover(void) {
    SPTPlayerState *state = SGPlayerState();
    UIImage *custom = customCardCover();
    if (custom) return custom;
    NSString *artworkTrack = nil;
    UIImage *artwork = SGRNowPlayingArtwork(&artworkTrack, NULL);
    if (artwork && [artworkTrack isEqualToString:SGURIString(state.track.URI)]) return artwork;
    return cardCover();
}

static BOOL hasTrack(void) {
    return SGPlayerState().track.trackTitle.length > 0;
}

void SGRNowPlayingBarRefresh(void) {
    if (sg_cardContent && SGIsInside(sg_cardContent, sgr_nowPlayingRoot)) restyleCardContent(sg_cardContent);
    updateMiniProgress();
    [sg_mini setNeedsLayout];
    [sg_mini layoutIfNeeded];
    refreshMini();
}

BOOL SGRNowPlayingAvailable(void) {
    return hasTrack();
}

static void refreshMini(void) {
    SGRMiniPlayer *mini = sg_mini;
    if (!mini) return;
    SPTPlayerState *state = SGPlayerState();
    [mini showTitle:state.track.trackTitle cover:currentCover() paused:state.isPaused];
}

static void togglePlayback(void) {
    id<SPTPlayer> player = SGKaraokePlayer();
    if (!player) return;
    if (SGPlayerState().isPaused) [player resume:nil];
    else [player pause:nil];
}

static void openPlayer(void) {
    UIView *stop = sg_container.viewIfLoaded;
    for (UIView *v = sgr_nowPlayingCard ?: sg_cardArtwork; v; v = v.superview) {
        if (SGRFireTapRecognizers(v)) return;
        if (v == stop) break;
    }
    SGLog(@"now playing pill: no tap recognizer found on the card to open the player with");
}

@interface SGRMiniPlayerWatcher : NSObject <SGPlayerStateObserver>
@end

static NSUInteger sg_miniRefreshGeneration, sg_miniTrackGeneration;
static NSString *sg_miniTrackURI;

@implementation SGRMiniPlayerWatcher
- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSUInteger refreshGeneration = ++sg_miniRefreshGeneration;
    NSString *trackURI = SGURIString(state.track.URI);
    BOOL trackChanged = ![trackURI isEqualToString:sg_miniTrackURI];
    if (trackChanged) {
        sg_miniTrackURI = [trackURI copy];
        sg_miniTrackGeneration++;
    }
    NSUInteger generation = sg_miniTrackGeneration;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (refreshGeneration != sg_miniRefreshGeneration) return;
        if (!hasTrack() && SGRTabBarMinimized()) SGRSetTabBarMinimized(NO, YES);
        refreshMini();
    });
    if (!trackChanged) return;
    for (NSNumber *delay in @[@0.3, @1, @2.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (generation == sg_miniTrackGeneration) refreshMini();
        });
    }
}
@end

static SGRMiniPlayerWatcher *sg_miniWatcher;
static id sg_artworkObserver;

static void applyDock(BOOL animated) {
    UIView *view = sg_container.viewIfLoaded;
    UIView *host = sg_dockHost;
    UIVisualEffectView *glass = sg_cardGlass;
    if (!view || !host || !host.window || glass.superview != view) return;

    BOOL docked = sg_docked && hasTrack();
    SGRMiniPlayer *mini = miniPlayer();
    if (mini.superview != host) [host addSubview:mini];
    refreshMini();

    CGRect card = [host convertRect:glass.bounds fromView:glass];
    CGRect row = [host convertRect:sg_dockRow fromView:nil];
    CGRect pill = CGRectMake(row.origin.x, CGRectGetMidY(row) - kPillHeight / 2, row.size.width, kPillHeight);
    CGRect target = docked ? pill : card;
    CGFloat pillAlpha = docked ? 1 : 0, cardAlpha = docked ? 0 : 1;
    BOOL settled = CGRectEqualToRect(mini.frame, target) && mini.alpha == pillAlpha && view.alpha == cardAlpha;
    mini.userInteractionEnabled = docked;
    view.userInteractionEnabled = !docked;
    if (settled) return;

    if (mini.alpha < 0.01 && docked) {
        [mini resumeMarquee];
        [UIView performWithoutAnimation:^{
            mini.frame = card;
            [mini layoutIfNeeded];
        }];
    }
    void (^apply)(void) = ^{
        mini.frame = target;
        [mini layoutIfNeeded];
        mini.alpha = pillAlpha;
        view.alpha = cardAlpha;
    };
    if (!animated) {
        [UIView performWithoutAnimation:apply];
        return;
    }
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:1 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:apply completion:nil];
}

void SGRDockNowPlayingCard(BOOL docked, CGRect row, UIView *host, BOOL animated) {
    sg_docked = docked;
    if (docked) sg_dockRow = row;
    if (host) sg_dockHost = host;
    applyDock(animated && !UIAccessibilityIsReduceMotionEnabled());
}

static void styleNowPlayingBar(UIViewController *container) {
    UIViewController *barVC = container.childViewControllers.firstObject;
    UIView *bar = barVC.viewIfLoaded ?: container.view;
    sgr_nowPlayingRoot = bar;
    sg_container = container;

    UIView *card = sgr_nowPlayingCard;
    if (!card || !SGIsInside(card, bar)) card = sgr_nowPlayingCard = detectColoredCard(bar);

    container.view.layer.backgroundColor = NULL;
    SGStripBackgrounds(bar);
    sgr_hideStrayPlayingSongInView(container.view);

    CGRect frame = card ? SGFrameIn(card, container.view) : contentBounds(bar, container.view);
    if (CGRectIsNull(frame)) return;
    frame.size.height = MIN(frame.size.height, 80);
    if (frame.size.height < 30 || frame.size.width < 100) return;

    CGFloat radius = MIN(kCardRadius, frame.size.height / 2);
    if (card) {
        roundView(card, radius);
    }
    restyleCardContent(card ?: bar);

    UIVisualEffectView *glass = SGGlassFor(container.view, &kGlassKey);
    if (glass.overrideUserInterfaceStyle != UIUserInterfaceStyleDark) glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    sg_cardGlass = glass;
    glass.frame = frame;
    SGShapeGlass(glass, radius, NO);
    if (sg_docked) applyDock(NO);
    else refreshMini();

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGLog(@"now playing card %@ at %@ (bar %@, container %@)", card.class, NSStringFromCGRect(frame),
              NSStringFromCGRect(bar.frame), NSStringFromCGRect(container.view.bounds));
    });
}

%hook _TtC18NowPlaying_BarImpl36NowPlayingBarContainerViewController
- (void)viewDidLayoutSubviews {
    %orig;
    styleNowPlayingBar((UIViewController *)self);
}
%end

%hook _TtC18NowPlaying_BarImpl27NowPlayingBarViewController
- (void)viewDidLayoutSubviews {
    %orig;
    UIViewController *parent = ((UIViewController *)self).parentViewController;
    if ([NSStringFromClass(parent.class) containsString:@"NowPlayingBarContainer"]) styleNowPlayingBar(parent);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:SGPlayerTransitionNotification
                                                       object:nil
                                                       queue:NSOperationQueue.mainQueue
                                                  usingBlock:^(NSNotification *note) {
        updateMiniProgress();
    }];
    sg_miniWatcher = [SGRMiniPlayerWatcher new];
    SGAddPlayerStateObserver(sg_miniWatcher);
    [NSNotificationCenter.defaultCenter addObserverForName:SGLocalFileEditsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        refreshMini();
        dispatch_async(dispatch_get_main_queue(), ^{ refreshMini(); });
    }];
    sg_artworkObserver = [NSNotificationCenter.defaultCenter addObserverForName:SGRNowPlayingArtworkDidChangeNotification
                                                                          object:nil
                                                                           queue:NSOperationQueue.mainQueue
                                                                      usingBlock:^(NSNotification *note) {
        NSString *trackURI = SGURIString(SGPlayerState().track.URI);
        if ([note.userInfo[@"trackURI"] isEqualToString:trackURI]) refreshMini();
    }];
    SGRequireClasses(@[
        @"_TtC18NowPlaying_BarImpl36NowPlayingBarContainerViewController",
        @"_TtC18NowPlaying_BarImpl27NowPlayingBarViewController",
    ]);
}
