#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SGThemes3DPageViewController : UIViewController

@end

@interface SGThemes3DMenu : NSObject

+ (UIViewController *)makePageViewController;
+ (void)attachOverlayToKeyWindow;
+ (void)detachOverlayFromKeyWindow;

@end

NS_ASSUME_NONNULL_END
