#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "AutoMix.h"

static void sgPresentAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = SGTopController();
        if (!top || top.presentedViewController) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title ?: @""
                                                                      message:message ?: @""
                                                               preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    });
}

static SGModRow *contextRow(NSString *title, NSString *key) {
    SGModRow *row = SGSwitchRow(title, nil, key);
    row.waitsOn = SGKeyAutoMix;
    row.changed = ^(BOOL on) {
        SGAutoMixSettingsChanged();
    };
    return row;
}

static NSString *configLines(void) {
    NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    if (!caches) return @"Unable to locate Caches directory.";

    NSURL *file = [[caches URLByAppendingPathComponent:@"spoti.pw/AdBlock" isDirectory:YES]
                   URLByAppendingPathComponent:@"live-config.txt"];
    NSError *err = nil;
    NSString *text = [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:&err];
    if (!text.length) {
        return @"No config recorded yet: Spoof Premium off, or nothing fetched this launch.";
    }

    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSString *lower = line.lowercaseString;
        if (![lower containsString:@"crossfade"] &&
            ![lower containsString:@"automix"] &&
            ![lower containsString:@"gapless"]) {
            continue;
        }
        [lines addObject:line];
    }
    return lines.count > 0 ? [lines componentsJoinedByString:@"\n"]
                           : @"The config says nothing about crossfade or automix.";
}

UIViewController *SGAutoMixSettingsPage(void) {
    SGModRow *enabled = SGOptionRow(@"AutoMix", @"Spotify transitions with a crossfade fallback", SGKeyAutoMix);
    enabled.changed = ^(BOOL on) {
        SGAutoMixSettingsChanged();
    };

    SGModRow *style = SGChoiceRow(@"Style", nil, SGKeyAutoMixStyle, @[@"Smart blend", @"Crossfade"], 0);
    style.choiceNotes = @[
        @"Use Spotify's transition plan when available, with crossfade for other songs.",
        @"Use the selected crossfade duration."
    ];
    style.waitsOn = SGKeyAutoMix;
    style.chosen = ^(NSInteger index) {
        SGAutoMixSettingsChanged();
    };

    SGModRow *length = SGSliderRow(@"Crossfade length", @"Also used when no Spotify transition is available",
                                   1, 12, 1,
                                   ^double {
                                       return (double)SGAutoMixBlendSeconds();
                                   },
                                   ^(double value) {
                                       NSInteger clamped = MAX(1, MIN(12, (NSInteger)llround(value)));
                                       SGSetInt(SGKeyAutoMixLength, clamped);
                                       SGAutoMixSettingsChanged();
                                   },
                                   ^NSString *(double value) {
                                       NSInteger clamped = MAX(1, MIN(12, (NSInteger)llround(value)));
                                       return [NSString stringWithFormat:@"%ld s", (long)clamped];
                                   });
    length.waitsOn = SGKeyAutoMix;

    SGModRow *status = SGStatRow(@"Current playback", ^NSString * {
        return SGAutoMixStatus() ?: @"Unavailable";
    });
    status.refreshOn = SGAutoMixStatusDidChangeNotification;

    SGModRow *last = SGStatRow(@"Last track change", ^NSString * {
        return SGAutoMixLastTransition() ?: @"None yet this launch";
    });
    last.refreshOn = SGAutoMixStatusDidChangeNotification;

    SGModRow *apply = SGActionRow(@"Apply to current playback", @"Use this style and duration for the playlist already playing", ^{
        BOOL applied = SGAutoMixApplyCurrentPlayback();
        NSString *msg = applied
            ? @"The transition happens near the end of the song. Use Preview next transition to jump to its last 15 seconds. Smart blend uses Spotify's plan when one is available; otherwise it crossfades."
            : (SGAutoMixStatus() ?: @"AutoMix is waiting.");
        sgPresentAlert(applied ? @"Playback settings applied" : @"AutoMix is waiting", msg);
    });
    apply.waitsOn = SGKeyAutoMix;

    SGModRow *preview = SGActionRow(@"Preview next transition", @"Jump to the last 15 seconds of this song", ^{
        BOOL started = SGAutoMixPreviewTransition();
        NSString *msg = started
            ? @"The song is moving to its final 15 seconds. Listen for the next song to fade in before this one ends. For a clear comparison, choose Crossfade with a 12-second length."
            : @"Play a music playlist or album on this iPhone with another song queued. The current song must be longer than 15 seconds.";
        sgPresentAlert(started ? @"Preview started" : @"Can't preview yet", msg);
    });
    preview.waitsOn = SGKeyAutoMix;

    SGModRow *details = SGStatActionRow(@"Transition details", @"What Spotify has supplied for this song", nil, ^{
        sgPresentAlert(@"Transition details", SGAutoMixTransitionDetails() ?: @"No transition details available.");
    });

    SGModRow *config = SGStatActionRow(@"Spotify's config", @"Crossfade and automix as the server sent them", nil, ^{
        sgPresentAlert(@"Crossfade and automix in Spotify's config", configLines());
    });

    return [[SGModPage alloc] initWithTitle:@"AutoMix"
                                      intro:@"Restart Spotify after enabling AutoMix, then start playback from a playlist or album. Start playback again after changing the context options."
                                   sections:@[
                                       SGSection(nil, @[enabled, style, length]),
                                       SGNotedSection(@"Apply to", @[
                                           contextRow(@"Playlists", SGKeyAutoMixPlaylists),
                                           contextRow(@"Albums", SGKeyAutoMixAlbums),
                                           contextRow(@"Liked Songs", SGKeyAutoMixLikedSongs),
                                           contextRow(@"Artists and radio", SGKeyAutoMixRadio),
                                           contextRow(@"Queued songs", SGKeyAutoMixQueue),
                                           contextRow(@"Autoplay", SGKeyAutoMixAutoplay),
                                       ], @"Other playback keeps Spotify's own settings. Podcasts, audiobooks, local files and ads are left alone."),
                                       SGSection(@"Try it", @[apply, preview]),
                                       SGSection(@"Status", @[status, last, details, config]),
                                   ]
                                     footer:@"Spotify supplies beat-matched transitions for supported songs and contexts. The selected crossfade fills gaps where no transition plan is available. Bluetooth works as local playback; a separate Spotify Connect device controls its own playback capabilities."];
}