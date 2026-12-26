import Foundation
import ImageIO

enum PhotoDate {
    /// The day the photo was taken, read from the original file. nil when the file does not say.
    static func taken(from data: Data) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = info[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        // Only the day is saved. Noon avoids the hours that clock changes skip.
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy:MM:dd HH"
        return format.date(from: "\(text.prefix(10)) 12")
    }
}
