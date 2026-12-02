#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "SGAmbientAudio.h"

static NSString *const kSGAmbientRowMarkerKey = @"com.spotifyglass.taurus.ambient.row.marker";
static const NSInteger kSGAmbientNativeRowTag = 93059;

static NSString *SGAmbientCurrentDetailText(void) {
    SGAmbientAudioEngine *engine = [SGAmbientAudioEngine sharedEngine];
    if (!engine.isPlaying) {
        return @"Off";
    }
    for (SGAmbientScenePreset *preset in [SGAmbientAudioEngine scenePresets]) {
        if ([preset.identifier isEqualToString:engine.activeSceneID]) {
            return preset.title;
        }
    }
    return @"On";
}

static BOOL SGAmbientCellHasTitle(UITableViewCell *cell, NSString *targetTitle) {
    if (!cell || targetTitle.length == 0) return NO;
    if ([cell.textLabel.text isEqualToString:targetTitle]) {
        return YES;
    }
    for (UIView *sub in cell.contentView.subviews) {
        if ([sub isKindOfClass:[UILabel class]] && [[(UILabel *)sub text] isEqualToString:targetTitle]) {
            return YES;
        }
        for (UIView *nested in sub.subviews) {
            if ([nested isKindOfClass:[UILabel class]] && [[(UILabel *)nested text] isEqualToString:targetTitle]) {
                return YES;
            }
        }
    }
    return NO;
}

static UITableViewCell *SGAmbientMakeTaurusRowForTableView(UITableView *tableView, UITableViewCell *referenceCell) {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SGAmbientTaurusRowID"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"SGAmbientTaurusRowID"];
    }
    cell.tag = kSGAmbientNativeRowTag;
    objc_setAssociatedObject(cell, (__bridge const void *)kSGAmbientRowMarkerKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    cell.backgroundColor = referenceCell ? referenceCell.backgroundColor : [UIColor colorWithWhite:0.09 alpha:1.0];
    cell.contentView.backgroundColor = [UIColor clearColor];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    UIView *bg = [[UIView alloc] initWithFrame:cell.bounds];
    bg.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    cell.selectedBackgroundView = bg;

    UIColor *labelColor = referenceCell.textLabel.textColor ?: [UIColor whiteColor];
    UIFont *labelFont = referenceCell.textLabel.font ?: [UIFont systemFontOfSize:17.0 weight:UIFontWeightMedium];

    cell.textLabel.text = @"Ambient";
    cell.textLabel.textColor = labelColor;
    cell.textLabel.font = labelFont;

    cell.detailTextLabel.text = SGAmbientCurrentDetailText();
    cell.detailTextLabel.textColor = [SGAmbientAudioEngine sharedEngine].isPlaying
        ? [UIColor colorWithRed:0.12 green:0.84 blue:0.38 alpha:1.0]
        : [UIColor lightGrayColor];
    cell.detailTextLabel.font = referenceCell.detailTextLabel.font ?: [UIFont systemFontOfSize:15.0];

    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightRegular];
        UIImage *img = [[UIImage systemImageNamed:@"cloud.rain.fill" withConfiguration:cfg]
                        imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        cell.imageView.image = img;
        cell.imageView.tintColor = labelColor;
    }

    UIImageView *chevron = nil;
    if (@available(iOS 13.0, *)) {
        UIImage *chevImg = [UIImage systemImageNamed:@"chevron.right"];
        chevron = [[UIImageView alloc] initWithImage:chevImg];
        chevron.tintColor = [UIColor lightGrayColor];
        [chevron sizeToFit];
    }
    cell.accessoryView = chevron;
    cell.accessoryType = chevron ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;

    return cell;
}

static BOOL SGAmbientTableIsTaurusMenu(UITableView *tableView) {
    if (![tableView isKindOfClass:[UITableView class]]) return NO;
    NSArray<UITableViewCell *> *visible = [tableView visibleCells];
    for (UITableViewCell *c in visible) {
        if (SGAmbientCellHasTitle(c, @"Audio effects") ||
            SGAmbientCellHasTitle(c, @"Lossless & Soulseek") ||
            SGAmbientCellHasTitle(c, @"Your files")) {
            return YES;
        }
    }
    return NO;
}

static void SGAmbientOpenFromController(UIViewController *hostVC) {
    UIViewController *page = [SGAmbientMenu makePageViewController];
    if (!page) return;

    UIViewController *target = hostVC;
    while (target.presentedViewController) {
        target = target.presentedViewController;
    }

    if (target.navigationController) {
        [target.navigationController pushViewController:page animated:YES];
    } else if ([target isKindOfClass:[UINavigationController class]]) {
        [(UINavigationController *)target pushViewController:page animated:YES];
    } else {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
        nav.modalPresentationStyle = UIModalPresentationAutomatic;
        [target presentViewController:nav animated:YES completion:nil];
    }
}

@interface SGAmbientTaurusTableProxy : NSObject <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, weak) id<UITableViewDataSource> originalDataSource;
@property (nonatomic, weak) id<UITableViewDelegate> originalDelegate;
@property (nonatomic, weak) UIViewController *hostViewController;
@property (nonatomic, assign) NSInteger targetSection;
@property (nonatomic, assign) NSInteger insertedRow;
@end

@implementation SGAmbientTaurusTableProxy

- (BOOL)respondsToSelector:(SEL)aSelector {
    if (aSelector == @selector(tableView:numberOfRowsInSection:) ||
        aSelector == @selector(tableView:cellForRowAtIndexPath:) ||
        aSelector == @selector(tableView:didSelectRowAtIndexPath:) ||
        aSelector == @selector(tableView:heightForRowAtIndexPath:)) {
        return YES;
    }
    return [super respondsToSelector:aSelector] ||
           [self.originalDataSource respondsToSelector:aSelector] ||
           [self.originalDelegate respondsToSelector:aSelector];
}

- (id)forwardingTargetForSelector:(SEL)aSelector {
    if ([self.originalDelegate respondsToSelector:aSelector]) {
        return self.originalDelegate;
    }
    if ([self.originalDataSource respondsToSelector:aSelector]) {
        return self.originalDataSource;
    }
    return [super forwardingTargetForSelector:aSelector];
}

- (NSIndexPath *)mappedIndexPathForTableView:(UITableView *)tableView indexPath:(NSIndexPath *)indexPath isInserted:(BOOL *)isInserted {
    #pragma unused(tableView)
    if (isInserted) *isInserted = NO;
    if (indexPath.section == self.targetSection && self.insertedRow != NSNotFound) {
        if (indexPath.row == self.insertedRow) {
            if (isInserted) *isInserted = YES;
            return indexPath;
        } else if (indexPath.row > self.insertedRow) {
            return [NSIndexPath indexPathForRow:indexPath.row - 1 inSection:indexPath.section];
        }
    }
    return indexPath;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if ([self.originalDataSource respondsToSelector:@selector(numberOfSectionsInTableView:)]) {
        return [self.originalDataSource numberOfSectionsInTableView:tableView];
    }
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger baseCount = [self.originalDataSource tableView:tableView numberOfRowsInSection:section];
    if (section == self.targetSection && self.insertedRow != NSNotFound && baseCount > 0) {
        return baseCount + 1;
    }
    return baseCount;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL inserted = NO;
    NSIndexPath *mapped = [self mappedIndexPathForTableView:tableView indexPath:indexPath isInserted:&inserted];
    if (inserted) {
        NSInteger prevRow = MAX((NSInteger)0, mapped.row - 1);
        NSIndexPath *refPath = [NSIndexPath indexPathForRow:prevRow inSection:mapped.section];
        NSInteger origRowCount = [self.originalDataSource tableView:tableView numberOfRowsInSection:mapped.section];
        UITableViewCell *refCell = nil;
        if (refPath.row >= 0 && refPath.row < origRowCount) {
            refCell = [self.originalDataSource tableView:tableView cellForRowAtIndexPath:refPath];
        }
        return SGAmbientMakeTaurusRowForTableView(tableView, refCell);
    }
    return [self.originalDataSource tableView:tableView cellForRowAtIndexPath:mapped];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL inserted = NO;
    NSIndexPath *mapped = [self mappedIndexPathForTableView:tableView indexPath:indexPath isInserted:&inserted];
    if ([self.originalDelegate respondsToSelector:@selector(tableView:heightForRowAtIndexPath:)]) {
        return [self.originalDelegate tableView:tableView heightForRowAtIndexPath:mapped];
    }
    return tableView.rowHeight > 0 ? tableView.rowHeight : 54.0;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL inserted = NO;
    NSIndexPath *mapped = [self mappedIndexPathForTableView:tableView indexPath:indexPath isInserted:&inserted];
    if (inserted) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        SGAmbientOpenFromController(self.hostViewController);
        return;
    }
    if ([self.originalDelegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        [self.originalDelegate tableView:tableView didSelectRowAtIndexPath:mapped];
    }
}

@end

static void SGAmbientAttachProxyIfTaurusMenu(UIViewController *vc) {
    if (![NSThread isMainThread] || !vc.isViewLoaded || !vc.view) return;

    NSMutableArray<UITableView *> *tables = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:vc.view];
    while (queue.count > 0) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([v isKindOfClass:[UITableView class]]) {
            [tables addObject:(UITableView *)v];
        }
        for (UIView *sub in v.subviews) {
            [queue addObject:sub];
        }
    }

    for (UITableView *tv in tables) {
        if (!tv.dataSource || [tv.dataSource isKindOfClass:[SGAmbientTaurusTableProxy class]]) continue;
        if (!SGAmbientTableIsTaurusMenu(tv)) continue;

        NSInteger sections = [tv numberOfSections];
        NSInteger foundSec = NSNotFound;
        NSInteger foundAudioRow = NSNotFound;

        for (NSInteger s = 0; s < sections; s++) {
            NSInteger rows = [tv numberOfRowsInSection:s];
            for (NSInteger r = 0; r < rows; r++) {
                UITableViewCell *c = [tv cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:s]];
                if (SGAmbientCellHasTitle(c, @"Audio effects")) {
                    foundSec = s;
                    foundAudioRow = r;
                    break;
                }
            }
            if (foundSec != NSNotFound) break;
        }

        if (foundSec != NSNotFound && foundAudioRow != NSNotFound) {
            SGAmbientTaurusTableProxy *proxy = [SGAmbientTaurusTableProxy new];
            proxy.originalDataSource = tv.dataSource;
            proxy.originalDelegate = tv.delegate;
            proxy.hostViewController = vc;
            proxy.targetSection = foundSec;
            proxy.insertedRow = foundAudioRow + 1;

            objc_setAssociatedObject(tv, (__bridge const void *)kSGAmbientRowMarkerKey, proxy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            tv.dataSource = proxy;
            tv.delegate = proxy;
            [tv reloadData];
        }
    }
}

%hook UIViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    __weak UIViewController *weakVC = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *strongVC = weakVC;
        if (strongVC) {
            SGAmbientAttachProxyIfTaurusMenu(strongVC);
        }
    });
}

%end
