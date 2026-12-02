#import "SGAmbientAudio.h"
#import <AVFoundation/AVFoundation.h>

static NSString *const kSGAmbientPlayingKey = @"com.spotifyglass.taurus.ambient.playing";
static NSString *const kSGAmbientSceneIDKey = @"com.spotifyglass.taurus.ambient.sceneID";
static NSString *const kSGAmbientMasterVolKey = @"com.spotifyglass.taurus.ambient.masterVolume";
static NSString *const kSGAmbientSleepTimerKey = @"com.spotifyglass.taurus.ambient.sleepTimerMinutes";
static NSString *const kSGAmbientLevelsDictKey = @"com.spotifyglass.taurus.ambient.soundLevels";
static NSString *const kSGAmbientOptPlayerSwitchKey = @"com.spotifyglass.taurus.ambient.opt.playerSwitch";
static NSString *const kSGAmbientOptHomeCardKey = @"com.spotifyglass.taurus.ambient.opt.homeCard";
static NSString *const kSGAmbientOptLowerMusicKey = @"com.spotifyglass.taurus.ambient.opt.lowerMusic";
static NSString *const kSGAmbientOptPausePodcastsKey = @"com.spotifyglass.taurus.ambient.opt.pausePodcasts";
static NSString *const kSGAmbientOptSleepFadeKey = @"com.spotifyglass.taurus.ambient.opt.sleepFade";

static NSString *const kSGSoundRain = @"rain";
static NSString *const kSGSoundThunder = @"thunder";
static NSString *const kSGSoundFireplace = @"fireplace";
static NSString *const kSGSoundWind = @"wind";
static NSString *const kSGSoundForest = @"forest";
static NSString *const kSGSoundOcean = @"ocean";
static NSString *const kSGSoundCafe = @"cafe";
static NSString *const kSGSoundTrain = @"train";
static NSString *const kSGSoundSoftNoise = @"soft_noise";
static NSString *const kSGSoundBrownNoise = @"brown_noise";
static NSString *const kSGSoundCrickets = @"crickets";
static NSString *const kSGSoundCampfire = @"campfire";
static NSString *const kSGSoundBus = @"bus";
static NSString *const kSGSoundRainCars = @"rain_cars";
static NSString *const kSGSoundBirds = @"birds";
static NSString *const kSGSoundHighway = @"highway";
static NSString *const kSGSoundSubway = @"subway";
static NSString *const kSGSoundKeyboard = @"keyboard";
static NSString *const kSGSoundFan = @"fan";
static NSString *const kSGSoundChimes = @"chimes";

@implementation SGAmbientScenePreset
@end

@interface SGAmbientAudioEngine ()
@property (nonatomic, strong) AVAudioEngine *engine;
@property (nonatomic, strong, nullable) AVAudioSourceNode *sourceNode;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *levels;
@property (nonatomic, strong, nullable) NSTimer *sleepTimer;
@property (nonatomic, assign) NSTimeInterval sleepRemainingSeconds;
@property (nonatomic, assign) double sampleCounter;
@property (nonatomic, assign) uint32_t rngState;
@property (nonatomic, assign) float lpRainL;
@property (nonatomic, assign) float lpRainR;
@property (nonatomic, assign) float lpWindL;
@property (nonatomic, assign) float lpWindR;
@property (nonatomic, assign) float lpOceanL;
@property (nonatomic, assign) float lpOceanR;
@property (nonatomic, assign) float lpCafeL;
@property (nonatomic, assign) float lpCafeR;
@property (nonatomic, assign) float lpTrainL;
@property (nonatomic, assign) float lpTrainR;
@property (nonatomic, assign) float lpBrownL;
@property (nonatomic, assign) float lpBrownR;
@property (nonatomic, assign) float lpSoftL;
@property (nonatomic, assign) float lpSoftR;
@property (nonatomic, assign) float lpBusL;
@property (nonatomic, assign) float lpBusR;
@property (nonatomic, assign) float lpRainCarsL;
@property (nonatomic, assign) float lpRainCarsR;
@property (nonatomic, assign) float lpHighwayL;
@property (nonatomic, assign) float lpHighwayR;
@property (nonatomic, assign) float lpSubwayL;
@property (nonatomic, assign) float lpSubwayR;
@property (nonatomic, assign) float lpFanL;
@property (nonatomic, assign) float lpFanR;
@property (nonatomic, assign) float thunderEnv;
@property (nonatomic, assign) double thunderCooldown;
@end

@implementation SGAmbientAudioEngine

+ (instancetype)sharedEngine {
    static SGAmbientAudioEngine *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

+ (NSArray<NSString *> *)allSoundKeys {
    return @[
        kSGSoundRain, kSGSoundThunder, kSGSoundFireplace, kSGSoundWind,
        kSGSoundForest, kSGSoundOcean, kSGSoundCafe, kSGSoundTrain,
        kSGSoundSoftNoise, kSGSoundBrownNoise, kSGSoundCrickets, kSGSoundCampfire,
        kSGSoundBus, kSGSoundRainCars, kSGSoundBirds, kSGSoundHighway,
        kSGSoundSubway, kSGSoundKeyboard, kSGSoundFan, kSGSoundChimes
    ];
}

+ (NSString *)displayNameForSoundKey:(NSString *)key {
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            kSGSoundRain: @"Rain",
            kSGSoundThunder: @"Thunder",
            kSGSoundFireplace: @"Fireplace",
            kSGSoundWind: @"Wind",
            kSGSoundForest: @"Forest",
            kSGSoundOcean: @"Ocean",
            kSGSoundCafe: @"Cafe",
            kSGSoundTrain: @"Train",
            kSGSoundSoftNoise: @"Soft noise",
            kSGSoundBrownNoise: @"Brown noise",
            kSGSoundCrickets: @"Night crickets",
            kSGSoundCampfire: @"Campfire crackle",
            kSGSoundBus: @"Bus",
            kSGSoundRainCars: @"Rain cars",
            kSGSoundBirds: @"Birds",
            kSGSoundHighway: @"Highway traffic",
            kSGSoundSubway: @"Subway rumble",
            kSGSoundKeyboard: @"Mechanical keys",
            kSGSoundFan: @"Box fan",
            kSGSoundChimes: @"Wind chimes"
        };
    });
    return map[key] ?: key;
}

+ (NSDictionary<NSString *, NSNumber *> *)zeroLevelsDictionary {
    NSMutableDictionary<NSString *, NSNumber *> *dict = [NSMutableDictionary dictionary];
    for (NSString *key in [self allSoundKeys]) {
        dict[key] = @0.0f;
    }
    return [dict copy];
}

+ (NSDictionary<NSString *, NSNumber *> *)levelsWithOverrides:(NSDictionary<NSString *, NSNumber *> *)overrides {
    NSMutableDictionary<NSString *, NSNumber *> *dict = [[self zeroLevelsDictionary] mutableCopy];
    [overrides enumerateKeysAndObjectsUsingBlock:^(NSString * _Nonnull key, NSNumber * _Nonnull obj, BOOL * _Nonnull stop) {
        #pragma unused(stop)
        if ([dict objectForKey:key]) {
            dict[key] = @(MAX(0.0f, MIN(1.0f, obj.floatValue)));
        }
    }];
    return [dict copy];
}

+ (NSArray<SGAmbientScenePreset *> *)scenePresets {
    static NSArray<SGAmbientScenePreset *> *scenes = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SGAmbientScenePreset *rainy = [SGAmbientScenePreset new];
        rainy.identifier = @"rainy_night";
        rainy.title = @"Rainy night";
        rainy.subtitle = @"Rain on the window, thunder far away";
        rainy.symbolName = @"cloud.moon.rain.fill";
        rainy.soundLevels = [self levelsWithOverrides:@{
            kSGSoundRain: @1.0f,
            kSGSoundThunder: @1.0f,
            kSGSoundWind: @1.0f,
            kSGSoundForest: @1.0f,
            kSGSoundOcean: @0.05f,
            kSGSoundSoftNoise: @1.0f,
            kSGSoundBrownNoise: @0.25f
        }];

        SGAmbientScenePreset *fireplace = [SGAmbientScenePreset new];
        fireplace.identifier = @"fireplace";
        fireplace.title = @"Fireplace";
        fireplace.subtitle = @"Warm hearth crackle and gentle room glow";
        fireplace.symbolName = @"flame.fill";
        fireplace.soundLevels = [self levelsWithOverrides:@{
            kSGSoundFireplace: @0.85f,
            kSGSoundWind: @0.20f,
            kSGSoundCafe: @0.10f,
            kSGSoundSoftNoise: @0.30f,
            kSGSoundBrownNoise: @0.40f,
            kSGSoundCampfire: @0.75f
        }];

        SGAmbientScenePreset *forest = [SGAmbientScenePreset new];
        forest.identifier = @"forest";
        forest.title = @"Forest";
        forest.subtitle = @"Breeze through pines, birds and dusk insects";
        forest.symbolName = @"tree.fill";
        forest.soundLevels = [self levelsWithOverrides:@{
            kSGSoundWind: @0.45f,
            kSGSoundForest: @0.85f,
            kSGSoundBirds: @0.80f,
            kSGSoundSoftNoise: @0.25f,
            kSGSoundBrownNoise: @0.15f,
            kSGSoundCrickets: @0.55f
        }];

        SGAmbientScenePreset *ocean = [SGAmbientScenePreset new];
        ocean.identifier = @"ocean_tide";
        ocean.title = @"Ocean tide";
        ocean.subtitle = @"Rolling waves and deep coastal surf";
        ocean.symbolName = @"water.waves";
        ocean.soundLevels = [self levelsWithOverrides:@{
            kSGSoundWind: @0.40f,
            kSGSoundOcean: @0.90f,
            kSGSoundSoftNoise: @0.20f,
            kSGSoundBrownNoise: @0.35f
        }];

        SGAmbientScenePreset *cafe = [SGAmbientScenePreset new];
        cafe.identifier = @"cozy_cafe";
        cafe.title = @"Cozy cafe";
        cafe.subtitle = @"Soft room murmur, rain outside and warmth";
        cafe.symbolName = @"cup.and.saucer.fill";
        cafe.soundLevels = [self levelsWithOverrides:@{
            kSGSoundRain: @0.30f,
            kSGSoundCafe: @0.80f,
            kSGSoundSoftNoise: @0.35f,
            kSGSoundBrownNoise: @0.10f
        }];

        SGAmbientScenePreset *nightTrain = [SGAmbientScenePreset new];
        nightTrain.identifier = @"night_train";
        nightTrain.title = @"Night train";
        nightTrain.subtitle = @"Steady rail rhythm and distant night air";
        nightTrain.symbolName = @"tram.fill";
        nightTrain.soundLevels = [self levelsWithOverrides:@{
            kSGSoundRain: @0.20f,
            kSGSoundWind: @0.25f,
            kSGSoundTrain: @0.85f,
            kSGSoundSoftNoise: @0.25f,
            kSGSoundBrownNoise: @0.30f
        }];

        SGAmbientScenePreset *busRide = [SGAmbientScenePreset new];
        busRide.identifier = @"bus_ride";
        busRide.title = @"Bus ride";
        busRide.subtitle = @"Low engine hum, cabin vibration and road roll";
        busRide.symbolName = @"bus.fill";
        busRide.soundLevels = [self levelsWithOverrides:@{
            kSGSoundBus: @0.90f,
            kSGSoundBrownNoise: @0.35f,
            kSGSoundSoftNoise: @0.20f,
            kSGSoundWind: @0.15f
        }];

        SGAmbientScenePreset *rainCars = [SGAmbientScenePreset new];
        rainCars.identifier = @"rain_cars";
        rainCars.title = @"Rain cars";
        rainCars.subtitle = @"Wet asphalt spray and cars passing in rain";
        rainCars.symbolName = @"car.fill";
        rainCars.soundLevels = [self levelsWithOverrides:@{
            kSGSoundRain: @0.75f,
            kSGSoundRainCars: @0.95f,
            kSGSoundWind: @0.20f,
            kSGSoundBrownNoise: @0.25f
        }];

        SGAmbientScenePreset *morningBirds = [SGAmbientScenePreset new];
        morningBirds.identifier = @"morning_birds";
        morningBirds.title = @"Morning birds";
        morningBirds.subtitle = @"Bright dawn chirps, soft breeze and chimes";
        morningBirds.symbolName = @"bird.fill";
        morningBirds.soundLevels = [self levelsWithOverrides:@{
            kSGSoundBirds: @0.95f,
            kSGSoundForest: @0.45f,
            kSGSoundWind: @0.25f,
            kSGSoundChimes: @0.35f
        }];

        SGAmbientScenePreset *lateNightDrive = [SGAmbientScenePreset new];
        lateNightDrive.identifier = @"late_night_drive";
        lateNightDrive.title = @"Night drive";
        lateNightDrive.subtitle = @"Distant highway wash, brown noise and cool air";
        lateNightDrive.symbolName = @"road.lanes";
        lateNightDrive.soundLevels = [self levelsWithOverrides:@{
            kSGSoundHighway: @0.75f,
            kSGSoundBrownNoise: @0.45f,
            kSGSoundWind: @0.25f
        }];

        scenes = @[rainy, fireplace, forest, ocean, cafe, nightTrain, busRide, rainCars, morningBirds, lateNightDrive];
    });
    return scenes;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _engine = [[AVAudioEngine alloc] init];
        _levels = [NSMutableDictionary dictionary];
        _rngState = 0x13579BDFu;
        _masterVolume = 1.0f;
        _activeSceneID = @"rainy_night";
        _showSwitchInPlayer = YES;
        _showHomeCard = NO;
        _lowerDuringLoudMusic = NO;
        _pauseForPodcasts = YES;
        _sleepTimerFade = NO;
        [self refreshFromDefaults];
        [self buildAudioGraphIfNeeded];
    }
    return self;
}

- (float)nextWhiteSample {
    uint32_t x = self.rngState;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    self.rngState = x;
    return ((float)(x & 0x00FFFFFFu) / 8388607.5f) - 1.0f;
}

- (void)refreshFromDefaults {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *savedScene = [defaults stringForKey:kSGAmbientSceneIDKey];
    if (savedScene.length > 0) {
        _activeSceneID = savedScene;
    }
    if ([defaults objectForKey:kSGAmbientMasterVolKey] != nil) {
        _masterVolume = MAX(0.0f, MIN(1.0f, [defaults floatForKey:kSGAmbientMasterVolKey]));
    } else {
        _masterVolume = 1.0f;
    }
    _sleepTimerMinutes = [defaults integerForKey:kSGAmbientSleepTimerKey];

    NSDictionary *savedLevels = [defaults dictionaryForKey:kSGAmbientLevelsDictKey];
    SGAmbientScenePreset *defaultPreset = [[self class] scenePresets].firstObject;
    [self.levels removeAllObjects];
    for (NSString *key in [[self class] allSoundKeys]) {
        NSNumber *raw = [savedLevels isKindOfClass:[NSDictionary class]] ? savedLevels[key] : nil;
        if ([raw isKindOfClass:[NSNumber class]]) {
            [self.levels setObject:@(MAX(0.0f, MIN(1.0f, raw.floatValue))) forKey:key];
        } else {
            NSNumber *fallback = defaultPreset.soundLevels[key] ?: @0.0f;
            [self.levels setObject:fallback forKey:key];
        }
    }

    if ([defaults objectForKey:kSGAmbientOptPlayerSwitchKey] != nil) {
        _showSwitchInPlayer = [defaults boolForKey:kSGAmbientOptPlayerSwitchKey];
    }
    if ([defaults objectForKey:kSGAmbientOptHomeCardKey] != nil) {
        _showHomeCard = [defaults boolForKey:kSGAmbientOptHomeCardKey];
    }
    if ([defaults objectForKey:kSGAmbientOptLowerMusicKey] != nil) {
        _lowerDuringLoudMusic = [defaults boolForKey:kSGAmbientOptLowerMusicKey];
    }
    if ([defaults objectForKey:kSGAmbientOptPausePodcastsKey] != nil) {
        _pauseForPodcasts = [defaults boolForKey:kSGAmbientOptPausePodcastsKey];
    }
    if ([defaults objectForKey:kSGAmbientOptSleepFadeKey] != nil) {
        _sleepTimerFade = [defaults boolForKey:kSGAmbientOptSleepFadeKey];
    }
}

- (void)persistState {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:self.playing forKey:kSGAmbientPlayingKey];
    [defaults setObject:self.activeSceneID forKey:kSGAmbientSceneIDKey];
    [defaults setFloat:self.masterVolume forKey:kSGAmbientMasterVolKey];
    [defaults setInteger:self.sleepTimerMinutes forKey:kSGAmbientSleepTimerKey];
    [defaults setObject:[self.levels copy] forKey:kSGAmbientLevelsDictKey];
    [defaults setBool:self.showSwitchInPlayer forKey:kSGAmbientOptPlayerSwitchKey];
    [defaults setBool:self.showHomeCard forKey:kSGAmbientOptHomeCardKey];
    [defaults setBool:self.lowerDuringLoudMusic forKey:kSGAmbientOptLowerMusicKey];
    [defaults setBool:self.pauseForPodcasts forKey:kSGAmbientOptPausePodcastsKey];
    [defaults setBool:self.sleepTimerFade forKey:kSGAmbientOptSleepFadeKey];
}

- (float)levelForSoundKey:(NSString *)key {
    NSNumber *val = self.levels[key];
    return val ? MAX(0.0f, MIN(1.0f, val.floatValue)) : 0.0f;
}

- (void)setLevel:(float)level forSoundKey:(NSString *)key {
    if (key.length == 0) return;
    [self.levels setObject:@(MAX(0.0f, MIN(1.0f, level))) forKey:key];
    [self persistState];
}

- (void)applyScenePreset:(SGAmbientScenePreset *)preset autoPlay:(BOOL)autoPlay {
    if (!preset) return;
    self.activeSceneID = preset.identifier;
    for (NSString *key in [[self class] allSoundKeys]) {
        NSNumber *num = preset.soundLevels[key] ?: @0.0f;
        [self.levels setObject:@(MAX(0.0f, MIN(1.0f, num.floatValue))) forKey:key];
    }
    [self persistState];
    if (autoPlay) {
        [self startPlayback];
    }
}

- (void)setSleepTimerMinutes:(NSInteger)sleepTimerMinutes {
    _sleepTimerMinutes = MAX(0, sleepTimerMinutes);
    [[NSUserDefaults standardUserDefaults] setInteger:_sleepTimerMinutes forKey:kSGAmbientSleepTimerKey];
    [self rescheduleSleepTimer];
}

- (void)rescheduleSleepTimer {
    [self.sleepTimer invalidate];
    self.sleepTimer = nil;
    self.sleepRemainingSeconds = 0.0;
    if (!self.playing || self.sleepTimerMinutes <= 0) return;
    self.sleepRemainingSeconds = (NSTimeInterval)self.sleepTimerMinutes * 60.0;
    __weak typeof(self) weakSelf = self;
    self.sleepTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer * _Nonnull timer) {
        #pragma unused(timer)
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.sleepRemainingSeconds -= 1.0;
        if (strongSelf.sleepRemainingSeconds <= 0.0) {
            [strongSelf stopPlayback];
        }
    }];
}

- (void)buildAudioGraphIfNeeded {
    if (self.sourceNode) return;
    AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:44100.0 channels:2];
    __weak typeof(self) weakSelf = self;
    AVAudioSourceNode *node = [[AVAudioSourceNode alloc] initWithFormat:format renderBlock:^OSStatus(BOOL * _Nonnull isSilence, const AudioTimeStamp * _Nonnull timestamp, AVAudioFrameCount frameCount, AudioBufferList * _Nonnull outputData) {
        #pragma unused(timestamp)
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s.playing || s.masterVolume <= 0.001f) {
            *isSilence = YES;
            for (UInt32 b = 0; b < outputData->mNumberBuffers; b++) {
                memset(outputData->mBuffers[b].mData, 0, outputData->mBuffers[b].mDataByteSize);
            }
            return noErr;
        }

        double sr = format.sampleRate;
        float lvlRain = [s levelForSoundKey:kSGSoundRain];
        float lvlThunder = [s levelForSoundKey:kSGSoundThunder];
        float lvlFire = [s levelForSoundKey:kSGSoundFireplace];
        float lvlWind = [s levelForSoundKey:kSGSoundWind];
        float lvlForest = [s levelForSoundKey:kSGSoundForest];
        float lvlOcean = [s levelForSoundKey:kSGSoundOcean];
        float lvlCafe = [s levelForSoundKey:kSGSoundCafe];
        float lvlTrain = [s levelForSoundKey:kSGSoundTrain];
        float lvlSoft = [s levelForSoundKey:kSGSoundSoftNoise];
        float lvlBrown = [s levelForSoundKey:kSGSoundBrownNoise];
        float lvlCrickets = [s levelForSoundKey:kSGSoundCrickets];
        float lvlCampfire = [s levelForSoundKey:kSGSoundCampfire];
        float lvlBus = [s levelForSoundKey:kSGSoundBus];
        float lvlRainCars = [s levelForSoundKey:kSGSoundRainCars];
        float lvlBirds = [s levelForSoundKey:kSGSoundBirds];
        float lvlHighway = [s levelForSoundKey:kSGSoundHighway];
        float lvlSubway = [s levelForSoundKey:kSGSoundSubway];
        float lvlKeyboard = [s levelForSoundKey:kSGSoundKeyboard];
        float lvlFan = [s levelForSoundKey:kSGSoundFan];
        float lvlChimes = [s levelForSoundKey:kSGSoundChimes];

        float fadeScale = 1.0f;
        if (s.sleepTimerFade && s.sleepTimerMinutes > 0 && s.sleepRemainingSeconds > 0.0 && s.sleepRemainingSeconds < 20.0) {
            fadeScale = MAX(0.0f, (float)(s.sleepRemainingSeconds / 20.0));
        }
        float gain = s.masterVolume * fadeScale * 0.22f;

        float *outL = (outputData->mNumberBuffers > 0) ? (float *)outputData->mBuffers[0].mData : NULL;
        float *outR = (outputData->mNumberBuffers > 1) ? (float *)outputData->mBuffers[1].mData : outL;

        for (AVAudioFrameCount i = 0; i < frameCount; i++) {
            double t = s.sampleCounter / sr;
            s.sampleCounter += 1.0;

            float wL = [s nextWhiteSample];
            float wR = [s nextWhiteSample];

            s.lpRainL = 0.86f * s.lpRainL + 0.14f * wL;
            s.lpRainR = 0.86f * s.lpRainR + 0.14f * wR;
            float rainL = s.lpRainL * lvlRain;
            float rainR = s.lpRainR * lvlRain;

            if (s.thunderCooldown <= 0.0 && lvlThunder > 0.01f) {
                float rTrigger = fabsf([s nextWhiteSample]);
                if (rTrigger > 0.9994f) {
                    s.thunderEnv = 0.85f * lvlThunder;
                    s.thunderCooldown = 5.5 + (double)(rTrigger * 6.0f);
                }
            } else {
                s.thunderCooldown -= (1.0 / sr);
            }
            s.thunderEnv *= 0.99982f;
            float rumble = (float)(sin(2.0 * M_PI * 46.0 * t) * 0.6 + sin(2.0 * M_PI * 73.0 * t) * 0.4);
            float thunderSample = rumble * s.thunderEnv;

            float pop = (fabsf([s nextWhiteSample]) > 0.9975f) ? ([s nextWhiteSample] * 0.65f) : 0.0f;
            float warmth = (float)(sin(2.0 * M_PI * 62.0 * t) * 0.08);
            float fireL = (pop + warmth + wL * 0.05f) * lvlFire;
            float fireR = (pop * 0.8f + warmth + wR * 0.05f) * lvlFire;

            float campPop = (fabsf([s nextWhiteSample]) > 0.9965f) ? ([s nextWhiteSample] * 0.80f) : 0.0f;
            float campL = (campPop + wL * 0.06f) * lvlCampfire;
            float campR = (campPop * 0.9f + wR * 0.06f) * lvlCampfire;

            float windLfo = 0.5f + 0.5f * (float)sin(2.0 * M_PI * 0.11 * t);
            s.lpWindL = 0.96f * s.lpWindL + 0.04f * wL;
            s.lpWindR = 0.96f * s.lpWindR + 0.04f * wR;
            float windL = s.lpWindL * (0.4f + 0.6f * windLfo) * lvlWind;
            float windR = s.lpWindR * (0.4f + 0.6f * windLfo) * lvlWind;

            float birdMod = powf(MAX(0.0f, (float)sin(2.0 * M_PI * 0.37 * t)), 8.0f);
            float chirp = (float)(sin(2.0 * M_PI * (2400.0 + 600.0 * sin(2.0 * M_PI * 7.0 * t)) * t)) * birdMod * 0.14f;
            float forestL = (chirp + s.lpRainL * 0.25f) * lvlForest;
            float forestR = (chirp * 0.7f + s.lpRainR * 0.25f) * lvlForest;

            float waveSwash = 0.5f + 0.5f * (float)sin(2.0 * M_PI * 0.14 * t);
            s.lpOceanL = 0.95f * s.lpOceanL + 0.05f * wL;
            s.lpOceanR = 0.95f * s.lpOceanR + 0.05f * wR;
            float oceanL = s.lpOceanL * (0.25f + 0.75f * waveSwash) * lvlOcean;
            float oceanR = s.lpOceanR * (0.25f + 0.75f * waveSwash) * lvlOcean;

            s.lpCafeL = 0.92f * s.lpCafeL + 0.08f * wL;
            s.lpCafeR = 0.92f * s.lpCafeR + 0.08f * wR;
            float cafeL = s.lpCafeL * 0.55f * lvlCafe;
            float cafeR = s.lpCafeR * 0.55f * lvlCafe;

            float clackPulse = powf(MAX(0.0f, (float)sin(2.0 * M_PI * 1.9 * t)), 12.0f);
            s.lpTrainL = 0.94f * s.lpTrainL + 0.06f * wL;
            s.lpTrainR = 0.94f * s.lpTrainR + 0.06f * wR;
            float trainL = (s.lpTrainL * 0.45f + clackPulse * 0.22f * wL) * lvlTrain;
            float trainR = (s.lpTrainR * 0.45f + clackPulse * 0.22f * wR) * lvlTrain;

            s.lpSoftL = 0.80f * s.lpSoftL + 0.20f * wL;
            s.lpSoftR = 0.80f * s.lpSoftR + 0.20f * wR;
            float softL = s.lpSoftL * 0.45f * lvlSoft;
            float softR = s.lpSoftR * 0.45f * lvlSoft;

            s.lpBrownL = 0.985f * s.lpBrownL + 0.015f * wL;
            s.lpBrownR = 0.985f * s.lpBrownR + 0.015f * wR;
            float brownL = s.lpBrownL * 1.6f * lvlBrown;
            float brownR = s.lpBrownR * 1.6f * lvlBrown;

            float cricketGate = powf(MAX(0.0f, (float)sin(2.0 * M_PI * 3.2 * t)), 10.0f);
            float cricketTone = (float)sin(2.0 * M_PI * 4150.0 * t) * cricketGate * 0.08f * lvlCrickets;

            float busIdle = (float)(sin(2.0 * M_PI * 58.0 * t) * 0.55 + sin(2.0 * M_PI * 116.0 * t) * 0.22);
            float busVib = 0.75f + 0.25f * (float)sin(2.0 * M_PI * 0.65 * t);
            s.lpBusL = 0.975f * s.lpBusL + 0.025f * wL;
            s.lpBusR = 0.975f * s.lpBusR + 0.025f * wR;
            float busL = (busIdle * 0.32f * busVib + s.lpBusL * 0.55f) * lvlBus;
            float busR = (busIdle * 0.30f * busVib + s.lpBusR * 0.55f) * lvlBus;

            float carPassPhase = 0.5f + 0.5f * (float)sin(2.0 * M_PI * 0.23 * t);
            float carPassEnv = powf(carPassPhase, 6.0f);
            float panR = 0.5f + 0.5f * (float)sin(2.0 * M_PI * 0.23 * t);
            float panL = 1.0f - panR;
            s.lpRainCarsL = 0.83f * s.lpRainCarsL + 0.17f * wL;
            s.lpRainCarsR = 0.83f * s.lpRainCarsR + 0.17f * wR;
            float splashL = s.lpRainCarsL * (0.25f + 0.95f * carPassEnv) * (0.45f + 0.55f * panL);
            float splashR = s.lpRainCarsR * (0.25f + 0.95f * carPassEnv) * (0.45f + 0.55f * panR);
            float rainCarsL = (splashL + s.lpRainL * 0.35f) * lvlRainCars;
            float rainCarsR = (splashR + s.lpRainR * 0.35f) * lvlRainCars;

            float birdPhraseA = powf(MAX(0.0f, (float)sin(2.0 * M_PI * 0.42 * t)), 14.0f);
            float birdPhraseB = powf(MAX(0.0f, (float)sin(2.0 * M_PI * 0.61 * t + 1.1)), 16.0f);
            double pitchA = 2650.0 + 750.0 * sin(2.0 * M_PI * 9.5 * t);
            double pitchB = 3150.0 + 520.0 * cos(2.0 * M_PI * 12.0 * t);
            float noteA = (float)sin(2.0 * M_PI * pitchA * t) * birdPhraseA * 0.14f;
            float noteB = (float)sin(2.0 * M_PI * pitchB * t) * birdPhraseB * 0.11f;
            float birdsL = (noteA * 0.9f + noteB * 0.5f) * lvlBirds;
            float birdsR = (noteA * 0.5f + noteB * 0.9f) * lvlBirds;

            float hwyWave = 0.82f + 0.18f * (float)sin(2.0 * M_PI * 0.17 * t);
            s.lpHighwayL = 0.91f * s.lpHighwayL + 0.09f * wL;
            s.lpHighwayR = 0.91f * s.lpHighwayR + 0.09f * wR;
            float hwyL = s.lpHighwayL * 0.72f * hwyWave * lvlHighway;
            float hwyR = s.lpHighwayR * 0.72f * hwyWave * lvlHighway;

            float subRumble = (float)(sin(2.0 * M_PI * 41.0 * t) * 0.5 + sin(2.0 * M_PI * 67.0 * t) * 0.3);
            s.lpSubwayL = 0.98f * s.lpSubwayL + 0.02f * wL;
            s.lpSubwayR = 0.98f * s.lpSubwayR + 0.02f * wR;
            float subL = (subRumble * 0.25f + s.lpSubwayL * 0.95f) * lvlSubway;
            float subR = (subRumble * 0.25f + s.lpSubwayR * 0.95f) * lvlSubway;

            float keyPulse = powf(MAX(0.0f, (float)sin(2.0 * M_PI * 5.5 * t)), 36.0f);
            float keyClick = ((float)sin(2.0 * M_PI * 1850.0 * t) * 0.6f + wL * 0.4f) * keyPulse * 0.22f * lvlKeyboard;

            float fanBlade = (float)sin(2.0 * M_PI * 84.0 * t) * 0.12f;
            s.lpFanL = 0.89f * s.lpFanL + 0.11f * wL;
            s.lpFanR = 0.89f * s.lpFanR + 0.11f * wR;
            float fanL = (s.lpFanL * 0.65f + fanBlade) * lvlFan;
            float fanR = (s.lpFanR * 0.65f + fanBlade) * lvlFan;

            float chimeEnv = powf(MAX(0.0f, (float)sin(2.0 * M_PI * 0.29 * t)), 18.0f);
            float chimeTone = (float)(sin(2.0 * M_PI * 1567.98 * t) * 0.55 + sin(2.0 * M_PI * 2093.0 * t) * 0.45) * chimeEnv * 0.12f * lvlChimes;

            float mixL = (rainL + thunderSample + fireL + campL + windL + forestL + oceanL + cafeL + trainL + softL + brownL + cricketTone + busL + rainCarsL + birdsL + hwyL + subL + keyClick + fanL + chimeTone) * gain;
            float mixR = (rainR + thunderSample + fireR + campR + windR + forestR + oceanR + cafeR + trainR + softR + brownR + cricketTone + busR + rainCarsR + birdsR + hwyR + subR + keyClick + fanR + chimeTone) * gain;

            if (outL) outL[i] = MAX(-0.95f, MIN(0.95f, mixL));
            if (outR) outR[i] = MAX(-0.95f, MIN(0.95f, mixR));
        }

        return noErr;
    }];

    self.sourceNode = node;
    [self.engine attachNode:node];
    [self.engine connect:node to:self.engine.mainMixerNode format:format];
}

- (void)startPlayback {
    [self buildAudioGraphIfNeeded];
    NSError *err = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionMixWithOthers error:&err];
    [session setActive:YES error:&err];
    if (!self.engine.isRunning) {
        [self.engine startAndReturnError:&err];
    }
    self.playing = YES;
    [self persistState];
    [self rescheduleSleepTimer];
}

- (void)stopPlayback {
    self.playing = NO;
    [self.sleepTimer invalidate];
    self.sleepTimer = nil;
    self.sleepRemainingSeconds = 0.0;
    [self persistState];
    if (self.engine.isRunning) {
        [self.engine pause];
    }
}

- (void)togglePlayPause {
    if (self.playing) {
        [self stopPlayback];
    } else {
        [self startPlayback];
    }
}

@end

// MARK: - Ambient Page ViewController

typedef NS_ENUM(NSInteger, SGAmbientSection) {
    SGAmbientSectionHeaderAndPresets = 0,
    SGAmbientSectionMaster = 1,
    SGAmbientSectionSounds = 2,
    SGAmbientSectionOptions = 3
};

@interface SGAmbientPageViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<SGAmbientScenePreset *> *scenes;
@property (nonatomic, strong) NSArray<NSString *> *soundKeys;
@property (nonatomic, strong) UISlider *masterSlider;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UISlider *> *soundSliders;
@property (nonatomic, strong, nullable) NSTimer *waveTimer;
@property (nonatomic, strong) NSMutableArray<UIView *> *waveBars;
@end

@implementation SGAmbientPageViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Ambient";
    self.view.backgroundColor = [UIColor blackColor];
    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }

    self.scenes = [SGAmbientAudioEngine scenePresets];
    self.soundKeys = [SGAmbientAudioEngine allSoundKeys];
    self.soundSliders = [NSMutableDictionary dictionary];
    self.waveBars = [NSMutableArray array];

    UIBarButtonItem *shuffleItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"shuffle"]
                                                                    style:UIBarButtonItemStylePlain
                                                                   target:self
                                                                   action:@selector(shufflePresetTapped)];
    shuffleItem.tintColor = [UIColor colorWithRed:0.12 green:0.84 blue:0.38 alpha:1.0];
    self.navigationItem.rightBarButtonItem = shuffleItem;

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundColor = [UIColor blackColor];
    self.tableView.separatorColor = [UIColor colorWithWhite:0.16 alpha:1.0];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[SGAmbientAudioEngine sharedEngine] refreshFromDefaults];
    [self.tableView reloadData];
    [self startWaveAnimationIfNeeded];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.waveTimer invalidate];
    self.waveTimer = nil;
}

- (void)startWaveAnimationIfNeeded {
    [self.waveTimer invalidate];
    self.waveTimer = nil;
    __weak typeof(self) weakSelf = self;
    self.waveTimer = [NSTimer scheduledTimerWithTimeInterval:0.14 repeats:YES block:^(NSTimer * _Nonnull timer) {
        #pragma unused(timer)
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.waveBars.count == 0) return;
        BOOL playing = [SGAmbientAudioEngine sharedEngine].isPlaying;
        [UIView animateWithDuration:0.13 animations:^{
            for (NSUInteger i = 0; i < strongSelf.waveBars.count; i++) {
                UIView *bar = strongSelf.waveBars[i];
                CGFloat h = playing ? (6.0 + (CGFloat)(arc4random_uniform(22))) : 6.0;
                CGRect f = bar.frame;
                f.origin.y = 32.0 - h;
                f.size.height = h;
                bar.frame = f;
                bar.alpha = playing ? 0.95 : 0.30;
            }
        }];
    }];
}

- (void)shufflePresetTapped {
    if (self.scenes.count == 0) return;
    NSUInteger idx = arc4random_uniform((uint32_t)self.scenes.count);
    SGAmbientScenePreset *preset = self.scenes[idx];
    [[SGAmbientAudioEngine sharedEngine] applyScenePreset:preset autoPlay:YES];
    [self.tableView reloadData];
    [self startWaveAnimationIfNeeded];
}

- (SGAmbientScenePreset *)currentScene {
    NSString *activeID = [SGAmbientAudioEngine sharedEngine].activeSceneID;
    for (SGAmbientScenePreset *p in self.scenes) {
        if ([p.identifier isEqualToString:activeID]) {
            return p;
        }
    }
    return self.scenes.firstObject;
}

- (NSInteger)activeSoundCount {
    SGAmbientAudioEngine *engine = [SGAmbientAudioEngine sharedEngine];
    NSInteger count = 0;
    for (NSString *key in self.soundKeys) {
        if ([engine levelForSoundKey:key] > 0.01f) {
            count++;
        }
    }
    return count;
}

- (NSArray<UIColor *> *)gradientColorsForSceneID:(NSString *)sceneID {
    if ([sceneID isEqualToString:@"fireplace"]) {
        return @[[UIColor colorWithRed:0.34 green:0.11 blue:0.06 alpha:1.0],
                 [UIColor colorWithRed:0.11 green:0.05 blue:0.05 alpha:1.0]];
    }
    if ([sceneID isEqualToString:@"forest"] || [sceneID isEqualToString:@"morning_birds"]) {
        return @[[UIColor colorWithRed:0.06 green:0.24 blue:0.15 alpha:1.0],
                 [UIColor colorWithRed:0.04 green:0.09 blue:0.08 alpha:1.0]];
    }
    if ([sceneID isEqualToString:@"ocean_tide"]) {
        return @[[UIColor colorWithRed:0.05 green:0.20 blue:0.28 alpha:1.0],
                 [UIColor colorWithRed:0.04 green:0.08 blue:0.14 alpha:1.0]];
    }
    if ([sceneID isEqualToString:@"bus_ride"] || [sceneID isEqualToString:@"late_night_drive"] || [sceneID isEqualToString:@"rain_cars"]) {
        return @[[UIColor colorWithRed:0.16 green:0.12 blue:0.28 alpha:1.0],
                 [UIColor colorWithRed:0.06 green:0.06 blue:0.11 alpha:1.0]];
    }
    return @[[UIColor colorWithRed:0.08 green:0.17 blue:0.30 alpha:1.0],
             [UIColor colorWithRed:0.05 green:0.08 blue:0.14 alpha:1.0]];
}

- (void)heroPlayTapped:(UIButton *)sender {
    #pragma unused(sender)
    [[SGAmbientAudioEngine sharedEngine] togglePlayPause];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:SGAmbientSectionHeaderAndPresets] withRowAnimation:UITableViewRowAnimationNone];
    [self startWaveAnimationIfNeeded];
}

- (void)pillTapped:(UIButton *)sender {
    NSUInteger idx = (NSUInteger)sender.tag;
    if (idx >= self.scenes.count) return;
    SGAmbientScenePreset *preset = self.scenes[idx];
    [[SGAmbientAudioEngine sharedEngine] applyScenePreset:preset autoPlay:YES];
    [self.tableView reloadData];
    [self startWaveAnimationIfNeeded];
}

- (void)masterSliderChanged:(UISlider *)sender {
    float v = MAX(0.0f, MIN(1.0f, sender.value));
    [SGAmbientAudioEngine sharedEngine].masterVolume = v;
    NSIndexPath *ip = [NSIndexPath indexPathForRow:0 inSection:SGAmbientSectionMaster];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
    UILabel *pct = [cell.contentView viewWithTag:901];
    pct.text = [NSString stringWithFormat:@"%d%%", (int)roundf(v * 100.0f)];
}

- (void)soundSliderChanged:(UISlider *)sender {
    NSUInteger idx = (NSUInteger)sender.tag;
    if (idx >= self.soundKeys.count) return;
    NSString *key = self.soundKeys[idx];
    float v = MAX(0.0f, MIN(1.0f, sender.value));
    [[SGAmbientAudioEngine sharedEngine] setLevel:v forSoundKey:key];
    NSIndexPath *ip = [NSIndexPath indexPathForRow:(NSInteger)idx inSection:SGAmbientSectionSounds];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
    UILabel *pct = [cell.contentView viewWithTag:902];
    pct.text = [NSString stringWithFormat:@"%d%%", (int)roundf(v * 100.0f)];
    pct.textColor = (v > 0.01f) ? [UIColor colorWithRed:0.12 green:0.84 blue:0.38 alpha:1.0] : [UIColor colorWithWhite:0.45 alpha:1.0];
}

- (void)optionSwitchChanged:(UISwitch *)sender {
    SGAmbientAudioEngine *engine = [SGAmbientAudioEngine sharedEngine];
    switch (sender.tag) {
        case 0: engine.showSwitchInPlayer = sender.isOn; break;
        case 1: engine.showHomeCard = sender.isOn; break;
        case 2: engine.lowerDuringLoudMusic = sender.isOn; break;
        case 3: engine.pauseForPodcasts = sender.isOn; break;
        case 4: engine.sleepTimerFade = sender.isOn; break;
        default: break;
    }
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setBool:engine.showSwitchInPlayer forKey:kSGAmbientOptPlayerSwitchKey];
    [d setBool:engine.showHomeCard forKey:kSGAmbientOptHomeCardKey];
    [d setBool:engine.lowerDuringLoudMusic forKey:kSGAmbientOptLowerMusicKey];
    [d setBool:engine.pauseForPodcasts forKey:kSGAmbientOptPausePodcastsKey];
    [d setBool:engine.sleepTimerFade forKey:kSGAmbientOptSleepFadeKey];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    #pragma unused(tableView)
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    #pragma unused(tableView)
    switch (section) {
        case SGAmbientSectionMaster: return @"MASTER";
        case SGAmbientSectionSounds: return @"SOUNDS";
        case SGAmbientSectionOptions: return @"OPTIONS";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    #pragma unused(tableView)
    if (section == SGAmbientSectionOptions) {
        return @"Ambient mixes rain, fire, the sea, bus rides, passing cars and more into what you hear, beside your music or instead of it, from the player, a card on Home, or right here.";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    #pragma unused(tableView)
    switch (section) {
        case SGAmbientSectionHeaderAndPresets: return 2;
        case SGAmbientSectionMaster: return 2;
        case SGAmbientSectionSounds: return (NSInteger)self.soundKeys.count;
        case SGAmbientSectionOptions: return 5;
        default: return 0;
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    #pragma unused(tableView)
    if (indexPath.section == SGAmbientSectionHeaderAndPresets && indexPath.row == 0) {
        return 132.0;
    }
    if (indexPath.section == SGAmbientSectionHeaderAndPresets && indexPath.row == 1) {
        return 52.0;
    }
    if (indexPath.section == SGAmbientSectionSounds || (indexPath.section == SGAmbientSectionMaster && indexPath.row == 0)) {
        return 74.0;
    }
    if (indexPath.section == SGAmbientSectionOptions) {
        return 60.0;
    }
    return 50.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SGAmbientAudioEngine *engine = [SGAmbientAudioEngine sharedEngine];
    UIColor *greenAccent = [UIColor colorWithRed:0.12 green:0.84 blue:0.38 alpha:1.0];
    CGFloat rowW = CGRectGetWidth(tableView.bounds) - 32.0;

    if (indexPath.section == SGAmbientSectionHeaderAndPresets && indexPath.row == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SGAmbientHeroCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"SGAmbientHeroCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundColor = [UIColor clearColor];
        }
        for (UIView *sub in [cell.contentView.subviews copy]) {
            [sub removeFromSuperview];
        }
        [self.waveBars removeAllObjects];

        SGAmbientScenePreset *scene = [self currentScene];
        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 2, rowW, 126.0)];
        card.layer.cornerRadius = 22.0;
        card.clipsToBounds = YES;
        card.layer.borderWidth = 1.0;
        card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;

        CAGradientLayer *grad = [CAGradientLayer layer];
        grad.frame = card.bounds;
        NSArray<UIColor *> *cols = [self gradientColorsForSceneID:scene.identifier];
        grad.colors = @[(id)cols.firstObject.CGColor, (id)cols.lastObject.CGColor];
        grad.startPoint = CGPointMake(0.0, 0.0);
        grad.endPoint = CGPointMake(1.0, 1.0);
        [card.layer insertSublayer:grad atIndex:0];

        UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(16, 16, 48, 48)];
        badge.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
        badge.layer.cornerRadius = 16.0;
        UIImageView *iconView = [[UIImageView alloc] initWithFrame:CGRectMake(10, 10, 28, 28)];
        if (@available(iOS 13.0, *)) {
            iconView.image = [UIImage systemImageNamed:scene.symbolName];
        }
        iconView.tintColor = [UIColor whiteColor];
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        [badge addSubview:iconView];
        [card addSubview:badge];

        UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(76, 14, rowW - 148, 28)];
        titleLbl.text = scene.title;
        titleLbl.textColor = [UIColor whiteColor];
        titleLbl.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightHeavy];
        [card addSubview:titleLbl];

        UILabel *subLbl = [[UILabel alloc] initWithFrame:CGRectMake(76, 42, rowW - 148, 36)];
        subLbl.text = scene.subtitle;
        subLbl.textColor = [UIColor colorWithWhite:0.86 alpha:1.0];
        subLbl.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        subLbl.numberOfLines = 2;
        [card addSubview:subLbl];

        UILabel *statusPill = [[UILabel alloc] initWithFrame:CGRectMake(16, 86, 175, 24)];
        NSInteger activeCnt = [self activeSoundCount];
        statusPill.text = engine.isPlaying
            ? [NSString stringWithFormat:@"● LIVE  ·  %ld layers", (long)activeCnt]
            : [NSString stringWithFormat:@"○ PAUSED  ·  %ld layers", (long)activeCnt];
        statusPill.textColor = engine.isPlaying ? greenAccent : [UIColor colorWithWhite:0.75 alpha:1.0];
        statusPill.font = [UIFont monospacedSystemFontOfSize:11.5 weight:UIFontWeightBold];
        [card addSubview:statusPill];

        UIView *waveBox = [[UIView alloc] initWithFrame:CGRectMake(rowW - 140, 82, 62, 32)];
        for (NSUInteger b = 0; b < 7; b++) {
            UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(b * 9.0, 24.0, 4.0, 8.0)];
            bar.backgroundColor = greenAccent;
            bar.layer.cornerRadius = 2.0;
            [waveBox addSubview:bar];
            [self.waveBars addObject:bar];
        }
        [card addSubview:waveBox];

        UIButton *playBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        playBtn.frame = CGRectMake(rowW - 68, 22, 52, 52);
        playBtn.backgroundColor = engine.isPlaying ? greenAccent : [UIColor colorWithWhite:1.0 alpha:0.22];
        playBtn.layer.cornerRadius = 26.0;
        playBtn.tintColor = engine.isPlaying ? [UIColor blackColor] : [UIColor whiteColor];
        if (@available(iOS 13.0, *)) {
            [playBtn setImage:[UIImage systemImageNamed:(engine.isPlaying ? @"pause.fill" : @"play.fill")] forState:UIControlStateNormal];
        } else {
            [playBtn setTitle:(engine.isPlaying ? @"||" : @">") forState:UIControlStateNormal];
        }
        [playBtn addTarget:self action:@selector(heroPlayTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:playBtn];

        [cell.contentView addSubview:card];
        return cell;
    }

    if (indexPath.section == SGAmbientSectionHeaderAndPresets && indexPath.row == 1) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SGAmbientPillsCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"SGAmbientPillsCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundColor = [UIColor clearColor];
        }
        for (UIView *sub in [cell.contentView.subviews copy]) {
            [sub removeFromSuperview];
        }
        UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 4, rowW, 44)];
        scroll.showsHorizontalScrollIndicator = NO;
        CGFloat x = 0.0;
        for (NSUInteger i = 0; i < self.scenes.count; i++) {
            SGAmbientScenePreset *p = self.scenes[i];
            BOOL isSelected = [p.identifier isEqualToString:engine.activeSceneID];
            UIButton *pill = [UIButton buttonWithType:UIButtonTypeSystem];
            pill.tag = (NSInteger)i;
            [pill setTitle:[@" " stringByAppendingString:p.title] forState:UIControlStateNormal];
            if (@available(iOS 13.0, *)) {
                [pill setImage:[UIImage systemImageNamed:p.symbolName] forState:UIControlStateNormal];
            }
            pill.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold];
            pill.tintColor = isSelected ? [UIColor blackColor] : [UIColor whiteColor];
            [pill setTitleColor:(isSelected ? [UIColor blackColor] : [UIColor whiteColor]) forState:UIControlStateNormal];
            pill.backgroundColor = isSelected ? greenAccent : [UIColor colorWithWhite:0.13 alpha:1.0];
            pill.layer.cornerRadius = 18.0;
            [pill sizeToFit];
            CGFloat w = MAX(104.0, CGRectGetWidth(pill.bounds) + 24.0);
            pill.frame = CGRectMake(x, 4, w, 36.0);
            [pill addTarget:self action:@selector(pillTapped:) forControlEvents:UIControlEventTouchUpInside];
            [scroll addSubview:pill];
            x += w + 10.0;
        }
        scroll.contentSize = CGSizeMake(MAX(x, CGRectGetWidth(scroll.bounds)), 44);
        [cell.contentView addSubview:scroll];
        return cell;
    }

    if (indexPath.section == SGAmbientSectionMaster) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SGAmbientMasterVolCell"];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"SGAmbientMasterVolCell"];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];
            }
            for (UIView *sub in [cell.contentView.subviews copy]) {
                [sub removeFromSuperview];
            }
            UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 10, 180, 22)];
            title.text = @"Ambient volume";
            title.textColor = [UIColor whiteColor];
            title.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
            [cell.contentView addSubview:title];

            UILabel *pct = [[UILabel alloc] initWithFrame:CGRectMake(rowW - 76, 10, 60, 22)];
            pct.tag = 901;
            pct.textAlignment = NSTextAlignmentRight;
            pct.text = [NSString stringWithFormat:@"%d%%", (int)roundf(engine.masterVolume * 100.0f)];
            pct.textColor = greenAccent;
            pct.font = [UIFont monospacedDigitSystemFontOfSize:14.0 weight:UIFontWeightBold];
            [cell.contentView addSubview:pct];

            if (!self.masterSlider) {
                self.masterSlider = [[UISlider alloc] init];
                self.masterSlider.minimumValue = 0.0f;
                self.masterSlider.maximumValue = 1.0f;
                self.masterSlider.minimumTrackTintColor = greenAccent;
                self.masterSlider.maximumTrackTintColor = [UIColor colorWithWhite:0.25 alpha:1.0];
                [self.masterSlider addTarget:self action:@selector(masterSliderChanged:) forControlEvents:UIControlEventValueChanged];
            }
            self.masterSlider.value = engine.masterVolume;
            self.masterSlider.frame = CGRectMake(16, 38, rowW - 32, 26);
            [cell.contentView addSubview:self.masterSlider];
            return cell;
        } else {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SGAmbientSleepCell"];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"SGAmbientSleepCell"];
                cell.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];
                cell.textLabel.textColor = [UIColor whiteColor];
                cell.textLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
                cell.detailTextLabel.textColor = greenAccent;
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            }
            cell.textLabel.text = @"Sleep timer";
            cell.detailTextLabel.text = (engine.sleepTimerMinutes > 0) ? [NSString stringWithFormat:@"%ld min", (long)engine.sleepTimerMinutes] : @"Off";
            return cell;
        }
    }

    if (indexPath.section == SGAmbientSectionSounds) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SGAmbientSoundRowCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"SGAmbientSoundRowCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];
        }
        for (UIView *sub in [cell.contentView.subviews copy]) {
            [sub removeFromSuperview];
        }

        NSString *key = self.soundKeys[(NSUInteger)indexPath.row];
        float val = [engine levelForSoundKey:key];
        BOOL active = (val > 0.01f);

        UILabel *nameLbl = [[UILabel alloc] initWithFrame:CGRectMake(16, 10, rowW - 86, 22)];
        nameLbl.text = [SGAmbientAudioEngine displayNameForSoundKey:key];
        nameLbl.textColor = active ? [UIColor whiteColor] : [UIColor colorWithWhite:0.75 alpha:1.0];
        nameLbl.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
        [cell.contentView addSubview:nameLbl];

        UILabel *pctLbl = [[UILabel alloc] initWithFrame:CGRectMake(rowW - 76, 10, 60, 22)];
        pctLbl.tag = 902;
        pctLbl.textAlignment = NSTextAlignmentRight;
        pctLbl.text = [NSString stringWithFormat:@"%d%%", (int)roundf(val * 100.0f)];
        pctLbl.textColor = active ? greenAccent : [UIColor colorWithWhite:0.45 alpha:1.0];
        pctLbl.font = [UIFont monospacedDigitSystemFontOfSize:14.0 weight:UIFontWeightBold];
        [cell.contentView addSubview:pctLbl];

        UISlider *slider = self.soundSliders[key];
        if (!slider) {
            slider = [[UISlider alloc] init];
            slider.minimumValue = 0.0f;
            slider.maximumValue = 1.0f;
            slider.minimumTrackTintColor = greenAccent;
            slider.maximumTrackTintColor = [UIColor colorWithWhite:0.25 alpha:1.0];
            [slider addTarget:self action:@selector(soundSliderChanged:) forControlEvents:UIControlEventValueChanged];
            [self.soundSliders setObject:slider forKey:key];
        }
        slider.tag = indexPath.row;
        slider.value = val;
        slider.frame = CGRectMake(16, 38, rowW - 32, 26);
        [cell.contentView addSubview:slider];
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SGAmbientOptionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"SGAmbientOptionCell"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.textLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
        cell.detailTextLabel.textColor = [UIColor lightGrayColor];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12.5];
        cell.detailTextLabel.numberOfLines = 2;
    }
    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
    sw.onTintColor = greenAccent;
    sw.tag = indexPath.row;
    [sw addTarget:self action:@selector(optionSwitchChanged:) forControlEvents:UIControlEventValueChanged];

    switch (indexPath.row) {
        case 0:
            cell.textLabel.text = @"Show switch in player";
            cell.detailTextLabel.text = @"Quick Ambient pill in the player header";
            sw.on = engine.showSwitchInPlayer;
            break;
        case 1:
            cell.textLabel.text = @"Home card";
            cell.detailTextLabel.text = @"Show the Ambient bar at the top of Home";
            sw.on = engine.showHomeCard;
            break;
        case 2:
            cell.textLabel.text = @"Lower during loud music";
            cell.detailTextLabel.text = @"Softly lower Ambient volume while a song is playing";
            sw.on = engine.lowerDuringLoudMusic;
            break;
        case 3:
            cell.textLabel.text = @"Pause for podcasts";
            cell.detailTextLabel.text = @"Automatically pause Ambient while listening to an episode";
            sw.on = engine.pauseForPodcasts;
            break;
        default:
            cell.textLabel.text = @"Sleep timer fade";
            cell.detailTextLabel.text = @"Fade Ambient out smoothly when the sleep timer ends";
            sw.on = engine.sleepTimerFade;
            break;
    }
    cell.accessoryView = sw;
    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == SGAmbientSectionMaster && indexPath.row == 1) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Sleep Timer" message:@"Choose when to stop Ambient playback." preferredStyle:UIAlertControllerStyleActionSheet];
        NSArray<NSNumber *> *mins = @[@0, @15, @30, @45, @60];
        for (NSNumber *m in mins) {
            NSString *label = (m.integerValue == 0) ? @"Off" : [NSString stringWithFormat:@"%ld minutes", (long)m.integerValue];
            [ac addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
                #pragma unused(action)
                [SGAmbientAudioEngine sharedEngine].sleepTimerMinutes = m.integerValue;
                [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
            }]];
        }
        [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

@end

@implementation SGAmbientMenu

+ (UIViewController *)makePageViewController {
    return [[SGAmbientPageViewController alloc] init];
}

+ (void)refreshFromDefaults {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[SGAmbientAudioEngine sharedEngine] refreshFromDefaults];
    });
}

@end