#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import "Core/SGCore.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/Player/PlayerState.h"

@interface SGRecSteerWatch : NSObject <SGPlayerStateObserver>
@end

static NSMutableSet<NSString *> *sgBlockedURIs;
static NSMutableArray<NSString *> *sgRecentSeedURIs;
static NSString *sgSeedTrackURI;
static NSString *sgSeedContextURI;
static NSString *sgLastObservedURI;
static NSTimeInterval sgTrackStartedAt;
static NSInteger sgRapidSkipCount;
static BOOL sgAutoSteerBusy;

static NSString *sgRecURIString(id obj) {
    if (!obj) return nil;
    if ([obj isKindOfClass:NSString.class]) return obj;
    if ([obj respondsToSelector:@selector(absoluteString)]) return [obj absoluteString];
    if ([obj respondsToSelector:@selector(URI)]) {
        id inner = [obj URI];
        if ([inner isKindOfClass:NSString.class]) return inner;
        if ([inner respondsToSelector:@selector(absoluteString)]) return [inner absoluteString];
    }
    return nil;
}

static BOOL sgRecHasTransitionPlan(id item) {
    if (![item isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *dict = (NSDictionary *)item;
    if (dict[@"transition"] || dict[@"transition_plan"] || dict[@"cuepoints"] || dict[@"mix"]) {
        return YES;
    }
    NSDictionary *meta = dict[@"metadata"];
    if ([meta isKindOfClass:NSDictionary.class] && SGAutoMixHasTransition(meta)) {
        return YES;
    }
    return NO;
}

static BOOL sgIsBlockedURI(NSString *uri) {
    if (!uri.length || !sgBlockedURIs.count) return NO;
    return [sgBlockedURIs containsObject:uri];
}

static void sgRecordBlockedURI(NSString *uri) {
    if (!uri.length) return;
    if (!sgBlockedURIs) sgBlockedURIs = [NSMutableSet set];
    [sgBlockedURIs addObject:uri];
    if (sgBlockedURIs.count > 64) {
        NSString *first = [sgBlockedURIs anyObject];
        if (first) [sgBlockedURIs removeObject:first];
    }
}

static id sgSteerPayload(id obj) {
    if (!obj || !SGAutoMixEnabled()) return obj;

    if ([obj isKindOfClass:NSArray.class]) {
        NSArray *arr = (NSArray *)obj;
        if (arr.count <= 1) return obj;

        NSMutableArray *clean = [NSMutableArray arrayWithCapacity:arr.count];
        NSMutableArray *blocked = [NSMutableArray array];

        for (NSUInteger i = 0; i < arr.count; i++) {
            id item = arr[i];
            if (i == 0 || sgRecHasTransitionPlan(item)) {
                [clean addObject:item];
                continue;
            }
            NSString *uri = nil;
            if ([item isKindOfClass:NSDictionary.class]) {
                uri = sgRecURIString(item[@"uri"] ?: item[@"URI"]);
            } else {
                uri = sgRecURIString(item);
            }
            if (sgIsBlockedURI(uri)) {
                [blocked addObject:item];
            } else {
                [clean addObject:item];
            }
        }

        if (blocked.count > 0) {
            NSMutableArray *out = [NSMutableArray arrayWithCapacity:arr.count];
            [out addObjectsFromArray:clean];
            [out addObjectsFromArray:blocked];
            return out;
        }
        return obj;
    }

    if ([obj isKindOfClass:NSDictionary.class]) {
        NSDictionary *dict = (NSDictionary *)obj;
        NSMutableDictionary *mutable = [dict mutableCopy];
        BOOL changed = NO;
        for (NSString *key in @[@"tracks", @"items", @"pages", @"elements"]) {
            id val = dict[key];
            id updated = sgSteerPayload(val);
            if (updated && updated != val) {
                mutable[key] = updated;
                changed = YES;
            }
        }
        return changed ? mutable : obj;
    }

    return obj;
}

static id sgResolvePlayer(void) {
    typedef id (*SGPlayerFn)(void);
    static SGPlayerFn fn = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fn = (SGPlayerFn)dlsym(RTLD_DEFAULT, "SGPlayer");
    });
    if (fn) {
        id p = fn();
        if (p) return p;
    }
    Class cls = NSClassFromString(@"SPTPlayer");
    if (cls && [cls respondsToSelector:NSSelectorFromString(@"sharedInstance")]) {
        return ((id (*)(id, SEL))objc_msgSend)(cls, NSSelectorFromString(@"sharedInstance"));
    }
    return nil;
}

static void sgMaybeSkipForwardIfBlocked(id player) {
    if (!player || sgAutoSteerBusy) return;
    SEL skipSel = NSSelectorFromString(@"skipToNextTrack");
    if (![player respondsToSelector:skipSel]) return;
    sgAutoSteerBusy = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([player respondsToSelector:skipSel]) {
            ((void (*)(id, SEL))objc_msgSend)(player, skipSel);
        }
        sgAutoSteerBusy = NO;
    });
}

static void sgHandlePlayerState(SPTPlayerState *state) {
    if (!state || !SGAutoMixEnabled()) return;
    NSString *uri = sgRecURIString(state.track) ?: @"";
    NSString *ctx = sgRecURIString(state.contextURI) ?: @"";
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    if (!sgSeedContextURI.length && ctx.length) {
        sgSeedContextURI = ctx;
    }
    if (!sgSeedTrackURI.length && uri.length) {
        sgSeedTrackURI = uri;
    }

    if (uri.length && ![uri isEqualToString:sgLastObservedURI]) {
        if (sgLastObservedURI.length && sgTrackStartedAt > 0 && (now - sgTrackStartedAt) < 20.0) {
            sgRecordBlockedURI(sgLastObservedURI);
            sgRapidSkipCount++;
            SGLog(@"recsteer blocked quick-skip URI: %@ (skips=%ld)", sgLastObservedURI, (long)sgRapidSkipCount);
        } else if (sgTrackStartedAt > 0 && (now - sgTrackStartedAt) >= 45.0) {
            sgRapidSkipCount = 0;
            sgSeedTrackURI = uri;
        }

        sgLastObservedURI = uri;
        sgTrackStartedAt = now;

        if (!sgRecentSeedURIs) sgRecentSeedURIs = [NSMutableArray array];
        [sgRecentSeedURIs removeObject:uri];
        [sgRecentSeedURIs addObject:uri];
        while (sgRecentSeedURIs.count > 20) {
            [sgRecentSeedURIs removeObjectAtIndex:0];
        }

        if (sgIsBlockedURI(uri)) {
            SGLog(@"recsteer skipping previously blocked URI: %@", uri);
            sgMaybeSkipForwardIfBlocked(sgResolvePlayer());
        }
    }
}

@implementation SGRecSteerWatch
- (void)playerStateDidChange:(SPTPlayerState *)state {
    sgHandlePlayerState(state);
}
@end

%hook SPTEsperantoPlayer
- (id)playContext:(id)context options:(id)options loggingParams:(id)logging origin:(id)origin {
    sgSeedContextURI = sgRecURIString(context) ?: sgSeedContextURI;
    id copied = SGAutoMixCopyContext(context);
    return %orig(sgSteerPayload(copied), options, logging, origin);
}
- (id)executePlayCommand:(id)context options:(id)options loggingParams:(id)logging origin:(id)origin {
    sgSeedContextURI = sgRecURIString(context) ?: sgSeedContextURI;
    id copied = SGAutoMixCopyContext(context);
    return %orig(sgSteerPayload(copied), options, logging, origin);
}
- (id)preparePlaybackOfContext:(id)context options:(id)options viewURI:(id)uri playOrigin:(id)origin {
    id copied = SGAutoMixCopyContext(context);
    return %orig(sgSteerPayload(copied), options, uri, origin);
}
- (id)preparePlaybackOfContext:(id)context options:(id)options viewURI:(id)uri {
    id copied = SGAutoMixCopyContext(context);
    return %orig(sgSteerPayload(copied), options, uri);
}
- (id)updateWithContext:(id)context {
    id copied = SGAutoMixCopyContext(context);
    return %orig(sgSteerPayload(copied));
}
%end

%hook ESPContextPlayerClientImpl
- (id)play:(id)request onResponse:(id)response {
    id copied = SGAutoMixCopyRequest(request, YES);
    return %orig(sgSteerPayload(copied), response);
}
- (id)preparePlay:(id)request onResponse:(id)response {
    id copied = SGAutoMixCopyRequest(request, NO);
    return %orig(sgSteerPayload(copied), response);
}
- (id)updateContext:(id)request onResponse:(id)response {
    id copied = SGAutoMixCopyRequest(request, NO);
    return %orig(sgSteerPayload(copied), response);
}
%end

%ctor {
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if (!SGAutoMixSupportedVersion(version)) return;
    %init;
    static SGRecSteerWatch *recWatch;
    recWatch = [SGRecSteerWatch new];
    SGAddPlayerStateObserver(recWatch);
}
