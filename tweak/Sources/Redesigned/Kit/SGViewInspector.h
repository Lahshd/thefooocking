#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

FOUNDATION_EXPORT NSString *SGInspectViewTree(UIView *root, NSInteger maxDepth);
FOUNDATION_EXPORT void SGDumpViewHierarchyToLog(UIView *root, NSInteger maxDepth);
FOUNDATION_EXPORT NSArray<UIView *> *SGFindViewsMatchingClass(UIView *root, NSString *classSubstring);
FOUNDATION_EXPORT void SGDumpWindowHierarchy(NSInteger maxDepth);
FOUNDATION_EXPORT void SGDumpCallStack(NSString *tag);
FOUNDATION_EXPORT void SGDiffViewTree(UIView *beforeRoot, UIView *afterRoot, NSInteger maxDepth);
FOUNDATION_EXPORT void SGWatchNotification(NSString *name);
FOUNDATION_EXPORT void SGWatchClassMethods(Class cls, NSArray<NSString *> *selectorNames);
FOUNDATION_EXPORT void SGFindViewControllers(NSString *classSubstring);
FOUNDATION_EXPORT void SGInspectResponderChain(UIView *view);
