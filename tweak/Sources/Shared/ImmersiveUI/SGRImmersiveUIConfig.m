#import "Shared/ImmersiveUI/SGRImmersiveUIConfig.h"

NSNotificationName const SGRImmersiveUIConfigDidChangeNotification = @"SGRImmersiveUIConfigDidChangeNotification";

static NSString *const kImmersiveEnabledKey       = @"com.taurus3.immersiveui.enabled";
static NSString *const kImmersiveQueueTintKey     = @"com.taurus3.immersiveui.queuetint";
static NSString *const kImmersiveStatusPillKey    = @"com.taurus3.immersiveui.statuspill";
static NSString *const kImmersiveArtistPillKey    = @"com.taurus3.immersiveui.artistpill";
static NSString *const kImmersiveFloatingDockKey  = @"com.taurus3.immersiveui.floatingdock";

@implementation SGRImmersiveUIConfig

+ (instancetype)sharedConfig {
    static SGRImmersiveUIConfig *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[self alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        _enabled = ([defaults objectForKey:kImmersiveEnabledKey] != nil) ? [defaults boolForKey:kImmersiveEnabledKey] : YES;
        _queueTintEnabled = ([defaults objectForKey:kImmersiveQueueTintKey] != nil) ? [defaults boolForKey:kImmersiveQueueTintKey] : YES;
        _statusPillEnabled = ([defaults objectForKey:kImmersiveStatusPillKey] != nil) ? [defaults boolForKey:kImmersiveStatusPillKey] : YES;
        _artistPillEnabled = ([defaults objectForKey:kImmersiveArtistPillKey] != nil) ? [defaults boolForKey:kImmersiveArtistPillKey] : YES;
        _floatingDockEnabled = ([defaults objectForKey:kImmersiveFloatingDockKey] != nil) ? [defaults boolForKey:kImmersiveFloatingDockKey] : YES;
        _accentSurfaceColor = [UIColor colorWithRed:0.16 green:0.10 blue:0.12 alpha:1.0];
    }
    return self;
}

- (void)postChangeNotification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SGRImmersiveUIConfigDidChangeNotification object:self];
    });
}

- (void)setEnabled:(BOOL)enabled {
    _enabled = enabled;
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kImmersiveEnabledKey];
    [self postChangeNotification];
}

- (void)setQueueTintEnabled:(BOOL)queueTintEnabled {
    _queueTintEnabled = queueTintEnabled;
    [NSUserDefaults.standardUserDefaults setBool:queueTintEnabled forKey:kImmersiveQueueTintKey];
    [self postChangeNotification];
}

- (void)setStatusPillEnabled:(BOOL)statusPillEnabled {
    _statusPillEnabled = statusPillEnabled;
    [NSUserDefaults.standardUserDefaults setBool:statusPillEnabled forKey:kImmersiveStatusPillKey];
    [self postChangeNotification];
}

- (void)setArtistPillEnabled:(BOOL)artistPillEnabled {
    _artistPillEnabled = artistPillEnabled;
    [NSUserDefaults.standardUserDefaults setBool:artistPillEnabled forKey:kImmersiveArtistPillKey];
    [self postChangeNotification];
}

- (void)setFloatingDockEnabled:(BOOL)floatingDockEnabled {
    _floatingDockEnabled = floatingDockEnabled;
    [NSUserDefaults.standardUserDefaults setBool:floatingDockEnabled forKey:kImmersiveFloatingDockKey];
    [self postChangeNotification];
}

- (void)updateSurfaceColorFromArtwork:(UIImage *)artwork {
    if (!artwork || !artwork.CGImage) {
        self.accentSurfaceColor = [UIColor colorWithRed:0.16 green:0.10 blue:0.12 alpha:1.0];
        [self postChangeNotification];
        return;
    }

    CGSize sampleSize = CGSizeMake(12, 12);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:sampleSize];
    UIImage *thumb = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [artwork drawInRect:CGRectMake(0, 0, sampleSize.width, sampleSize.height)];
    }];

    CGImageRef cgImg = thumb.CGImage;
    if (!cgImg) return;

    NSUInteger width = (NSUInteger)sampleSize.width;
    NSUInteger height = (NSUInteger)sampleSize.height;
    unsigned char *rawData = calloc(height * width * 4, sizeof(unsigned char));
    if (!rawData) return;

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(rawData, width, height, 8, width * 4, colorSpace,
                                             kCGImageAlphaPremultipliedLast | kCGImageByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (!ctx) {
        free(rawData);
        return;
    }

    CGContextDrawImage(ctx, CGRectMake(0, 0, width, height), cgImg);
    CGContextRelease(ctx);

    double rSum = 0, gSum = 0, bSum = 0, count = 0;
    for (NSUInteger y = 0; y < height; y++) {
        for (NSUInteger x = 0; x < width; x++) {
            NSUInteger idx = (y * width + x) * 4;
            double r = rawData[idx] / 255.0;
            double g = rawData[idx + 1] / 255.0;
            double b = rawData[idx + 2] / 255.0;
            double a = rawData[idx + 3] / 255.0;
            if (a < 0.1) continue;
            rSum += r;
            gSum += g;
            bSum += b;
            count += 1.0;
        }
    }
    free(rawData);

    if (count > 0) {
        CGFloat avgR = MIN(1.0, MAX(0.06, (rSum / count) * 0.55));
        CGFloat avgG = MIN(1.0, MAX(0.06, (gSum / count) * 0.55));
        CGFloat avgB = MIN(1.0, MAX(0.08, (bSum / count) * 0.55));
        self.accentSurfaceColor = [UIColor colorWithRed:avgR green:avgG blue:avgB alpha:1.0];
        [self postChangeNotification];
    }
}

@end
