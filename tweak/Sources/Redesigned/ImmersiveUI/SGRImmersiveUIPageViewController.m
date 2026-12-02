#import "Redesigned/ImmersiveUI/SGRImmersiveUIPageViewController.h"
#import "Shared/ImmersiveUI/SGRImmersiveUIConfig.h"

@interface SGRImmersiveUIPageViewController ()
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *contentView;
@end

@implementation SGRImmersiveUIPageViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Immersive UI";
    self.view.backgroundColor = [UIColor colorWithRed:0.05 green:0.05 blue:0.06 alpha:1.0];

    UIScrollView *scrollView = [UIScrollView new];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:scrollView];
    self.scrollView = scrollView;

    UIView *contentView = [UIView new];
    contentView.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:contentView];
    self.contentView = contentView;

    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [contentView.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor],
        [contentView.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor],
        [contentView.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor],
        [contentView.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor],
        [contentView.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor]
    ]];

    UIView *previewCard = [self buildPreviewCard];
    UIView *togglesCard = [self buildTogglesCard];

    [contentView addSubview:previewCard];
    [contentView addSubview:togglesCard];

    [NSLayoutConstraint activateConstraints:@[
        [previewCard.topAnchor constraintEqualToAnchor:contentView.topAnchor constant:16],
        [previewCard.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16],
        [previewCard.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16],

        [togglesCard.topAnchor constraintEqualToAnchor:previewCard.bottomAnchor constant:16],
        [togglesCard.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16],
        [togglesCard.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16],
        [togglesCard.bottomAnchor constraintEqualToAnchor:contentView.bottomAnchor constant:-28]
    ]];
}

- (UIView *)buildPreviewCard {
    UIView *card = [UIView new];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithRed:0.11 green:0.08 blue:0.09 alpha:1.0];
    card.layer.cornerRadius = 22.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;

    UIView *pill = [UIView new];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    pill.layer.cornerRadius = 15.0;

    UILabel *musicLbl = [UILabel new];
    musicLbl.translatesAutoresizingMaskIntoConstraints = NO;
    musicLbl.text = @"Music";
    musicLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    musicLbl.textColor = UIColor.whiteColor;

    UILabel *libLbl = [UILabel new];
    libLbl.translatesAutoresizingMaskIntoConstraints = NO;
    libLbl.text = @"Library";
    libLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    libLbl.textColor = [UIColor colorWithWhite:1.0 alpha:0.65];

    [pill addSubview:musicLbl];
    [pill addSubview:libLbl];

    UIImageView *star = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star"]];
    star.translatesAutoresizingMaskIntoConstraints = NO;
    star.tintColor = [UIColor colorWithWhite:1.0 alpha:0.85];

    UILabel *queueTitle = [UILabel new];
    queueTitle.translatesAutoresizingMaskIntoConstraints = NO;
    queueTitle.text = @"Continue Playing";
    queueTitle.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    queueTitle.textColor = UIColor.whiteColor;

    UILabel *trackLine = [UILabel new];
    trackLine.translatesAutoresizingMaskIntoConstraints = NO;
    trackLine.text = @"Space Song · Beach House";
    trackLine.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    trackLine.textColor = [UIColor colorWithWhite:1.0 alpha:0.78];

    UILabel *statusLine = [UILabel new];
    statusLine.translatesAutoresizingMaskIntoConstraints = NO;
    statusLine.text = @"Lossless · Last.fm · System Capture";
    statusLine.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    statusLine.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];

    UIView *miniPlayer = [UIView new];
    miniPlayer.translatesAutoresizingMaskIntoConstraints = NO;
    miniPlayer.backgroundColor = [UIColor colorWithRed:0.16 green:0.16 blue:0.18 alpha:0.95];
    miniPlayer.layer.cornerRadius = 14.0;
    miniPlayer.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *miniTitle = [UILabel new];
    miniTitle.translatesAutoresizingMaskIntoConstraints = NO;
    miniTitle.text = @"Give Life Back to Music";
    miniTitle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    miniTitle.textColor = UIColor.whiteColor;
    [miniPlayer addSubview:miniTitle];

    UIView *dock = [UIView new];
    dock.translatesAutoresizingMaskIntoConstraints = NO;
    dock.backgroundColor = [UIColor colorWithRed:0.14 green:0.14 blue:0.16 alpha:0.95];
    dock.layer.cornerRadius = 22.0;
    dock.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *dockIcons = [UILabel new];
    dockIcons.translatesAutoresizingMaskIntoConstraints = NO;
    dockIcons.text = @"<   ···      ⌂   ◫   ⌕";
    dockIcons.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    dockIcons.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    dockIcons.textAlignment = NSTextAlignmentCenter;
    [dock addSubview:dockIcons];

    [card addSubview:pill];
    [card addSubview:star];
    [card addSubview:queueTitle];
    [card addSubview:trackLine];
    [card addSubview:statusLine];
    [card addSubview:miniPlayer];
    [card addSubview:dock];

    [NSLayoutConstraint activateConstraints:@[
        [pill.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [pill.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [pill.heightAnchor constraintEqualToConstant:30],

        [musicLbl.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:12],
        [musicLbl.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
        [libLbl.leadingAnchor constraintEqualToAnchor:musicLbl.trailingAnchor constant:12],
        [libLbl.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-12],
        [libLbl.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],

        [star.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
        [star.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],

        [queueTitle.topAnchor constraintEqualToAnchor:pill.bottomAnchor constant:22],
        [queueTitle.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [queueTitle.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [trackLine.topAnchor constraintEqualToAnchor:queueTitle.bottomAnchor constant:4],
        [trackLine.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [trackLine.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [statusLine.topAnchor constraintEqualToAnchor:trackLine.bottomAnchor constant:4],
        [statusLine.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [statusLine.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [miniPlayer.topAnchor constraintEqualToAnchor:statusLine.bottomAnchor constant:18],
        [miniPlayer.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [miniPlayer.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [miniPlayer.heightAnchor constraintEqualToConstant:44],

        [miniTitle.leadingAnchor constraintEqualToAnchor:miniPlayer.leadingAnchor constant:14],
        [miniTitle.centerYAnchor constraintEqualToAnchor:miniPlayer.centerYAnchor],

        [dock.topAnchor constraintEqualToAnchor:miniPlayer.bottomAnchor constant:8],
        [dock.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [dock.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [dock.heightAnchor constraintEqualToConstant:44],
        [dock.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],

        [dockIcons.centerXAnchor constraintEqualToAnchor:dock.centerXAnchor],
        [dockIcons.centerYAnchor constraintEqualToAnchor:dock.centerYAnchor]
    ]];

    return card;
}

- (UIView *)buildTogglesCard {
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    stack.layer.cornerRadius = 18.0;
    stack.layer.cornerCurve = kCACornerCurveContinuous;
    stack.clipsToBounds = YES;

    SGRImmersiveUIConfig *cfg = [SGRImmersiveUIConfig sharedConfig];

    NSArray *items = @[
        @{@"title": @"Enable Immersive UI", @"sub": @"Master toggle for these layout changes", @"val": @(cfg.isEnabled), @"tag": @0},
        @{@"title": @"Immersive Queue Tint", @"sub": @"Full-bleed color backdrop across queue", @"val": @(cfg.queueTintEnabled), @"tag": @1},
        @{@"title": @"Last.fm & Capture Status", @"sub": @"Show Lossless, Last.fm & System Capture", @"val": @(cfg.statusPillEnabled), @"tag": @2},
        @{@"title": @"Artist Music / Library Pill", @"sub": @"Segmented switcher + favorite star", @"val": @(cfg.artistPillEnabled), @"tag": @3},
        @{@"title": @"Floating Dock & Mini-Player", @"sub": @"Rounded bottom controls above floating bar", @"val": @(cfg.floatingDockEnabled), @"tag": @4},
    ];

    for (NSUInteger i = 0; i < items.count; i++) {
        NSDictionary *item = items[i];
        UIView *row = [UIView new];
        row.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *t = [UILabel new];
        t.translatesAutoresizingMaskIntoConstraints = NO;
        t.text = item[@"title"];
        t.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        t.textColor = UIColor.whiteColor;

        UILabel *s = [UILabel new];
        s.translatesAutoresizingMaskIntoConstraints = NO;
        s.text = item[@"sub"];
        s.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
        s.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];

        UISwitch *sw = [UISwitch new];
        sw.translatesAutoresizingMaskIntoConstraints = NO;
        sw.tag = [item[@"tag"] integerValue];
        sw.on = [item[@"val"] boolValue];
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];

        [row addSubview:t];
        [row addSubview:s];
        [row addSubview:sw];

        [NSLayoutConstraint activateConstraints:@[
            [t.topAnchor constraintEqualToAnchor:row.topAnchor constant:12],
            [t.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:16],
            [t.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-12],

            [s.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:2],
            [s.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:16],
            [s.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-12],
            [s.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-12],

            [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-16]
        ]];

        [stack addArrangedSubview:row];

        if (i + 1 < items.count) {
            UIView *sep = [UIView new];
            sep.translatesAutoresizingMaskIntoConstraints = NO;
            sep.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
            [sep.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale].active = YES;
            [stack addArrangedSubview:sep];
        }
    }

    return stack;
}

- (void)switchChanged:(UISwitch *)sender {
    SGRImmersiveUIConfig *cfg = [SGRImmersiveUIConfig sharedConfig];
    switch (sender.tag) {
        case 0: cfg.enabled = sender.isOn; break;
        case 1: cfg.queueTintEnabled = sender.isOn; break;
        case 2: cfg.statusPillEnabled = sender.isOn; break;
        case 3: cfg.artistPillEnabled = sender.isOn; break;
        case 4: cfg.floatingDockEnabled = sender.isOn; break;
        default: break;
    }
}

@end
