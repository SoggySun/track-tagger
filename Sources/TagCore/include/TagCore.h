#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// What TagLib found in one audio file.
@interface TagFile : NSObject
/// TagLib property names, such as TITLE and ALBUMARTIST.
@property (readonly) NSDictionary<NSString *, NSString *> *properties;
@property (readonly, nullable) NSData *cover;
@property (readonly) double duration;

/// nil if the file can't be read as audio.
+ (nullable TagFile *)read:(NSURL *)url;

/// Changes only the given properties. An empty string removes one. An empty `cover` removes the cover, and nil keeps it.
+ (BOOL)write:(NSURL *)url
   properties:(NSDictionary<NSString *, NSString *> *)properties
        cover:(nullable NSData *)cover;
@end

NS_ASSUME_NONNULL_END
