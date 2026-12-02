#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SGAmbientScenePreset : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *symbolName;
@property (nonatomic, strong) NSDictionary<NSString *, NSNumber *> *soundLevels;
@end

@interface SGAmbientAudioEngine : NSObject

+ (instancetype)sharedEngine;
+ (NSArray<NSString *> *)allSoundKeys;
+ (NSString *)displayNameForSoundKey:(NSString *)key;
+ (NSArray<SGAmbientScenePreset *> *)scenePresets;

@property (nonatomic, assign, getter=isPlaying) BOOL playing;
@property (nonatomic, copy) NSString *activeSceneID;
@property (nonatomic, assign) float masterVolume;
@property (nonatomic, assign) NSInteger sleepTimerMinutes;

@property (nonatomic, assign) BOOL showSwitchInPlayer;
@property (nonatomic, assign) BOOL showHomeCard;
@property (nonatomic, assign) BOOL lowerDuringLoudMusic;
@property (nonatomic, assign) BOOL pauseForPodcasts;
@property (nonatomic, assign) BOOL sleepTimerFade;

- (float)levelForSoundKey:(NSString *)key;
- (void)setLevel:(float)level forSoundKey:(NSString *)key;
- (void)applyScenePreset:(SGAmbientScenePreset *)preset autoPlay:(BOOL)autoPlay;
- (void)togglePlayPause;
- (void)startPlayback;
- (void)stopPlayback;
- (void)refreshFromDefaults;

@end

@interface SGAmbientPageViewController : UIViewController

@end

@interface SGAmbientMenu : NSObject

+ (UIViewController *)makePageViewController;
+ (void)refreshFromDefaults;

@end

NS_ASSUME_NONNULL_END
