#import "AutoMix.h"
#import "Core/SGPrefs.h"
#import "Core/SGLog.h"
#import "Shared/Player/PlayerState.h"
#import <objc/message.h>
#include <math.h>

static id sg_preferences;
static id sg_state;
static __weak id sg_player;
static BOOL sg_writing;
static NSString *sg_applied;
static NSString *sg_status = @"Waiting for Spotify's player";
static NSString *sg_lastTransition, *sg_lastTrackURI, *sg_lastEngine;
static NSString *const kSavedPreferences = @"spotifyglass.automix.savedPreferences";

static NSString *sgLocalURIString(id obj) {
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

static id get(id object, NSString *name) {
    if (!object || !name.length) return nil;
    SEL selector = NSSelectorFromString(name);
    return [object respondsToSelector:selector] ? ((id (*)(id, SEL))objc_msgSend)(object, selector) : nil;
}

static BOOL available(id preferences) {
    if (!preferences) return NO;
    for (NSString *selector in @[@"audioAutomix", @"setAudioAutomix:", @"audioCrossfade", @"setAudioCrossfade:",
                               @"audioCrossfadeTime", @"setAudioCrossfadeTime:"]) {
        if (![preferences respondsToSelector:NSSelectorFromString(selector)]) return NO;
    }
    return YES;
}

static BOOL readBool(id preferences, NSString *name) {
    if (!preferences || !name.length) return NO;
    SEL sel = NSSelectorFromString(name);
    return [preferences respondsToSelector:sel] ? ((BOOL (*)(id, SEL))objc_msgSend)(preferences, sel) : NO;
}

static NSInteger readTime(id preferences) {
    if (!preferences) return 0;
    SEL sel = NSSelectorFromString(@"audioCrossfadeTime");
    NSInteger raw = [preferences respondsToSelector:sel] ? ((NSInteger (*)(id, SEL))objc_msgSend)(preferences, sel) : 0;
    return raw > 100 ? (raw / 1000) : raw;
}

static NSDictionary *snapshot(void) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:kSavedPreferences];
    if (![value isKindOfClass:NSDictionary.class]) return nil;
    for (NSString *key in @[@"automix", @"crossfade", @"time"]) {
        if (![value[key] isKindOfClass:NSNumber.class]) return nil;
    }
    return value;
}

static void setStatus(NSString *status) {
    if (!status.length || [sg_status isEqualToString:status]) return;
    sg_status = [status copy];
    SGLog(@"automix: %@", status);
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:SGAutoMixStatusDidChangeNotification object:nil];
    });
}

static BOOL writePreferences(BOOL automix, BOOL crossfade, NSInteger seconds) {
    if (!available(sg_preferences)) return NO;
    NSInteger clampedSec = MAX(0, MIN(12, seconds));
    sg_writing = YES;
    @try {
        if (readTime(sg_preferences) != clampedSec) {
            ((void (*)(id, SEL, NSInteger))objc_msgSend)(sg_preferences, NSSelectorFromString(@"setAudioCrossfadeTime:"), clampedSec);
        }
        if (readBool(sg_preferences, @"audioCrossfade") != crossfade) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(sg_preferences, NSSelectorFromString(@"setAudioCrossfade:"), crossfade);
        }
        if (readBool(sg_preferences, @"audioAutomix") != automix) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(sg_preferences, NSSelectorFromString(@"setAudioAutomix:"), automix);
        }
        return YES;
    } @catch (NSException *exception) {
        SGLog(@"automix: preferences failed: %@", exception.reason);
        return NO;
    } @finally {
        sg_writing = NO;
    }
}

static void restorePreferences(void) {
    NSDictionary *saved = snapshot();
    if (!saved) return;
    if (writePreferences([saved[@"automix"] boolValue], [saved[@"crossfade"] boolValue], [saved[@"time"] integerValue])) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:kSavedPreferences];
        sg_applied = nil;
    }
}

void SGAutoMixRestorePreferences(void) {
    if (NSThread.isMainThread) {
        restorePreferences();
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{ restorePreferences(); });
    }
}

static NSDictionary *metadata(id track) {
    id value = get(track, @"metadata");
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static BOOL eligibleState(id state) {
    if (!state) return NO;
    NSString *context = sgLocalURIString(get(state, @"contextURI"));
    id track = get(state, @"track");
    if (!SGAutoMixContextAllowed(context) || !SGAutoMixTrackAllowed(sgLocalURIString(get(track, @"URI")), get(track, @"provider"))) {
        return NO;
    }
    id future = get(state, @"future");
    if ([future isKindOfClass:NSArray.class] && [future count] > 0) {
        id next = [future firstObject];
        if (!SGAutoMixTrackAllowed(sgLocalURIString(get(next, @"URI")), get(next, @"provider"))) {
            return NO;
        }
    }
    return YES;
}

static void apply(void) {
    if (sg_writing) return;
    if (!SGAutoMixEnabled()) {
        restorePreferences();
        setStatus(@"Off · Spotify's playback settings");
        return;
    }
    if (!sg_state) {
        setStatus(@"Waiting for Spotify's player");
        return;
    }
    if (!eligibleState(sg_state)) {
        restorePreferences();
        setStatus(@"Spotify's settings · outside selected music contexts");
        return;
    }
    if (!available(sg_preferences)) {
        setStatus(@"Waiting for Spotify's playback preferences");
        return;
    }

    id track = get(sg_state, @"track");
    BOOL planned = SGAutoMixHasTransition(metadata(track));
    BOOL beat = SGAutoMixUsesBeatMatching();
    BOOL fade = !beat || !planned;
    NSInteger blendSec = SGAutoMixBlendSeconds();
    NSInteger time = fade ? blendSec : 0;
    NSString *signature = [NSString stringWithFormat:@"%d:%d:%ld", beat, fade, (long)time];

    if (![signature isEqualToString:sg_applied]) {
        if (!snapshot()) {
            NSDictionary *saved = @{
                @"automix": @(readBool(sg_preferences, @"audioAutomix")),
                @"crossfade": @(readBool(sg_preferences, @"audioCrossfade")),
                @"time": @(readTime(sg_preferences))
            };
            [NSUserDefaults.standardUserDefaults setObject:saved forKey:kSavedPreferences];
        }
        if (!writePreferences(beat, fade, time)) {
            setStatus(@"Spotify's playback preferences unavailable");
            return;
        }
        sg_applied = signature;
    }

    if (beat && planned) {
        setStatus(@"Next transition · Spotify plan");
    } else {
        setStatus([NSString stringWithFormat:beat ? @"Next transition · %ld s crossfade (no Spotify plan)" : @"Next transition · %ld s crossfade", (long)blendSec]);
    }
}

void SGAutoMixPlayerAvailable(id player) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGAutoMixPlayerAvailable(player); });
        return;
    }
    sg_player = player;
}

BOOL SGAutoMixApplyCurrentPlayback(void) {
    if (!NSThread.isMainThread) return NO;
    id state = SGPlayerState() ?: get(sg_player, @"state") ?: sg_state;
    if (state) sg_state = state;
    sg_applied = nil;
    apply();
    SGLog(@"automix: Apply enabled=%d state=%@ player=%@ preferences=%@ result=%@",
          SGAutoMixEnabled(),
          NSStringFromClass([state class]),
          NSStringFromClass([sg_player class]),
          NSStringFromClass([sg_preferences class]),
          sg_status);
    return SGAutoMixEnabled() && state && eligibleState(state) && available(sg_preferences) && sg_applied != nil;
}

BOOL SGAutoMixPreviewTransition(void) {
    if (!SGAutoMixApplyCurrentPlayback()) return NO;
    id player = sg_player;
    SEL durationSelector = NSSelectorFromString(@"duration");
    SEL seekSelector = NSSelectorFromString(@"seekTo:");
    id future = get(sg_state, @"future");
    if (!player || !sg_state || ![player respondsToSelector:seekSelector] || ![sg_state respondsToSelector:durationSelector] ||
        ![future isKindOfClass:NSArray.class] || [future count] == 0) {
        return NO;
    }
    double duration = ((double (*)(id, SEL))objc_msgSend)(sg_state, durationSelector);
    if (duration > 10000.0) duration /= 1000.0;
    if (!isfinite(duration) || duration <= 15.0) return NO;
    ((id (*)(id, SEL, double))objc_msgSend)(player, seekSelector, duration - 15.0);
    return YES;
}

void SGAutoMixPreferencesAvailable(id preferences) {
    dispatch_block_t update = ^{
        if (!preferences || sg_preferences == preferences || !available(preferences)) return;
        sg_applied = nil;
        sg_preferences = preferences;
        SGLog(@"automix: captured playback preferences from %@", NSStringFromClass([preferences class]));
        apply();
    };
    if (NSThread.isMainThread) {
        update();
    } else {
        dispatch_async(dispatch_get_main_queue(), update);
    }
}

void SGAutoMixPreferenceChanged(id preferences, NSString *key, id value) {
    if (!NSThread.isMainThread || sg_writing || preferences != sg_preferences || !key.length || !value || !snapshot()) return;
    NSMutableDictionary *saved = [snapshot() mutableCopy];
    saved[key] = value;
    [NSUserDefaults.standardUserDefaults setObject:saved forKey:kSavedPreferences];
    sg_applied = nil;
}

void SGAutoMixPlayerStateChanged(id state) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGAutoMixPlayerStateChanged(state); });
        return;
    }
    sg_state = state;
    if (SGAutoMixEnabled() && eligibleState(state)) {
        id track = get(state, @"track");
        NSString *uri = sgLocalURIString(get(track, @"URI"));
        if (uri.length && sg_lastTrackURI.length && ![uri isEqualToString:sg_lastTrackURI]) {
            NSString *title = get(track, @"trackTitle");
            if (![title isKindOfClass:NSString.class]) title = nil;
            NSString *engine = sg_lastEngine ?: @"Spotify settings";
            NSDateFormatter *clock = [NSDateFormatter new];
            clock.dateFormat = @"HH:mm";
            sg_lastTransition = [NSString stringWithFormat:@"%@ · %@ · %@",
                                 [clock stringFromDate:NSDate.date],
                                 engine,
                                 title.length ? title : @"Song"];
            [NSNotificationCenter.defaultCenter postNotificationName:SGAutoMixStatusDidChangeNotification object:nil];
        }
        sg_lastTrackURI = [uri copy];
        sg_lastEngine = (SGAutoMixUsesBeatMatching() && SGAutoMixHasTransition(metadata(track)))
            ? @"Spotify plan selected"
            : @"crossfade selected";
    } else {
        sg_lastTrackURI = nil;
        sg_lastEngine = nil;
    }
    apply();
}

void SGAutoMixSettingsChanged(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGAutoMixSettingsChanged(); });
        return;
    }
    sg_applied = nil;
    apply();
}

NSString *SGAutoMixStatus(void) {
    return sg_status;
}

NSString *SGAutoMixLastTransition(void) {
    return sg_lastTransition;
}

static double planScale(double start, double length, double duration) {
    if (duration > 0) return (start > duration || (length > duration && length > 12)) ? 1000.0 : 1.0;
    return (start > 3600.0 || length > 3600.0) ? 1000.0 : 1.0;
}

static double metadataNumber(NSDictionary *metadata, NSString *key) {
    id value = metadata[key];
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value doubleValue];
    if (![value isKindOfClass:NSString.class]) return NAN;
    double number = 0;
    NSScanner *scanner = [NSScanner scannerWithString:value];
    return [scanner scanDouble:&number] && scanner.isAtEnd ? number : NAN;
}

BOOL SGAutoMixMixWindow(double *outStart, double *outEnd, NSString **outNext) {
    id state = SGPlayerState() ?: sg_state;
    if (!SGAutoMixEnabled() || !state || !eligibleState(state)) return NO;
    NSDictionary *details = metadata(get(state, @"track"));
    SEL durationSelector = NSSelectorFromString(@"duration");
    double duration = [state respondsToSelector:durationSelector]
        ? ((double (*)(id, SEL))objc_msgSend)(state, durationSelector) : 0;
    if (duration > 10000.0) duration /= 1000.0;
    if (!isfinite(duration) || duration < 0) duration = 0;

    BOOL planned = SGAutoMixUsesBeatMatching() && SGAutoMixHasTransition(details);
    double start = 0, length = 0;
    if (planned) {
        double rawLength = metadataNumber(details, @"audio.fade_out_duration");
        if (!isfinite(rawLength) || rawLength <= 0) rawLength = metadataNumber(details, @"audio.fade_overlap");
        if (details[@"audio.fade_out_start_time"] != nil) {
            double rawStart = metadataNumber(details, @"audio.fade_out_start_time");
            double scale = planScale(rawStart, rawLength, duration);
            start = rawStart / scale;
            length = rawLength / scale;
        } else {
            double rawStop = metadataNumber(details, @"media.stop_position");
            if (isfinite(rawStop) && rawStop > 0 && isfinite(rawLength) && rawLength > 0) {
                double scale = planScale(rawStop, rawLength, duration);
                length = rawLength / scale;
                start = (rawStop / scale) - length;
            } else if (duration > 0 && isfinite(rawLength) && rawLength > 0) {
                double scale = planScale(0, rawLength, duration);
                length = rawLength / scale;
                start = duration - length;
            } else {
                return NO;
            }
        }
        if (!isfinite(length) || length <= 0) return NO;
    } else {
        length = (double)SGAutoMixBlendSeconds();
        if (duration <= length) return NO;
        start = duration - length;
    }

    if (!isfinite(start) || start < 0 || (duration > 0 && start >= duration)) return NO;
    NSString *next = nil;
    id future = get(state, @"future");
    NSArray *tracks = [future isKindOfClass:NSArray.class] ? future : @[];
    id transition = details[@"automix.transition_uri"];
    BOOL named = planned && [transition isKindOfClass:NSString.class];
    for (id track in tracks) {
        if (named && ![sgLocalURIString(get(track, @"URI")) isEqualToString:transition]) continue;
        id title = get(track, @"trackTitle");
        if ([title isKindOfClass:NSString.class]) next = title;
        break;
    }
    if (outStart) *outStart = start;
    if (outEnd) *outEnd = MIN(start + length, duration > 0 ? duration : start + length);
    if (outNext) *outNext = next;
    return YES;
}

NSString *SGAutoMixTransitionDetails(void) {
    id state = SGPlayerState() ?: sg_state;
    NSDictionary *details = metadata(get(state, @"track"));
    NSMutableArray *lines = [NSMutableArray array];
    [lines addObject:sg_player ? @"Playback controls: connected" : @"Playback controls: waiting for the player"];
    if (available(sg_preferences)) {
        [lines addObject:[NSString stringWithFormat:@"Spotify AutoMix: %@", readBool(sg_preferences, @"audioAutomix") ? @"on" : @"off"]];
        [lines addObject:[NSString stringWithFormat:@"Spotify crossfade: %@ · %ld s",
                          readBool(sg_preferences, @"audioCrossfade") ? @"on" : @"off",
                          (long)readTime(sg_preferences)]];
    } else {
        [lines addObject:@"Playback settings: waiting for Spotify"];
    }
    [lines addObject:@"\nTransition metadata:"];
    NSUInteger before = lines.count;
    for (NSString *key in @[@"automix.mode", @"automix.transition_uri", @"audio.fade_overlap", @"audio.fade_out_start_time",
                           @"audio.fade_out_duration", @"media.stop_position", @"audio.speed_automation"]) {
        id value = details[key];
        if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]) {
            [lines addObject:[NSString stringWithFormat:@"%@: %@", key, value]];
        }
    }
    if (lines.count == before) [lines addObject:@"Spotify has supplied no transition metadata for this song."];
    return [lines componentsJoinedByString:@"\n"];
}

static NSString *contextURI(id context) {
    if (!context) return nil;
    for (NSString *sel in @[@"URI", @"uri", @"URL", @"url"]) {
        NSString *value = sgLocalURIString(get(context, sel));
        if (value.length > 0) return value;
    }
    id pages = get(context, @"pages");
    if ([pages isKindOfClass:NSArray.class] && [pages count] > 0) {
        id firstPage = [pages firstObject];
        for (NSString *sel in @[@"pageURL", @"pageURI", @"URI", @"URL"]) {
            NSString *value = sgLocalURIString(get(firstPage, sel));
            if (value.length > 0) return value;
        }
    }
    return nil;
}

static void askedOnce(NSString *uri, NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    NSString *mark = [NSString stringWithFormat:@"%@ %@", uri.length ? uri : @"(no context)", what ?: @""];
    if ([logged containsObject:mark]) return;
    [logged addObject:mark];
    SGLog(@"automix: %@", mark);
}

id SGAutoMixCopyContext(id context) {
    if (!SGAutoMixEnabled() || !context) return context;
    NSString *uri = contextURI(context);
    if (![context conformsToProtocol:@protocol(NSCopying)]
        || ![context respondsToSelector:NSSelectorFromString(@"metadata")]
        || ![context respondsToSelector:NSSelectorFromString(@"setMetadata:")]) {
        askedOnce(uri, [NSString stringWithFormat:@"cannot ask for a transition, %@ carries no context metadata",
                        NSStringFromClass(object_getClass(context))]);
        return context;
    }
    @try {
        if (!uri.length) {
            askedOnce(nil, @"cannot ask for a transition, the context has no URI");
            return context;
        }
        NSDictionary *patched = SGAutoMixContextMetadata(uri, get(context, @"metadata"));
        if (!patched) return context;
        id copy = [context copy];
        if (!copy || copy == context) {
            askedOnce(uri, @"cannot ask for a transition, the context does not copy");
            return context;
        }
        ((void (*)(id, SEL, id))objc_msgSend)(copy, NSSelectorFromString(@"setMetadata:"), [patched mutableCopy]);
        askedOnce(uri, @"asked for a transition");
        return copy;
    } @catch (NSException *exception) {
        SGLog(@"automix: context left unchanged: %@", exception.reason);
        return context;
    }
}

id SGAutoMixCopyRequest(id request, BOOL nested) {
    if (!SGAutoMixEnabled() || !request || ![request conformsToProtocol:@protocol(NSCopying)]) return request;
    @try {
        id owner = nested ? get(request, @"preparePlayRequest") : request;
        id context = get(owner, @"context");
        id changed = SGAutoMixCopyContext(context);
        if (!context || changed == context) return request;
        id copy = [request copy];
        if (!copy || copy == request) return request;
        id copiedOwner = nested ? get(copy, @"preparePlayRequest") : copy;
        if (!copiedOwner || copiedOwner == owner || ![copiedOwner respondsToSelector:NSSelectorFromString(@"setContext:")]) {
            askedOnce(nil, [NSString stringWithFormat:@"the transition was dropped, %@ cannot carry a patched context",
                            NSStringFromClass(object_getClass(request))]);
            return request;
        }
        ((void (*)(id, SEL, id))objc_msgSend)(copiedOwner, NSSelectorFromString(@"setContext:"), changed);
        return copy;
    } @catch (NSException *exception) {
        SGLog(@"automix: request left unchanged: %@", exception.reason);
        return request;
    }
}