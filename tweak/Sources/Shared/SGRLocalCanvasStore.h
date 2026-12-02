#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SGRLocalCanvasStore : NSObject

+ (instancetype)sharedStore;

// Generates a deterministic key for local tracks from normalized metadata.
// Returns nil if the item is not a local file or lacks usable metadata.
- (nullable NSString *)trackKeyForTitle:(nullable NSString *)title
                                 artist:(nullable NSString *)artist
                                  album:(nullable NSString *)album
                         durationMillis:(long long)durationMillis
                            isLocalFile:(BOOL)isLocalFile;

- (nullable NSURL *)videoURLForTrackKey:(NSString *)trackKey;
- (BOOL)saveVideoFromURL:(NSURL *)sourceURL forTrackKey:(NSString *)trackKey error:(NSError **)error;
- (BOOL)removeVideoForTrackKey:(NSString *)trackKey error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
