#import "SGRLocalCanvasStore.h"
#import <CommonCrypto/CommonDigest.h>

static NSString *SGRSHA256Hex(NSString *input) {
    NSData *data = [input dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static NSString *SGRNorm(NSString * _Nullable s) {
    if (!s.length) return @"";
    NSString *trimmed = [[s lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSArray *parts = [trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableArray *nonEmpty = [NSMutableArray array];
    for (NSString *p in parts) {
        if (p.length) [nonEmpty addObject:p];
    }
    return [nonEmpty componentsJoinedByString:@" "];
}

@interface SGRLocalCanvasStore ()
@property (nonatomic, strong) NSURL *baseDirURL;
@property (nonatomic, strong) NSURL *mapFileURL;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *map;
@property (nonatomic, strong) dispatch_queue_t ioQueue;
@end

@implementation SGRLocalCanvasStore

+ (instancetype)sharedStore {
    static SGRLocalCanvasStore *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _ioQueue = dispatch_queue_create("com.sgr.localcanvas.io", DISPATCH_QUEUE_SERIAL);
        NSFileManager *fm = [NSFileManager defaultManager];
        NSURL *appSupport = [[fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
        _baseDirURL = [appSupport URLByAppendingPathComponent:@"SGRLocalCanvas" isDirectory:YES];
        _mapFileURL = [_baseDirURL URLByAppendingPathComponent:@"canvas_map.plist"];
        [fm createDirectoryAtURL:_baseDirURL withIntermediateDirectories:YES attributes:nil error:nil];
        NSDictionary *loaded = [NSDictionary dictionaryWithContentsOfURL:_mapFileURL];
        _map = [loaded isKindOfClass:NSDictionary.class] ? [loaded mutableCopy] : [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSString *)trackKeyForTitle:(NSString *)title
                        artist:(NSString *)artist
                         album:(NSString *)album
                durationMillis:(long long)durationMillis
                   isLocalFile:(BOOL)isLocalFile {
    if (!isLocalFile) return nil;
    NSString *t = SGRNorm(title);
    NSString *a = SGRNorm(artist);
    NSString *al = SGRNorm(album);
    long long roundedSec = (durationMillis > 0) ? ((durationMillis + 500) / 1000) : 0;
    if (!t.length && !a.length && !al.length && roundedSec <= 0) return nil;
    NSString *raw = [NSString stringWithFormat:@"local|%@|%@|%@|%lld", t, a, al, roundedSec];
    return SGRSHA256Hex(raw);
}

- (void)persistMapLocked {
    [_map writeToURL:_mapFileURL atomically:YES];
}

- (NSURL *)videoURLForTrackKey:(NSString *)trackKey {
    if (!trackKey.length) return nil;
    __block NSString *filename = nil;
    dispatch_sync(self.ioQueue, ^{
        filename = self.map[trackKey];
    });
    if (!filename.length) return nil;
    NSURL *url = [self.baseDirURL URLByAppendingPathComponent:filename];
    return [[NSFileManager defaultManager] fileExistsAtPath:url.path] ? url : nil;
}

- (BOOL)saveVideoFromURL:(NSURL *)sourceURL forTrackKey:(NSString *)trackKey error:(NSError **)error {
    if (!sourceURL || !trackKey.length) return NO;
    BOOL securityScoped = [sourceURL startAccessingSecurityScopedResource];
    NSString *ext = sourceURL.pathExtension.length ? [sourceURL.pathExtension lowercaseString] : @"mp4";
    NSString *filename = [NSString stringWithFormat:@"%@.%@", trackKey, ext];
    NSURL *destURL = [self.baseDirURL URLByAppendingPathComponent:filename];

    __block BOOL ok = NO;
    __block NSError *ioError = nil;
    dispatch_sync(self.ioQueue, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        if ([fm fileExistsAtPath:destURL.path]) {
            [fm removeItemAtURL:destURL error:nil];
        }
        ok = [fm copyItemAtURL:sourceURL toURL:destURL error:&ioError];
        if (ok) {
            self.map[trackKey] = filename;
            [self persistMapLocked];
        }
    });

    if (securityScoped) {
        [sourceURL stopAccessingSecurityScopedResource];
    }
    if (!ok && error) {
        *error = ioError;
    }
    return ok;
}

- (BOOL)removeVideoForTrackKey:(NSString *)trackKey error:(NSError **)error {
    if (!trackKey.length) return NO;
    __block BOOL ok = YES;
    __block NSError *ioError = nil;
    dispatch_sync(self.ioQueue, ^{
        NSString *filename = self.map[trackKey];
        if (filename.length) {
            NSURL *url = [self.baseDirURL URLByAppendingPathComponent:filename];
            NSFileManager *fm = [NSFileManager defaultManager];
            if ([fm fileExistsAtPath:url.path]) {
                ok = [fm removeItemAtURL:url error:&ioError];
            }
            [self.map removeObjectForKey:trackKey];
            [self persistMapLocked];
        }
    });
    if (!ok && error) {
        *error = ioError;
    }
    return ok;
}

@end
