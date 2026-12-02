#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SGRLocalCanvasPlayerController : NSObject

- (instancetype)initWithContainerView:(UIView *)containerView;
- (void)layoutInContainerBounds:(CGRect)bounds cornerRadius:(CGFloat)cornerRadius;
- (void)updateWithVideoURL:(nullable NSURL *)videoURL active:(BOOL)active;
- (void)pause;
- (void)resumeIfNeeded;

@end

// Registers a callback invoked whenever active local canvas state needs to be re-evaluated.
FOUNDATION_EXPORT void SGRRegisterLocalCanvasSyncHandler(dispatch_block_t _Nullable handler);

// Refreshes active local canvas controllers when a video is added or removed.
FOUNDATION_EXPORT void SGRRefreshActiveLocalCanvas(void);

NS_ASSUME_NONNULL_END
