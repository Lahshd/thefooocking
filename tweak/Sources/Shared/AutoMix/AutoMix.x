#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "AutoMix.h"
#import "Shared/Player/PlayerState.h"

@interface SGAutoMixWatch : NSObject <SGPlayerStateObserver>
@end

static dispatch_queue_t sgMixQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("spotifyglass.automix.queue", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static NSMutableArray<NSString *> *sgRecentURIs;
static NSMutableArray<NSNumber *> *sgRecentDurations;
static NSString *sgLastTrackedURI;
static NSString *sgLastContextURI;
static NSString *sgLastMixSnapshot;
static NSInteger sgSavedBaseCrossfade = -1;
static BOOL sgHasSavedBaseCrossfade;

static NSString *sgURIString(id obj) {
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

static double sgExtractDurationSec(id target) {
    if (!target) return 0;
    for (NSString *selName in @[@"duration", @"trackDuration", @"durationMs", @"durationMilliseconds"]) {
        SEL sel = NSSelectorFromString(selName);
        if ([target respondsToSelector:sel]) {
            NSMethodSignature *sig = [target methodSignatureForSelector:sel];
            if (!sig) continue;
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setSelector:sel];
            [inv setTarget:target];
            [inv invoke];
            const char *retType = sig.methodReturnType;
            if (strcmp(retType, @encode(double)) == 0 || strcmp(retType, @encode(NSTimeInterval)) == 0) {
                double val = 0;
                [inv getReturnValue:&val];
                return val > 10000 ? val / 1000.0 : val;
            }
            if (strcmp(retType, @encode(float)) == 0) {
                float val = 0;
                [inv getReturnValue:&val];
                return val > 10000 ? (double)val / 1000.0 : (double)val;
            }
            if (strcmp(retType, @encode(NSInteger)) == 0 || strcmp(retType, @encode(long)) == 0 || strcmp(retType, @encode(long long)) == 0) {
                long long val = 0;
                [inv getReturnValue:&val];
                return val > 10000 ? (double)val / 1000.0 : (double)val;
            }
        }
    }
    return 0;
}

static BOOL sgIsSingleSongOrRecommendedContext(NSString *ctx, NSString *trackURI) {
    NSString *c = [ctx lowercaseString] ?: @"";
    if ([c hasPrefix:@"spotify:track:"]) return YES;
    if ([c containsString:@"station"] || [c containsString:@"radio"] || [c containsString:@"autoplay"] || [c containsString:@"recommended"] || [c containsString:@"seed"]) {
        return YES;
    }
    if (c.length == 0 && trackURI.length > 0) return YES;
    return NO;
}

static BOOL sgSourceAllowsAutoMix(NSString *ctx, NSString *trackURI) {
    NSString *c = [ctx lowercaseString] ?: @"";
    if (sgIsSingleSongOrRecommendedContext(c, trackURI)) {
        BOOL autoplayOn = SGFlag(SGKeyAutoMixAutoplay, YES);
        BOOL radioOn = SGFlag(SGKeyAutoMixRadio, YES);
        return autoplayOn || radioOn;
    }
    if ([c hasPrefix:@"spotify:album:"]) {
        return SGFlag(SGKeyAutoMixAlbums, YES);
    }
    if ([c containsString:@"collection:tracks"] || [c containsString:@"library"]) {
        return SGFlag(SGKeyAutoMixLikedSongs, YES);
    }
    if ([c hasPrefix:@"spotify:playlist:"] || [c hasPrefix:@"spotify:user:"]) {
        return SGFlag(SGKeyAutoMixPlaylists, YES);
    }
    return SGFlag(SGKeyAutoMixQueue, YES);
}

static double sgAverageTrackDurationSec(void) {
    __block double avg = 0;
    dispatch_sync(sgMixQueue(), ^{
        if (!sgRecentDurations.count) return;
        double sum = 0;
        NSUInteger count = 0;
        for (NSNumber *num in sgRecentDurations) {
            double v = num.doubleValue;
            if (v > 15.0 && v < 1800.0) {
                sum += v;
                count++;
            }
        }
        if (count > 0) avg = sum / (double)count;
    });
    return avg;
}

static NSInteger sgComputedBlendSeconds(NSInteger configured) {
    NSInteger libBlend = SGAutoMixBlendSeconds();
    NSInteger base = configured > 0 ? configured : (libBlend > 0 ? libBlend : 5);
    base = MAX(1, MIN(12, base));
    if (!SGAutoMixEnabled()) return base;

    SPTPlayerState *state = SGPlayerState();
    NSString *ctx = sgURIString(state.contextURI) ?: @"";
    NSString *trackURI = sgURIString(state.track) ?: @"";
    if (!sgSourceAllowsAutoMix(ctx, trackURI)) {
        return base;
    }

    if (SGAutoMixUsesBeatMatching()) {
        double startSec = 0, endSec = 0;
        NSString *nextTitle = nil;
        if (SGAutoMixMixWindow(&startSec, &endSec, &nextTitle) && endSec > startSec) {
            NSInteger planned = (NSInteger)llround(endSec - startSec);
            if (planned >= 1 && planned <= 12) return planned;
        }
        return base;
    }

    NSString *lowerCtx = [ctx lowercaseString];
    if (sgIsSingleSongOrRecommendedContext(lowerCtx, trackURI) || [lowerCtx hasPrefix:@"spotify:album:"]) {
        base = MAX(1, base - 1);
    } else if ([lowerCtx hasPrefix:@"spotify:playlist:"] || [lowerCtx hasPrefix:@"spotify:user:"] || [lowerCtx containsString:@"collection:tracks"]) {
        base = MIN(12, base + 1);
    }

    double durSec = sgExtractDurationSec(state);
    if (durSec <= 0) durSec = sgExtractDurationSec(state.track);
    double avgDur = sgAverageTrackDurationSec();
    if (durSec > 0 && avgDur > 0 && (avgDur - durSec > 60.0)) {
        base = MAX(1, base - 1);
    }

    if (durSec > 0 && durSec < 75.0) {
        NSInteger shortCap = MAX(1, (NSInteger)(durSec / 6.0));
        base = MIN(base, shortCap);
    }

    return MAX(1, MIN(12, base));
}

static BOOL sgItemHasTransitionPlan(id item) {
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

static id sgFilterPayload(id obj) {
    if (!obj || !SGAutoMixEnabled()) return obj;

    __block NSArray<NSString *> *recentSnapshot = nil;
    __block NSString *lastTrackedSnapshot = nil;
    dispatch_sync(sgMixQueue(), ^{
        recentSnapshot = [sgRecentURIs copy];
        lastTrackedSnapshot = [sgLastTrackedURI copy];
    });
    if (!recentSnapshot.count) return obj;

    if ([obj isKindOfClass:NSArray.class]) {
        NSArray *arr = (NSArray *)obj;
        if (arr.count <= 2) return obj;

        NSMutableArray *primary = [NSMutableArray arrayWithCapacity:arr.count];
        NSMutableArray *deferred = [NSMutableArray array];

        for (NSUInteger i = 0; i < arr.count; i++) {
            id item = arr[i];
            if (i == 0 || sgItemHasTransitionPlan(item)) {
                [primary addObject:item];
                continue;
            }
            NSString *uri = nil;
            if ([item isKindOfClass:NSDictionary.class]) {
                uri = sgURIString(item[@"uri"] ?: item[@"URI"]);
            } else {
                uri = sgURIString(item);
            }
            if (uri.length && ![uri isEqualToString:lastTrackedSnapshot] && [recentSnapshot containsObject:uri]) {
                [deferred addObject:item];
            } else {
                [primary addObject:item];
            }
        }

        if (primary.count > 0 && deferred.count > 0) {
            [primary addObjectsFromArray:deferred];
            return primary;
        }
        return obj;
    }

    if ([obj isKindOfClass:NSDictionary.class]) {
        NSDictionary *dict = (NSDictionary *)obj;
        NSMutableDictionary *mutable = [dict mutableCopy];
        BOOL changed = NO;
        for (NSString *key in @[@"tracks", @"items", @"pages", @"elements"]) {
            id val = dict[key];
            id updated = sgFilterPayload(val);
            if (updated && updated != val) {
                mutable[key] = updated;
                changed = YES;
            }
        }
        return changed ? mutable : obj;
    }

    return obj;
}

static id sgPrepareContext(id context) {
    id copied = SGAutoMixCopyContext(context);
    if (!copied || !SGAutoMixEnabled()) return copied;
    id filtered = sgFilterPayload(copied);
    return filtered ?: copied;
}

static id sgPrepareRequest(id request, BOOL nested) {
    id copied = SGAutoMixCopyRequest(request, nested);
    if (!copied || !SGAutoMixEnabled()) return copied;
    id filtered = sgFilterPayload(copied);
    return filtered ?: copied;
}

static void sgEmitMixTelemetry(SPTPlayerState *state) {
    if (!SGAutoMixEnabled() || !state) return;
    NSString *uri = sgURIString(state.track) ?: @"";
    NSString *ctx = sgURIString(state.contextURI) ?: @"";
    double durSec = sgExtractDurationSec(state);
    if (durSec <= 0) durSec = sgExtractDurationSec(state.track);

    __block BOOL contextChanged = NO;
    dispatch_sync(sgMixQueue(), ^{
        if (uri.length && ![uri isEqualToString:sgLastTrackedURI]) {
            sgLastTrackedURI = [uri copy];
            if (!sgRecentURIs) sgRecentURIs = [NSMutableArray array];
            [sgRecentURIs removeObject:uri];
            [sgRecentURIs addObject:uri];
            while (sgRecentURIs.count > 16) {
                [sgRecentURIs removeObjectAtIndex:0];
            }

            if (durSec > 15.0 && durSec < 1800.0) {
                if (!sgRecentDurations) sgRecentDurations = [NSMutableArray array];
                [sgRecentDurations addObject:@(durSec)];
                while (sgRecentDurations.count > 8) {
                    [sgRecentDurations removeObjectAtIndex:0];
                }
            }
        }

        if (ctx.length && ![ctx isEqualToString:sgLastContextURI]) {
            sgLastContextURI = [ctx copy];
            contextChanged = YES;
        }
    });

    if (contextChanged) {
        SGAutoMixApplyCurrentPlayback();
    }

    double startSec = 0, endSec = 0;
    NSString *nextTitle = nil;
    BOOL hasWindow = SGAutoMixMixWindow(&startSec, &endSec, &nextTitle);
    NSString *status = SGAutoMixStatus() ?: @"";
    NSString *details = SGAutoMixTransitionDetails() ?: @"";
    NSString *lastTr = SGAutoMixLastTransition() ?: @"";

    NSString *snapshot = [NSString stringWithFormat:@"%@|%@|%@|%@|%d|%.1f|%.1f|%@",
                          ctx, uri, status, details, hasWindow ? 1 : 0, startSec, endSec, nextTitle ?: @""];

    __block BOOL snapshotChanged = NO;
    dispatch_sync(sgMixQueue(), ^{
        if (![snapshot isEqualToString:sgLastMixSnapshot]) {
            sgLastMixSnapshot = [snapshot copy];
            snapshotChanged = YES;
        }
    });
    if (!snapshotChanged) return;

    if (hasWindow) {
        SGLog(@"automix window: %.1fs–%.1fs -> %@ (%@)", startSec, endSec, nextTitle ?: @"next", details);
    } else if (lastTr.length) {
        SGLog(@"automix last: %@", lastTr);
    }

    if (SGAutoMixStatusDidChangeNotification) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:SGAutoMixStatusDidChangeNotification object:nil];
        });
    }
}

@implementation SGAutoMixWatch
- (void)playerStateDidChange:(SPTPlayerState *)state {
    SGAutoMixPlayerStateChanged(state);
    sgEmitMixTelemetry(state);
}
@end

%hook SPTEsperantoPlayer
- (void)addPlayerObserver:(id)observer {
    %orig;
    SGAutoMixPlayerAvailable(self);
}
- (id)playContext:(id)context options:(id)options loggingParams:(id)logging origin:(id)origin {
    SGAutoMixPlayerAvailable(self);
    return %orig(sgPrepareContext(context), options, logging, origin);
}
- (id)executePlayCommand:(id)context options:(id)options loggingParams:(id)logging origin:(id)origin {
    SGAutoMixPlayerAvailable(self);
    return %orig(sgPrepareContext(context), options, logging, origin);
}
- (id)preparePlaybackOfContext:(id)context options:(id)options viewURI:(id)uri playOrigin:(id)origin {
    return %orig(sgPrepareContext(context), options, uri, origin);
}
- (id)preparePlaybackOfContext:(id)context options:(id)options viewURI:(id)uri {
    return %orig(sgPrepareContext(context), options, uri);
}
- (id)updateWithContext:(id)context {
    return %orig(sgPrepareContext(context));
}
%end

%hook ESPContextPlayerClientImpl
- (id)play:(id)request onResponse:(id)response {
    return %orig(sgPrepareRequest(request, YES), response);
}
- (id)preparePlay:(id)request onResponse:(id)response {
    return %orig(sgPrepareRequest(request, NO), response);
}
- (id)updateContext:(id)request onResponse:(id)response {
    return %orig(sgPrepareRequest(request, NO), response);
}
%end

%hook _TtC31Preferences_CorePreferencesImpl28SPTPreferencesImplementation
- (id)initWithScheduler:(id)scheduler {
    id preferences = %orig;
    SGAutoMixPreferencesAvailable(preferences);
    return preferences;
}
- (BOOL)audioAutomix {
    SGAutoMixPreferencesAvailable(self);
    return %orig;
}
- (BOOL)audioCrossfade {
    SGAutoMixPreferencesAvailable(self);
    return %orig;
}
- (NSInteger)audioCrossfadeTime {
    SGAutoMixPreferencesAvailable(self);
    NSInteger orig = %orig;
    __block NSInteger baseToUse = orig;
    dispatch_sync(sgMixQueue(), ^{
        if (!sgHasSavedBaseCrossfade && orig > 0) {
            sgSavedBaseCrossfade = orig;
            sgHasSavedBaseCrossfade = YES;
        }
        if (sgHasSavedBaseCrossfade) {
            baseToUse = sgSavedBaseCrossfade;
        }
    });
    if (!SGAutoMixEnabled()) return orig;
    return sgComputedBlendSeconds(baseToUse);
}
- (void)setAudioAutomix:(BOOL)value {
    SGAutoMixPreferenceChanged(self, @"automix", @(value));
    %orig;
    SGAutoMixPreferencesAvailable(self);
    SGAutoMixSettingsChanged();
}
- (void)setAudioCrossfade:(BOOL)value {
    SGAutoMixPreferenceChanged(self, @"crossfade", @(value));
    %orig;
    SGAutoMixPreferencesAvailable(self);
    SGAutoMixSettingsChanged();
}
- (void)setAudioCrossfadeTime:(NSInteger)value {
    dispatch_sync(sgMixQueue(), ^{
        sgSavedBaseCrossfade = value;
        sgHasSavedBaseCrossfade = value > 0;
    });
    SGAutoMixPreferenceChanged(self, @"time", @(value));
    %orig;
    SGAutoMixPreferencesAvailable(self);
    SGAutoMixSettingsChanged();
}
%end

%hook SPTRemoteConfigCoreImpl
- (BOOL)setConfigurationProto:(id)configuration bootstrap:(BOOL)bootstrap {
    return %orig(SGAutoMixConfiguration(configuration), bootstrap);
}
%end

%ctor {
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if (!SGAutoMixSupportedVersion(version)) return;
    if (SGAutoMixEnabled()) {
        SGFlagForcer force = ^id(NSString *key) {
            return SGAutoMixForcedFlagValue(key);
        };
        SGRegisterFlagForcer(YES, force, force);
    }
    %init;
    static SGAutoMixWatch *watch;
    watch = [SGAutoMixWatch new];
    SGAddPlayerStateObserver(watch);
    SGRequireClasses(@[@"SPTEsperantoPlayer", @"SPTPlayerContext", @"ESPContextPlayerClientImpl", @"ESPContext", @"SPTRemoteConfigCoreImpl",
        @"_TtC31Preferences_CorePreferencesImpl28SPTPreferencesImplementation"]);
}