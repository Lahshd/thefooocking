#import "AutoMix.h"
#import "Core/SGPrefs.h"
#import "Shared/AdBlock/Protobuf.h"
#include <math.h>

NSNotificationName const SGAutoMixStatusDidChangeNotification = @"spotifyglass.automix.statusChanged";

static NSString *sgTrimmedLower(NSString *str) {
    if (![str isKindOfClass:NSString.class]) return @"";
    return [[str stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
}

BOOL SGAutoMixSupportedVersion(NSString *version) {
    if (![version isKindOfClass:NSString.class] || version.length == 0) return NO;
    return [version isEqualToString:@"9.1.78"] ||
           [version isEqualToString:@"9.1.90"] ||
           [version isEqualToString:@"9.1.94"] ||
           [version isEqualToString:@"9.2.2"];
}

BOOL SGAutoMixEnabled(void) {
    return SGFlag(SGKeyAutoMix, NO);
}

BOOL SGAutoMixUsesBeatMatching(void) {
    return SGInt(SGKeyAutoMixStyle, 0) == 0;
}

NSInteger SGAutoMixBlendSeconds(void) {
    NSInteger val = SGInt(SGKeyAutoMixLength, 5);
    return MAX(1, MIN(12, val));
}

BOOL SGAutoMixContextAllowed(NSString *uri) {
    if (![uri isKindOfClass:NSString.class] || uri.length == 0) return NO;
    NSString *clean = uri;
    if ([clean hasPrefix:@"context://"]) {
        clean = [clean substringFromIndex:10];
    }
    NSString *lower = sgTrimmedLower(clean);
    NSArray<NSString *> *parts = [lower componentsSeparatedByString:@":"];
    if (parts.count < 3 || ![parts[0] isEqualToString:@"spotify"]) return NO;

    NSString *kind = parts[1];
    if ([kind isEqualToString:@"collection"] || [kind isEqualToString:@"user"]) {
        if ([parts.lastObject isEqualToString:@"tracks"]) {
            return SGFlag(SGKeyAutoMixLikedSongs, YES);
        }
        if ([parts containsObject:@"playlist"]) {
            return SGFlag(SGKeyAutoMixPlaylists, YES);
        }
        return NO;
    }
    if ([kind isEqualToString:@"playlist"]) {
        return SGFlag(SGKeyAutoMixPlaylists, YES);
    }
    if ([kind isEqualToString:@"album"]) {
        return SGFlag(SGKeyAutoMixAlbums, YES);
    }
    if ([kind isEqualToString:@"station"] || [kind isEqualToString:@"radio"] || [kind isEqualToString:@"artist"]) {
        return SGFlag(SGKeyAutoMixRadio, YES);
    }
    return NO;
}

BOOL SGAutoMixTrackAllowed(NSString *uri, NSString *provider) {
    NSString *lowerURI = sgTrimmedLower(uri);
    if (lowerURI.length == 0 || ![lowerURI hasPrefix:@"spotify:track:"]) return NO;

    NSString *lowerProvider = sgTrimmedLower(provider);
    if ([lowerProvider isEqualToString:@"queue"] && !SGFlag(SGKeyAutoMixQueue, YES)) {
        return NO;
    }
    if (([lowerProvider isEqualToString:@"autoplay"] || [lowerProvider isEqualToString:@"autoplay-resolver"]) &&
        !SGFlag(SGKeyAutoMixAutoplay, YES)) {
        return NO;
    }
    return YES;
}

BOOL SGAutoMixHasTransition(NSDictionary *metadata) {
    if (![metadata isKindOfClass:NSDictionary.class]) return NO;

    id uri = metadata[@"automix.transition_uri"];
    if ([uri isKindOfClass:NSString.class] && [(NSString *)uri stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length > 0) {
        return YES;
    }

    for (NSString *key in @[@"audio.fade_out_duration", @"audio.fade_overlap"]) {
        id value = metadata[key];
        double number = 0;
        if ([value isKindOfClass:NSNumber.class]) {
            number = [(NSNumber *)value doubleValue];
        } else if ([value isKindOfClass:NSString.class]) {
            NSString *trimmed = [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSScanner *scanner = [NSScanner scannerWithString:trimmed];
            if (![scanner scanDouble:&number] || !scanner.isAtEnd) continue;
        } else {
            continue;
        }
        if (isfinite(number) && number > 0) return YES;
    }
    return NO;
}

NSDictionary *SGAutoMixContextMetadata(NSString *uri, NSDictionary *metadata) {
    if (!SGAutoMixEnabled() || !SGAutoMixUsesBeatMatching() || !SGAutoMixContextAllowed(uri)) return nil;
    if (metadata && ![metadata isKindOfClass:NSDictionary.class]) return nil;
    if (metadata[@"automix.mode"] != nil) return nil;

    NSMutableDictionary *patched = metadata ? [metadata mutableCopy] : [NSMutableDictionary dictionary];
    patched[@"automix.mode"] = @"regular";
    patched[@"automix.ignore_setting"] = @"true";
    patched[@"automix.queue"] = SGFlag(SGKeyAutoMixQueue, YES) ? @"true" : @"false";
    patched[@"automix.autoplay"] = SGFlag(SGKeyAutoMixAutoplay, YES) ? @"true" : @"false";
    return [patched copy];
}

static NSDictionary<NSString *, NSNumber *> *playbackFlags(void) {
    static NSDictionary<NSString *, NSNumber *> *flags;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        flags = @{
            @"core-automix.automix_enabled": @YES,
            @"core-playback-setup.crossfade_enabled": @YES,
            @"ios-feature-settings.automix_enabled": @YES,
            @"ios-feature-settings.crossfade_enabled": @YES,
            @"ios-feature-settings.use_playback_settings_crossfade": @NO,
            @"playback-settings.use_playback_settings_crossfade": @NO,
        };
    });
    return flags;
}

id SGAutoMixForcedFlagValue(NSString *key) {
    if (![key isKindOfClass:NSString.class] || key.length == 0) return nil;
    return playbackFlags()[key];
}

NSData *SGAutoMixConfiguration(NSData *configuration) {
    if (!SGAutoMixEnabled() || ![configuration isKindOfClass:NSData.class] || configuration.length == 0) {
        return configuration;
    }

    NSMutableArray<SGPBField *> *fields = SGPBParse(configuration);
    if (![fields isKindOfClass:NSMutableArray.class] || fields.count == 0) {
        return configuration;
    }

    NSDictionary<NSString *, NSNumber *> *required = playbackFlags();
    NSMutableSet<NSString *> *found = [NSMutableSet set];

    for (SGPBField *field in fields) {
        if (!field || field.number != 3 || field.wire != 2 || !field.payload) continue;

        NSMutableArray<SGPBField *> *value = SGPBParse(field.payload);
        if (![value isKindOfClass:NSMutableArray.class] || value.count == 0) continue;

        SGPBField *idField = SGPBFirst(value, 1);
        if (!idField || !idField.payload) continue;

        NSArray<SGPBField *> *identifier = SGPBParse(idField.payload);
        if (![identifier isKindOfClass:NSArray.class] || identifier.count == 0) continue;

        NSString *component = SGPBText(SGPBFirst(identifier, 1));
        NSString *property = SGPBText(SGPBFirst(identifier, 2));
        if (![component isKindOfClass:NSString.class] || ![property isKindOfClass:NSString.class] ||
            component.length == 0 || property.length == 0) {
            continue;
        }

        NSString *key = [NSString stringWithFormat:@"%@.%@", component, property];
        NSNumber *forced = required[key];
        if (!forced) continue;

        [found addObject:key];
        NSIndexSet *oldValue = [value indexesOfObjectsPassingTest:^BOOL(SGPBField *entry, NSUInteger idx, BOOL *stop) {
            return entry && entry.number >= 3 && entry.number <= 5;
        }];
        if (oldValue.count > 0) {
            [value removeObjectsAtIndexes:oldValue];
        }
        NSData *boolPayload = SGPBSerialize(@[SGPBVarint(1, forced.boolValue)]);
        SGPBField *newValueField = SGPBBytes(3, boolPayload);
        if (newValueField) {
            [value addObject:newValueField];
        }
        NSData *serializedValue = SGPBSerialize(value);
        if (serializedValue) {
            field.payload = serializedValue;
        }
    }

    for (NSString *key in [required.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if ([found containsObject:key]) continue;
        NSRange separator = [key rangeOfString:@"."];
        if (separator.location == NSNotFound || separator.location == 0 || separator.location + 1 >= key.length) {
            continue;
        }
        NSString *component = [key substringToIndex:separator.location];
        NSString *property = [key substringFromIndex:separator.location + 1];
        NSData *identifier = SGPBSerialize(@[
            SGPBString(1, component),
            SGPBString(2, property)
        ]);
        NSData *boolPayload = SGPBSerialize(@[SGPBVarint(1, required[key].boolValue)]);
        if (identifier && boolPayload) {
            SGPBField *entry = SGPBBytes(3, SGPBSerialize(@[
                SGPBBytes(1, identifier),
                SGPBBytes(3, boolPayload)
            ]));
            if (entry) {
                [fields addObject:entry];
            }
        }
    }

    NSData *result = SGPBSerialize(fields);
    return result ?: configuration;
}