import Foundation

/// Fractions of the photo, from its top left corner.
nonisolated struct FaceBox: Codable, Equatable, Sendable {
    let x0: Double
    let y0: Double
    let x1: Double
    let y1: Double
    /// The middle of the main things in the photo, up and down. nil: the middle of the faces.
    var middleY: Double?

    /// Inverted on purpose: it never limits a crop.
    static func none(middleY: Double?) -> FaceBox { FaceBox(x0: 1, y0: 1, x1: 0, y1: 0, middleY: middleY) }
    static let everything = FaceBox(x0: 0, y0: 0, x1: 1, y1: 1)
}

nonisolated struct WidgetPhoto: Codable, Equatable, Sendable {
    let id: String
    let url: String
    /// "2025-06-19". A calendar day, so it reads the same in every time zone.
    let day: String?
    let isFavorite: Bool
    /// nil until the app has looked for faces. The photo then shows whole.
    var faces: FaceBox?

    var smallURL: URL? {
        URL(string: url.replacingOccurrences(of: "/upload/", with: "/upload/c_limit,w_1000,h_1000,q_80,f_jpg/"))
    }
}

nonisolated enum WidgetPhotoStore {
    static let groupID = "group.com.elisafazzari.miracles"
    static let widgetKind = "PhotoWidget"

    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    private static var listURL: URL? { container?.appendingPathComponent("widget-photos.json") }

    /// nil until the app has read the gallery once.
    static func load() -> [WidgetPhoto]? {
        guard let url = listURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([WidgetPhoto].self, from: data)
    }

    static func save(_ photos: [WidgetPhoto]) -> Bool {
        let sorted = photos.sorted { $0.id < $1.id }
        guard let url = listURL, sorted != load(), let data = try? JSONEncoder().encode(sorted) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
