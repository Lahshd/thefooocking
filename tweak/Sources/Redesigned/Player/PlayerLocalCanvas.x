#import "PlayerLocalCanvas.h"
#import "../../Shared/SGRLocalCanvasStore.h"
#import <AVFoundation/AVFoundation.h>

static NSHashTable<SGRLocalCanvasPlayerController *> *SGRLocalCanvasControllers(void) {
    static NSHashTable<SGRLocalCanvasPlayerController *> *table;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        table = [NSHashTable weakObjectsHashTable];
    });
    return table;
}

static dispatch_block_t sgr_localCanvasSyncHandler;

@interface SGRLocalCanvasPlayerController ()
@property (nonatomic, weak) UIView *containerView;
@property (nonatomic, strong) UIView *hostView;
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, copy, nullable) NSURL *currentVideoURL;
@property (nonatomic, assign) BOOL desiredActive;
@property (nonatomic, assign) BOOL appIsBackgrounded;
@end

@implementation SGRLocalCanvasPlayerController

- (instancetype)initWithContainerView:(UIView *)containerView {
    self = [super init];
    if (self) {
        _containerView = containerView;

        _hostView = [[UIView alloc] initWithFrame:containerView.bounds];
        _hostView.userInteractionEnabled = NO;
        _hostView.hidden = YES;
        _hostView.clipsToBounds = YES;
        _hostView.backgroundColor = UIColor.clearColor;

        _player = [[AVPlayer alloc] init];
        _player.muted = YES;
        if ([_player respondsToSelector:@selector(setPreventsDisplaySleepDuringVideoPlayback:)]) {
            _player.preventsDisplaySleepDuringVideoPlayback = NO;
        }
        _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;

        _playerLayer = [AVPlayerLayer playerLayerWithPlayer:_player];
        _playerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        _playerLayer.frame = _hostView.bounds;
        [_hostView.layer addSublayer:_playerLayer];

        [containerView addSubview:_hostView];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self
               selector:@selector(sgr_itemDidPlayToEnd:)
                   name:AVPlayerItemDidPlayToEndTimeNotification
                 object:nil];
        [nc addObserver:self
               selector:@selector(sgr_didEnterBackground)
                   name:UIApplicationDidEnterBackgroundNotification
                 object:nil];
        [nc addObserver:self
               selector:@selector(sgr_willEnterForeground)
                   name:UIApplicationWillEnterForegroundNotification
                 object:nil];

        [SGRLocalCanvasControllers() addObject:self];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_player pause];
}

- (void)sgr_itemDidPlayToEnd:(NSNotification *)note {
    AVPlayerItem *endedItem = note.object;
    if (endedItem && endedItem == self.player.currentItem && self.desiredActive && !self.appIsBackgrounded) {
        [self.player seekToTime:kCMTimeZero toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        [self.player play];
    }
}

- (void)sgr_didEnterBackground {
    self.appIsBackgrounded = YES;
    [self.player pause];
}

- (void)sgr_willEnterForeground {
    self.appIsBackgrounded = NO;
    [self resumeIfNeeded];
}

- (void)layoutInContainerBounds:(CGRect)bounds cornerRadius:(CGFloat)cornerRadius {
    UIView *container = self.containerView;
    if (!container) return;

    if (self.hostView.superview != container) {
        [container addSubview:self.hostView];
    }

    self.hostView.frame = bounds;
    self.hostView.layer.cornerRadius = cornerRadius;
    if (@available(iOS 13.0, *)) {
        self.hostView.layer.cornerCurve = kCACornerCurveContinuous;
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.playerLayer.frame = self.hostView.bounds;
    self.playerLayer.cornerRadius = cornerRadius;
    [CATransaction commit];
}

- (void)updateWithVideoURL:(NSURL *)videoURL active:(BOOL)active {
    self.desiredActive = active && (videoURL != nil);
    if (!self.desiredActive) {
        self.currentVideoURL = nil;
        self.hostView.hidden = YES;
        [self.player pause];
        [self.player replaceCurrentItemWithPlayerItem:nil];
        return;
    }

    if (![self.currentVideoURL isEqual:videoURL]) {
        self.currentVideoURL = videoURL;
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:videoURL];
        [self.player replaceCurrentItemWithPlayerItem:item];
        [self.player seekToTime:kCMTimeZero];
    }

    self.hostView.hidden = NO;
    if (!self.appIsBackgrounded && self.containerView.window != nil) {
        [self.player play];
    }
}

- (void)pause {
    [self.player pause];
}

- (void)resumeIfNeeded {
    if (self.desiredActive && !self.appIsBackgrounded && self.containerView.window != nil) {
        self.hostView.hidden = NO;
        [self.player play];
    }
}

@end

void SGRRegisterLocalCanvasSyncHandler(dispatch_block_t _Nullable handler) {
    sgr_localCanvasSyncHandler = [handler copy];
}

void SGRRefreshActiveLocalCanvas(void) {
    void (^run)(void) = ^{
        if (sgr_localCanvasSyncHandler) {
            sgr_localCanvasSyncHandler();
        }
        for (SGRLocalCanvasPlayerController *controller in [SGRLocalCanvasControllers() allObjects]) {
            [controller resumeIfNeeded];
        }
    };
    if ([NSThread isMainThread]) {
        run();
    } else {
        dispatch_async(dispatch_get_main_queue(), run);
    }
}
