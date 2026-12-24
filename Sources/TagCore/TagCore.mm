#import "TagCore.h"
#import <taglib/fileref.h>
#import <taglib/mpegfile.h>
#import <taglib/id3v2tag.h>
#import <taglib/tpropertymap.h>
#import <taglib/tvariant.h>
#import <taglib/audioproperties.h>

using namespace TagLib;

static String toString(NSString *text) { return String(text.UTF8String, String::UTF8); }
static NSString *fromString(const String &text) { return @(text.toCString(true)) ?: @""; }

@implementation TagFile

+ (TagFile *)read:(NSURL *)url {
    FileRef file(url.fileSystemRepresentation);
    if (file.isNull()) return nil;
    TagFile *result = [TagFile new];
    NSMutableDictionary *found = [NSMutableDictionary new];
    for (const auto &[key, values] : file.properties())
        if (!values.isEmpty()) found[fromString(key)] = fromString(values.toString(", "));
    result->_properties = found;
    result->_duration = file.audioProperties() ? file.audioProperties()->lengthInMilliseconds() / 1000.0 : 0;

    ByteVector cover;
    for (const auto &picture : file.complexProperties("PICTURE")) {
        const bool front = picture.value("pictureType").toString() == "Front Cover";
        if (cover.isEmpty() || front) cover = picture.value("data").toByteVector();
        if (front) break;
    }
    if (!cover.isEmpty()) result->_cover = [NSData dataWithBytes:cover.data() length:cover.size()];
    return result;
}

+ (BOOL)write:(NSURL *)url properties:(NSDictionary<NSString *, NSString *> *)properties cover:(NSData *)cover {
    FileRef file(url.fileSystemRepresentation);
    if (file.isNull() || file.file()->readOnly()) return NO;

    if (properties.count > 0) {
        PropertyMap all = file.properties();
        for (NSString *key in properties) {
            if (properties[key].length > 0) all.replace(toString(key), StringList(toString(properties[key])));
            else all.erase(toString(key));
        }
        file.setProperties(all);
    }
    if (cover) {
        List<VariantMap> pictures;
        if (cover.length > 0) {
            const auto *bytes = static_cast<const unsigned char *>(cover.bytes);
            VariantMap picture;
            picture["data"] = ByteVector(static_cast<const char *>(cover.bytes), static_cast<unsigned int>(cover.length));
            picture["mimeType"] = String(bytes[0] == 0x89 ? "image/png" : "image/jpeg");
            picture["pictureType"] = String("Front Cover");
            picture["description"] = String("Cover");
            pictures.append(picture);
        }
        if (!file.setComplexProperties("PICTURE", pictures)) return NO;
    }
    // ID3v2.3 is what the most players and websites read.
    if (auto *mp3 = dynamic_cast<MPEG::File *>(file.file()))
        return mp3->save(MPEG::File::AllTags, File::StripNone, ID3v2::v3, File::Duplicate);
    return file.save();
}

@end
