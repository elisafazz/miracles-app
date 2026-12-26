import Foundation
import UIKit

enum PhotoFiles {
    private static var folder: URL? {
        guard let folder = WidgetPhotoStore.container?.appendingPathComponent("photos", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func file(_ photo: WidgetPhoto) -> URL? {
        let name = URL(string: photo.url)?.deletingPathExtension().lastPathComponent ?? photo.id
        return folder?.appendingPathComponent("\(name).jpg")
    }

    static func isSaved(_ photo: WidgetPhoto) -> Bool {
        file(photo).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    static func image(_ photo: WidgetPhoto) -> UIImage? {
        file(photo).flatMap { UIImage(contentsOfFile: $0.path) }
    }

    static func download(_ photos: [WidgetPhoto]) async {
        await withTaskGroup(of: Void.self) { group in
            for photo in photos where !isSaved(photo) {
                group.addTask { await save(photo) }
            }
        }
        deleteOld(keeping: photos)
    }

    private static func save(_ photo: WidgetPhoto) async {
        guard let url = photo.smallURL, let file = file(photo) else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, UIImage(data: data) != nil else { return }
        try? data.write(to: file, options: .atomic)
    }

    private static func deleteOld(keeping photos: [WidgetPhoto]) {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey]) else { return }
        let kept = Set(photos.compactMap { file($0)?.lastPathComponent })
        for file in files where !kept.contains(file.lastPathComponent) {
            guard let created = try? file.resourceValues(forKeys: [.creationDateKey]).creationDate, created < .now - 30 * 86_400 else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }
}
