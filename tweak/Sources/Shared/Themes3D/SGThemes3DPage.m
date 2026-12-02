#import "SGThemes3DPage.h"
#import "SGTheme3DOverlay.h"

static NSString *const kSG3DThemeEnabledKey = @"com.spotifyglass.taurus.theme3d.enabled";
static NSString *const kSG3DThemeSelectedKey = @"com.spotifyglass.taurus.theme3d.selected";
static NSString *const kSG3DToggleCellID = @"SG3DToggleCell";
static NSString *const kSG3DThemeCellID = @"SG3DThemeCell";

@interface SGThemes3DPageViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSString *> *themes;
@property (nonatomic, assign) BOOL themeEnabled;
@property (nonatomic, copy) NSString *selectedTheme;
@end

@implementation SGThemes3DPageViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"3D Themes";
    self.view.backgroundColor = [UIColor blackColor];

    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }

    NSArray<NSString *> *loadedThemes = [SGTheme3DOverlay availableThemeNames];
    self.themes = [loadedThemes isKindOfClass:[NSArray class]] ? loadedThemes : @[];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    self.themeEnabled = [defaults boolForKey:kSG3DThemeEnabledKey];
    NSString *savedTheme = [defaults stringForKey:kSG3DThemeSelectedKey];
    if (savedTheme.length > 0) {
        self.selectedTheme = savedTheme;
    } else {
        self.selectedTheme = self.themes.firstObject ?: @"Christmas";
    }

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundColor = [UIColor blackColor];
    self.tableView.separatorColor = [UIColor colorWithWhite:0.18 alpha:1.0];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
    [self applyThemeStylingToPage];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self applyThemeStylingToPage];
    if (self.themeEnabled) {
        [SGThemes3DMenu attachOverlayToKeyWindow];
    }
}

- (void)applyThemeStylingToPage {
    UIColor *accent = [SGTheme3DOverlay accentColorForThemeNamed:self.selectedTheme];
    UIColor *secondary = [SGTheme3DOverlay secondaryColorForThemeNamed:self.selectedTheme];
    self.navigationController.navigationBar.tintColor = accent;
    self.tableView.tintColor = accent;
    self.tableView.separatorColor = [secondary colorWithAlphaComponent:0.22];
}

- (void)toggleChanged:(UISwitch *)sender {
    if (![sender isKindOfClass:[UISwitch class]]) return;

    self.themeEnabled = sender.isOn;
    [[NSUserDefaults standardUserDefaults] setBool:self.themeEnabled forKey:kSG3DThemeEnabledKey];

    if (self.themeEnabled) {
        [SGThemes3DMenu attachOverlayToKeyWindow];
    } else {
        [SGThemes3DMenu detachOverlayFromKeyWindow];
    }
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Animation" : @"Themes";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) {
        return 1;
    }
    return (NSInteger)self.themes.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UIColor *accent = [SGTheme3DOverlay accentColorForThemeNamed:self.selectedTheme];

    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kSG3DToggleCellID];
        UISwitch *toggle = nil;

        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:kSG3DToggleCellID];
            cell.textLabel.textColor = [UIColor whiteColor];
            cell.detailTextLabel.textColor = [UIColor lightGrayColor];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;

            toggle = [[UISwitch alloc] initWithFrame:CGRectZero];
            [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
        } else if ([cell.accessoryView isKindOfClass:[UISwitch class]]) {
            toggle = (UISwitch *)cell.accessoryView;
        }

        cell.backgroundColor = [accent colorWithAlphaComponent:0.14];
        cell.textLabel.text = @"Enable 3D Themes";
        cell.detailTextLabel.text = nil;
        toggle.onTintColor = accent;
        [toggle setOn:self.themeEnabled animated:NO];
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kSG3DThemeCellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:kSG3DThemeCellID];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }

    if ((NSUInteger)indexPath.row >= self.themes.count) {
        cell.textLabel.text = @"";
        cell.detailTextLabel.text = nil;
        cell.accessoryType = UITableViewCellAccessoryNone;
        return cell;
    }

    NSString *name = self.themes[(NSUInteger)indexPath.row];
    BOOL isPicked = [name isEqualToString:self.selectedTheme];
    UIColor *rowAccent = [SGTheme3DOverlay accentColorForThemeNamed:name];

    cell.backgroundColor = isPicked ? [rowAccent colorWithAlphaComponent:0.22] : [UIColor colorWithWhite:0.10 alpha:1.0];
    cell.textLabel.text = name;
    cell.textLabel.textColor = isPicked ? [UIColor whiteColor] : [UIColor colorWithWhite:0.90 alpha:1.0];
    cell.accessoryType = isPicked ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.tintColor = rowAccent;
    cell.detailTextLabel.text = isPicked ? @"Active" : nil;
    cell.detailTextLabel.textColor = isPicked ? rowAccent : [UIColor lightGrayColor];

    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    if ((NSUInteger)indexPath.row >= self.themes.count) return;

    NSString *picked = self.themes[(NSUInteger)indexPath.row];
    self.selectedTheme = picked;

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:self.selectedTheme forKey:kSG3DThemeSelectedKey];

    if (!self.themeEnabled) {
        self.themeEnabled = YES;
        [defaults setBool:YES forKey:kSG3DThemeEnabledKey];
    }

    [self applyThemeStylingToPage];
    [SGThemes3DMenu attachOverlayToKeyWindow];
    [self.tableView reloadData];
}

@end

@implementation SGThemes3DMenu

+ (UIViewController *)makePageViewController {
    return [[SGThemes3DPageViewController alloc] init];
}

+ (void)sg_runOnMain:(dispatch_block_t)block {
    if (!block) return;
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

+ (nullable UIWindow *)findBestTargetWindow {
    UIWindow *fallbackWindow = nil;
    NSSet<UIScene *> *scenes = [UIApplication sharedApplication].connectedScenes;

    for (UIScene *scene in scenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        BOOL isForegroundActive = (windowScene.activationState == UISceneActivationStateForegroundActive);

        for (UIWindow *win in windowScene.windows) {
            if (![win isKindOfClass:[UIWindow class]] || win.isHidden || win.alpha <= 0.01) continue;
            if (isForegroundActive && win.isKeyWindow) {
                return win;
            }
            if (!fallbackWindow) {
                fallbackWindow = win;
            }
        }
    }

    return fallbackWindow;
}

+ (void)attachOverlayToKeyWindow {
    [self sg_runOnMain:^{
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        BOOL enabled = [defaults boolForKey:kSG3DThemeEnabledKey];
        NSString *themeName = [defaults stringForKey:kSG3DThemeSelectedKey] ?: @"Christmas";

        UIWindow *targetWindow = [self findBestTargetWindow];
        if (!targetWindow) return;

        [SGTheme3DOverlay applyThemeNamed:themeName toView:targetWindow enabled:enabled];
    }];
}

+ (void)detachOverlayFromKeyWindow {
    [self sg_runOnMain:^{
        UIWindow *targetWindow = [self findBestTargetWindow];
        if (!targetWindow) return;

        [SGTheme3DOverlay removeFromView:targetWindow];
    }];
}

@end
