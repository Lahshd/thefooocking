#import "SGTheme3DOverlay.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kSGThemeOverlayLayerKey = @"com.spotifyglass.taurus.theme3d.layer";
static const NSInteger kSGThemeOverlayHostViewTag = 93041;

typedef NS_ENUM(NSInteger, SGParticleShape) {
    SGParticleShapeSnowflake = 0,
    SGParticleShapeDot,
    SGParticleShapeStreak,
    SGParticleShapeLeaf,
    SGParticleShapeSpark
};

@interface SGThemeConfig : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) UIColor *accentColor;
@property (nonatomic, strong) UIColor *tintA;
@property (nonatomic, strong) UIColor *tintB;
@property (nonatomic, strong) UIColor *tintC;
@property (nonatomic, assign) SGParticleShape shape;
@property (nonatomic, assign) CGFloat birthRate;
@property (nonatomic, assign) CGFloat velocity;
@property (nonatomic, assign) CGFloat yAcceleration;
@property (nonatomic, assign) CGFloat xAcceleration;
@property (nonatomic, assign) CGFloat emissionLongitude;
@property (nonatomic, assign) CGFloat emissionRange;
@property (nonatomic, assign) CGFloat spin;
@property (nonatomic, assign) CGFloat scale;
@property (nonatomic, assign) CGFloat scaleRange;
@property (nonatomic, assign) float cellAlpha;
@property (nonatomic, copy) CAEmitterLayerRenderMode renderMode;
@end

@implementation SGThemeConfig
@end

@interface SGPassThroughOverlayView : UIView
@property (nonatomic, strong) CAEmitterLayer *emitterLayer;
@end

@implementation SGPassThroughOverlayView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.tag = kSGThemeOverlayHostViewTag;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return NO;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.emitterLayer && !CGRectIsEmpty(self.bounds)) {
        self.emitterLayer.frame = self.bounds;
        self.emitterLayer.emitterPosition = CGPointMake(CGRectGetMidX(self.bounds), -12.0);
        self.emitterLayer.emitterSize = CGSizeMake(self.bounds.size.width + 40.0, 4.0);
    }
}

@end

@implementation SGTheme3DOverlay

+ (void)sg_runOnMain:(dispatch_block_t)block {
    if (!block) return;
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

+ (nullable UIWindow *)activeHostWindowFromView:(nullable UIView *)hostView {
    if ([hostView isKindOfClass:[UIWindow class]]) {
        UIWindow *win = (UIWindow *)hostView;
        if (!win.isHidden && win.alpha > 0.01) {
            return win;
        }
    } else if (hostView.window && !hostView.window.isHidden && hostView.window.alpha > 0.01) {
        return hostView.window;
    }

    UIWindow *fallback = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        BOOL isActive = (windowScene.activationState == UISceneActivationStateForegroundActive);

        for (UIWindow *win in windowScene.windows) {
            if (![win isKindOfClass:[UIWindow class]] || win.isHidden || win.alpha <= 0.01) continue;
            if (win.tag == kSGThemeOverlayHostViewTag) continue;
            if (isActive && win.isKeyWindow) {
                return win;
            }
            if (!fallback) {
                fallback = win;
            }
        }
    }

    return fallback;
}

+ (UIImage *)particleImageForShape:(SGParticleShape)shape {
    static NSCache<NSNumber *, UIImage *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSCache alloc] init];
    });

    NSNumber *key = @(shape);
    UIImage *cached = [cache objectForKey:key];
    if (cached) return cached;

    CGSize size = CGSizeMake(20.0, 20.0);
    if (shape == SGParticleShapeStreak) {
        size = CGSizeMake(6.0, 22.0);
    }

    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    if (ctx) {
        CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor);
        CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);

        switch (shape) {
            case SGParticleShapeSnowflake: {
                CGPoint c = CGPointMake(size.width * 0.5, size.height * 0.5);
                CGFloat r = 7.0;
                CGContextSetLineWidth(ctx, 1.35);
                CGContextSetLineCap(ctx, kCGLineCapRound);
                for (int i = 0; i < 3; i++) {
                    CGFloat angle = (CGFloat)i * (CGFloat)(M_PI / 3.0);
                    CGFloat dx = cos(angle) * r;
                    CGFloat dy = sin(angle) * r;
                    CGContextMoveToPoint(ctx, c.x - dx, c.y - dy);
                    CGContextAddLineToPoint(ctx, c.x + dx, c.y + dy);
                }
                CGContextStrokePath(ctx);
                CGContextFillEllipseInRect(ctx, CGRectMake(c.x - 1.6, c.y - 1.6, 3.2, 3.2));
                break;
            }
            case SGParticleShapeStreak: {
                UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.0, 1.0, 2.0, 20.0) cornerRadius:1.0];
                [pill fill];
                break;
            }
            case SGParticleShapeLeaf: {
                UIBezierPath *leaf = [UIBezierPath bezierPath];
                [leaf moveToPoint:CGPointMake(10.0, 2.0)];
                [leaf addQuadCurveToPoint:CGPointMake(10.0, 18.0) controlPoint:CGPointMake(18.0, 10.0)];
                [leaf addQuadCurveToPoint:CGPointMake(10.0, 2.0) controlPoint:CGPointMake(2.0, 10.0)];
                [leaf closePath];
                [leaf fill];
                break;
            }
            case SGParticleShapeSpark: {
                CGPoint c = CGPointMake(10.0, 10.0);
                UIBezierPath *star = [UIBezierPath bezierPath];
                [star moveToPoint:CGPointMake(c.x, 2.0)];
                [star addQuadCurveToPoint:CGPointMake(18.0, c.y) controlPoint:CGPointMake(c.x, c.y)];
                [star addQuadCurveToPoint:CGPointMake(c.x, 18.0) controlPoint:CGPointMake(c.x, c.y)];
                [star addQuadCurveToPoint:CGPointMake(2.0, c.y) controlPoint:CGPointMake(c.x, c.y)];
                [star addQuadCurveToPoint:CGPointMake(c.x, 2.0) controlPoint:CGPointMake(c.x, c.y)];
                [star closePath];
                [star fill];
                break;
            }
            case SGParticleShapeDot:
            default: {
                CGContextFillEllipseInRect(ctx, CGRectMake(6.0, 6.0, 8.0, 8.0));
                break;
            }
        }
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (img) {
        [cache setObject:img forKey:key];
    }
    return img;
}

+ (NSArray<SGThemeConfig *> *)allConfigs {
    static NSArray<SGThemeConfig *> *configs;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableArray<SGThemeConfig *> *list = [NSMutableArray array];

        void (^addTheme)(NSString *, UIColor *, UIColor *, UIColor *, UIColor *, SGParticleShape, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, float, CAEmitterLayerRenderMode) =
        ^(NSString *name, UIColor *accent, UIColor *a, UIColor *b, UIColor *c, SGParticleShape shape,
          CGFloat birth, CGFloat vel, CGFloat yAcc, CGFloat xAcc, CGFloat lon, CGFloat rng,
          CGFloat spin, CGFloat scale, CGFloat sRng, float alpha, CAEmitterLayerRenderMode mode) {
            SGThemeConfig *cfg = [SGThemeConfig new];
            cfg.name = name;
            cfg.accentColor = accent;
            cfg.tintA = a;
            cfg.tintB = b;
            cfg.tintC = c;
            cfg.shape = shape;
            cfg.birthRate = birth;
            cfg.velocity = vel;
            cfg.yAcceleration = yAcc;
            cfg.xAcceleration = xAcc;
            cfg.emissionLongitude = lon;
            cfg.emissionRange = rng;
            cfg.spin = spin;
            cfg.scale = scale;
            cfg.scaleRange = sRng;
            cfg.cellAlpha = alpha;
            cfg.renderMode = mode;
            [list addObject:cfg];
        };

        // Actual snow falling gently with slight breeze & spin
        addTheme(@"Christmas", [UIColor systemRedColor],
                 [UIColor whiteColor], [UIColor colorWithWhite:0.90 alpha:1.0], [UIColor colorWithRed:0.85 green:0.94 blue:1.0 alpha:1.0],
                 SGParticleShapeSnowflake, 9.0, 32.0, 22.0, 8.0, M_PI_2, 0.25, 0.9, 0.72, 0.28, 0.72f, kCAEmitterLayerUnordered);

        // Crisp neon grid/sparks
        addTheme(@"Cyberpunk", [UIColor systemCyanColor],
                 [UIColor systemPinkColor], [UIColor systemCyanColor], [UIColor systemPurpleColor],
                 SGParticleShapeSpark, 8.0, 55.0, -35.0, 0.0, -M_PI_2, 0.35, 1.4, 0.55, 0.20, 0.65f, kCAEmitterLayerUnordered);

        // Calm starfield dots
        addTheme(@"Deep Space", [UIColor systemIndigoColor],
                 [UIColor whiteColor], [UIColor colorWithRed:0.65 green:0.80 blue:1.0 alpha:1.0], [UIColor systemIndigoColor],
                 SGParticleShapeDot, 8.5, 18.0, 4.0, 0.0, M_PI_2, 0.20, 0.0, 0.55, 0.25, 0.68f, kCAEmitterLayerUnordered);

        // Downward rain streaks
        addTheme(@"Midnight Rain", [UIColor systemTealColor],
                 [UIColor colorWithRed:0.55 green:0.82 blue:1.0 alpha:1.0], [UIColor systemTealColor], [UIColor colorWithWhite:0.78 alpha:1.0],
                 SGParticleShapeStreak, 18.0, 280.0, 360.0, -18.0, M_PI_2 + 0.08, 0.05, 0.0, 0.65, 0.15, 0.50f, kCAEmitterLayerUnordered);

        // Falling maple leaves
        addTheme(@"Autumn Maple", [UIColor systemOrangeColor],
                 [UIColor systemOrangeColor], [UIColor systemRedColor], [UIColor systemYellowColor],
                 SGParticleShapeLeaf, 7.5, 38.0, 26.0, 12.0, M_PI_2, 0.30, 1.8, 0.75, 0.25, 0.72f, kCAEmitterLayerUnordered);

        // Drifting sakura petals
        addTheme(@"Sakura Spring", [UIColor systemPinkColor],
                 [UIColor systemPinkColor], [UIColor colorWithRed:1.0 green:0.78 blue:0.88 alpha:1.0], [UIColor whiteColor],
                 SGParticleShapeLeaf, 8.5, 30.0, 18.0, 10.0, M_PI_2, 0.35, 1.5, 0.68, 0.22, 0.68f, kCAEmitterLayerUnordered);

        // Gentle rising bubbles
        addTheme(@"Ocean Abyss", [UIColor systemTealColor],
                 [UIColor systemTealColor], [UIColor systemCyanColor], [UIColor colorWithRed:0.6 green:0.9 blue:1.0 alpha:1.0],
                 SGParticleShapeDot, 7.5, 34.0, -28.0, 6.0, -M_PI_2, 0.25, 0.0, 0.65, 0.25, 0.60f, kCAEmitterLayerUnordered);

        // Rising embers
        addTheme(@"Volcanic Ember", [UIColor systemRedColor],
                 [UIColor systemOrangeColor], [UIColor systemRedColor], [UIColor systemYellowColor],
                 SGParticleShapeSpark, 9.0, 55.0, -65.0, 8.0, -M_PI_2, 0.30, 1.6, 0.55, 0.20, 0.65f, kCAEmitterLayerUnordered);

        // Soft aurora snow/flakes
        addTheme(@"Arctic Aurora", [UIColor systemMintColor],
                 [UIColor systemGreenColor], [UIColor systemTealColor], [UIColor systemPurpleColor],
                 SGParticleShapeSnowflake, 7.5, 24.0, 14.0, 10.0, M_PI_2, 0.25, 0.8, 0.72, 0.25, 0.65f, kCAEmitterLayerUnordered);

        // Synthwave warm motes
        addTheme(@"Synthwave Sunset", [UIColor systemPinkColor],
                 [UIColor systemPinkColor], [UIColor systemOrangeColor], [UIColor systemPurpleColor],
                 SGParticleShapeDot, 7.5, 28.0, -16.0, 0.0, -M_PI_2, 0.25, 0.0, 0.62, 0.20, 0.62f, kCAEmitterLayerUnordered);

        // Monochrome snow/ash
        addTheme(@"Monochrome Noir", [UIColor whiteColor],
                 [UIColor whiteColor], [UIColor lightGrayColor], [UIColor colorWithWhite:0.65 alpha:1.0],
                 SGParticleShapeSnowflake, 8.0, 30.0, 20.0, 6.0, M_PI_2, 0.22, 1.0, 0.68, 0.22, 0.65f, kCAEmitterLayerUnordered);

        // Halloween leaves/sparks
        addTheme(@"Halloween Night", [UIColor systemOrangeColor],
                 [UIColor systemOrangeColor], [UIColor systemPurpleColor], [UIColor systemYellowColor],
                 SGParticleShapeLeaf, 7.5, 36.0, 22.0, 10.0, M_PI_2, 0.30, 2.0, 0.70, 0.22, 0.68f, kCAEmitterLayerUnordered);

        // Golden Hour light specks
        addTheme(@"Golden Hour", [UIColor systemYellowColor],
                 [UIColor systemYellowColor], [UIColor systemOrangeColor], [UIColor whiteColor],
                 SGParticleShapeDot, 7.5, 22.0, -14.0, 5.0, -M_PI_2, 0.25, 0.0, 0.60, 0.20, 0.60f, kCAEmitterLayerUnordered);

        // Emerald Forest leaves
        addTheme(@"Emerald Forest", [UIColor systemGreenColor],
                 [UIColor systemGreenColor], [UIColor systemMintColor], [UIColor colorWithRed:0.7 green:0.95 blue:0.4 alpha:1.0],
                 SGParticleShapeLeaf, 7.5, 32.0, 20.0, 8.0, M_PI_2, 0.28, 1.4, 0.68, 0.20, 0.65f, kCAEmitterLayerUnordered);

        // Solar Flare sparks
        addTheme(@"Solar Flare", [UIColor systemOrangeColor],
                 [UIColor systemYellowColor], [UIColor systemOrangeColor], [UIColor systemRedColor],
                 SGParticleShapeSpark, 9.0, 65.0, -55.0, 0.0, -M_PI_2, 0.28, 1.5, 0.58, 0.20, 0.65f, kCAEmitterLayerUnordered);

        // Lavender Dream snow/motes
        addTheme(@"Lavender Dream", [UIColor systemPurpleColor],
                 [UIColor systemPurpleColor], [UIColor colorWithRed:0.82 green:0.72 blue:1.0 alpha:1.0], [UIColor systemPinkColor],
                 SGParticleShapeDot, 7.5, 24.0, 16.0, 6.0, M_PI_2, 0.25, 0.0, 0.64, 0.20, 0.62f, kCAEmitterLayerUnordered);

        // Crimson Velvet petals/sparks
        addTheme(@"Crimson Velvet", [UIColor systemRedColor],
                 [UIColor systemRedColor], [UIColor systemPinkColor], [UIColor whiteColor],
                 SGParticleShapeLeaf, 7.5, 30.0, 18.0, 6.0, M_PI_2, 0.25, 1.2, 0.66, 0.20, 0.65f, kCAEmitterLayerUnordered);

        // Glacier Ice snow
        addTheme(@"Glacier Ice", [UIColor systemCyanColor],
                 [UIColor systemCyanColor], [UIColor whiteColor], [UIColor systemTealColor],
                 SGParticleShapeSnowflake, 9.0, 34.0, 24.0, 6.0, M_PI_2, 0.22, 1.0, 0.70, 0.22, 0.70f, kCAEmitterLayerUnordered);

        // Matrix Grid falling streaks
        addTheme(@"Matrix Grid", [UIColor systemGreenColor],
                 [UIColor systemGreenColor], [UIColor systemMintColor], [UIColor colorWithRed:0.75 green:1.0 blue:0.75 alpha:1.0],
                 SGParticleShapeStreak, 14.0, 190.0, 220.0, 0.0, M_PI_2, 0.03, 0.0, 0.60, 0.12, 0.55f, kCAEmitterLayerUnordered);

        // Desert Mirage sand/leaves
        addTheme(@"Desert Mirage", [UIColor systemYellowColor],
                 [UIColor systemYellowColor], [UIColor systemOrangeColor], [UIColor colorWithRed:0.85 green:0.65 blue:0.35 alpha:1.0],
                 SGParticleShapeDot, 8.0, 48.0, 12.0, 24.0, M_PI_2 + 0.2, 0.22, 0.0, 0.56, 0.18, 0.58f, kCAEmitterLayerUnordered);

        // Royal Amethyst sparks
        addTheme(@"Royal Amethyst", [UIColor systemPurpleColor],
                 [UIColor systemPurpleColor], [UIColor systemPinkColor], [UIColor systemYellowColor],
                 SGParticleShapeSpark, 8.0, 36.0, -20.0, 6.0, -M_PI_2, 0.25, 1.3, 0.58, 0.18, 0.62f, kCAEmitterLayerUnordered);

        // New Year Gold snow/sparks
        addTheme(@"New Year Gold", [UIColor systemYellowColor],
                 [UIColor systemYellowColor], [UIColor whiteColor], [UIColor colorWithRed:1.0 green:0.88 blue:0.45 alpha:1.0],
                 SGParticleShapeSpark, 9.0, 45.0, -25.0, 8.0, -M_PI_2, 0.28, 1.5, 0.60, 0.20, 0.65f, kCAEmitterLayerUnordered);

        configs = [list copy];
    });
    return configs;
}

+ (NSArray<NSString *> *)availableThemes {
    return [self availableThemeNames];
}

+ (NSArray<NSString *> *)availableThemeNames {
    NSArray<SGThemeConfig *> *configs = [self allConfigs];
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:configs.count];
    for (SGThemeConfig *c in configs) {
        if (c.name.length > 0) {
            [names addObject:c.name];
        }
    }
    return [names copy];
}

+ (SGThemeConfig *)configForName:(NSString *)themeName {
    NSArray<SGThemeConfig *> *configs = [self allConfigs];
    if (configs.count == 0) return nil;

    NSString *query = [themeName isKindOfClass:[NSString class]] ? themeName : @"";
    for (SGThemeConfig *c in configs) {
        if ([c.name caseInsensitiveCompare:query] == NSOrderedSame) {
            return c;
        }
    }
    return configs.firstObject;
}

+ (UIColor *)accentColorForThemeNamed:(nullable NSString *)themeName {
    SGThemeConfig *cfg = [self configForName:themeName];
    return cfg.accentColor ?: [UIColor systemGreenColor];
}

+ (UIColor *)secondaryColorForThemeNamed:(nullable NSString *)themeName {
    SGThemeConfig *cfg = [self configForName:themeName];
    return cfg.tintB ?: [UIColor whiteColor];
}

+ (CAEmitterCell *)makeCellWithImage:(UIImage *)image color:(UIColor *)color config:(SGThemeConfig *)cfg {
    if (!image || !image.CGImage || !cfg) return nil;

    UIColor *baseColor = (color ? color : [UIColor whiteColor]);
    UIColor *tinted = [baseColor colorWithAlphaComponent:cfg.cellAlpha];

    CAEmitterCell *cell = [CAEmitterCell emitterCell];
    cell.contents = (__bridge id)image.CGImage;
    cell.color = tinted.CGColor;
    cell.birthRate = (float)MAX(0.0, cfg.birthRate);
    cell.lifetime = 8.0;
    cell.lifetimeRange = 2.5;
    cell.velocity = cfg.velocity;
    cell.velocityRange = cfg.velocity * 0.35;
    cell.xAcceleration = cfg.xAcceleration;
    cell.yAcceleration = cfg.yAcceleration;
    cell.emissionLongitude = cfg.emissionLongitude;
    cell.emissionRange = cfg.emissionRange;
    cell.spin = cfg.spin;
    cell.spinRange = cfg.spin * 0.6;
    cell.scale = MAX(0.15, cfg.scale);
    cell.scaleRange = MAX(0.0, cfg.scaleRange);
    cell.alphaSpeed = -0.08;
    return cell;
}

+ (void)removeOverlayFromWindow:(UIWindow *)window {
    if (!window) return;
    NSArray<UIView *> *subviews = [window.subviews copy];
    for (UIView *sub in subviews) {
        if (sub.tag == kSGThemeOverlayHostViewTag) {
            [sub removeFromSuperview];
        }
    }
    NSArray<CALayer *> *sublayers = [window.layer.sublayers copy];
    for (CALayer *layer in sublayers) {
        if ([layer.name isEqualToString:kSGThemeOverlayLayerKey]) {
            [layer removeFromSuperlayer];
        }
    }
}

+ (void)applyThemeNamed:(nullable NSString *)themeName toView:(nullable UIView *)hostView {
    [self applyThemeNamed:themeName toView:hostView enabled:YES];
}

+ (void)applyThemeNamed:(nullable NSString *)themeName toView:(nullable UIView *)hostView enabled:(BOOL)enabled {
    __weak UIView *weakHost = hostView;
    NSString *safeName = [themeName isKindOfClass:[NSString class]] ? [themeName copy] : @"Christmas";

    [self sg_runOnMain:^{
        UIWindow *targetWindow = [self activeHostWindowFromView:weakHost];
        if (!targetWindow) return;

        [self removeOverlayFromWindow:targetWindow];
        if (!enabled) return;

        CGRect bounds = targetWindow.bounds;
        if (CGRectIsEmpty(bounds) || bounds.size.width <= 1.0 || bounds.size.height <= 1.0) {
            return;
        }

        SGThemeConfig *cfg = [self configForName:safeName];
        UIImage *particle = [self particleImageForShape:cfg.shape];
        if (!cfg || !particle || !particle.CGImage) return;

        SGPassThroughOverlayView *overlayView = [[SGPassThroughOverlayView alloc] initWithFrame:bounds];

        CAEmitterLayer *emitter = [CAEmitterLayer layer];
        emitter.name = kSGThemeOverlayLayerKey;
        emitter.frame = bounds;
        emitter.emitterPosition = CGPointMake(CGRectGetMidX(bounds), -12.0);
        emitter.emitterSize = CGSizeMake(bounds.size.width + 40.0, 4.0);
        emitter.emitterShape = kCAEmitterLayerLine;
        emitter.renderMode = cfg.renderMode ?: kCAEmitterLayerUnordered;
        emitter.zPosition = 999.0;

        NSMutableArray<CAEmitterCell *> *cells = [NSMutableArray arrayWithCapacity:3];
        for (UIColor *tint in @[cfg.tintA, cfg.tintB, cfg.tintC]) {
            CAEmitterCell *cell = [self makeCellWithImage:particle color:tint config:cfg];
            if (cell) {
                [cells addObject:cell];
            }
        }

        if (cells.count > 0) {
            emitter.emitterCells = [cells copy];
            overlayView.emitterLayer = emitter;
            [overlayView.layer addSublayer:emitter];
            [targetWindow addSubview:overlayView];
            [targetWindow bringSubviewToFront:overlayView];
        }
    }];
}

+ (void)removeFromView:(nullable UIView *)hostView {
    __weak UIView *weakHost = hostView;
    [self sg_runOnMain:^{
        UIWindow *targetWindow = [self activeHostWindowFromView:weakHost];
        if (targetWindow) {
            [self removeOverlayFromWindow:targetWindow];
        }
        if ([weakHost isKindOfClass:[UIView class]]) {
            NSArray<CALayer *> *sublayers = [weakHost.layer.sublayers copy];
            for (CALayer *layer in sublayers) {
                if ([layer.name isEqualToString:kSGThemeOverlayLayerKey]) {
                    [layer removeFromSuperlayer];
                }
            }
        }
    }];
}

@end
