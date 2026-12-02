#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <math.h>
#import "Core/SGCore.h"
#import "Shared/AudioEffects/AudioEffects.h"
#import "Shared/Player/PlayerState.h"
#import "SGDSPEngine.h"

#ifndef SGKeyDSP8D
#define SGKeyDSP8D @"spotifyglass.dsp.8d"
#endif

// Weak symbol fallback in case your engine instance is exposed via a getter or global.
extern SGDSPEngine *SGSharedDSPEngine(void) __attribute__((weak));

@interface SG8DAudioController : NSObject <SGPlayerStateObserver>
@property (nonatomic, assign) BOOL enabled8D;
@property (nonatomic, assign) BOOL playing;
@property (nonatomic, assign) BOOL effectActive;
@property (nonatomic, assign) double panSpeedHz;
@property (nonatomic, assign) double lastPan;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, assign) CFTimeInterval startTime;
+ (instancetype)sharedInstance;
- (void)refreshState;
- (void)startPanning;
- (void)stopPanning;
@end

@implementation SG8DAudioController

+ (instancetype)sharedInstance {
    static SG8DAudioController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[self alloc] init];
        inst.enabled8D = NO;
        inst.playing = NO;
        inst.effectActive = NO;
        inst.panSpeedHz = 0.16;
        inst.lastPan = NAN;
        inst.pollTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                        target:inst
                                                      selector:@selector(refreshState)
                                                      userInfo:nil
                                                       repeats:YES];
    });
    return inst;
}

- (SGDSPEngine *)resolveEngine {
    if (SGSharedDSPEngine != NULL) {
        return SGSharedDSPEngine();
    }
    return NULL;
}

- (BOOL)readSwitchState {
    @try {
        return SGDSPSwitch(SGKeyDSP8D);
    } @catch (__unused NSException *ex) {
        return [[NSUserDefaults standardUserDefaults] boolForKey:SGKeyDSP8D];
    }
}

- (void)pushPanEnabled:(BOOL)enabled value:(double)pan {
    SGDSPEngine *engine = [self resolveEngine];
    if (engine) {
        SGDSPEngineSet8DPan(engine, enabled, (float)pan);
    }
    self.lastPan = pan;
}

- (void)refreshState {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshState];
        });
        return;
    }

    self.enabled8D = [self readSwitchState];
    if (self.enabled8D && self.playing) {
        if (!self.effectActive) {
            [self startPanning];
        }
    } else if (self.effectActive || self.displayLink) {
        [self stopPanning];
    }
}

- (void)startPanning {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self startPanning];
        });
        return;
    }
    if (!self.enabled8D || !self.playing) {
        [self stopPanning];
        return;
    }

    self.effectActive = YES;
    self.lastPan = NAN;
    [self pushPanEnabled:YES value:0.0];

    if (!self.displayLink) {
        self.startTime = CACurrentMediaTime();
        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tickPan:)];
        self.displayLink.preferredFramesPerSecond = 30;
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
}

- (void)stopPanning {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self stopPanning];
        });
        return;
    }
    self.effectActive = NO;
    if (self.displayLink) {
        [self.displayLink invalidate];
        self.displayLink = nil;
    }
    [self pushPanEnabled:NO value:0.0];
    self.lastPan = NAN;
}

- (void)tickPan:(CADisplayLink *)link {
    if (!self.effectActive || !self.enabled8D || !self.playing) {
        [self stopPanning];
        return;
    }

    CFTimeInterval elapsed = CACurrentMediaTime() - self.startTime;
    double pan = sin(2.0 * M_PI * self.panSpeedHz * elapsed);
    if (!isnan(self.lastPan) && fabs(pan - self.lastPan) < 0.015) {
        return;
    }
    [self pushPanEnabled:YES value:pan];
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!state) return;
    BOOL nowPlaying = !state.isPaused;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.playing = nowPlaying;
            [self refreshState];
        });
        return;
    }
    self.playing = nowPlaying;
    [self refreshState];
}

@end

%ctor {
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        SG8DAudioController *ctrl = [SG8DAudioController sharedInstance];
        [ctrl refreshState];
        SGAddPlayerStateObserver(ctrl);
    });
}
