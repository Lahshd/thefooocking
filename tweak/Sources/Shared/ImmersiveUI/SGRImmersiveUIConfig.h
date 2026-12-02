#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const SGRImmersiveUIConfigDidChangeNotification;

@interface SGRImmersiveUIConfig : NSObject

@property (nonatomic, assign, getter=isEnabled) BOOL enabled;
@property (nonatomic, assign) BOOL queueTintEnabled;
@property (nonatomic, assign) BOOL statusPillEnabled;
@property (nonatomic, assign) BOOL artistPillEnabled;
@property (nonatomic, assign) BOOL floatingDockEnabled;
@property (nonatomic, strong, nullable) UIColor *accentSurfaceColor;

+ (instancetype)sharedConfig;
- (void)updateSurfaceColorFromArtwork:(nullable UIImage *)artwork;

@end

NS_ASSUME_NONNULL_END
