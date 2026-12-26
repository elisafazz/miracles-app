import CoreML
import Foundation
import Vision
import WidgetKit

enum PhotoWidgetSync {
    private static var search: Task<Void, Never>?

    static func update(_ photos: [FamilyPhoto]) {
        let known = Dictionary((WidgetPhotoStore.load() ?? []).map { ($0.url, $0.faces) }, uniquingKeysWith: { first, _ in first })
        let schedule = PhotoSchedule()
        let list = photos.compactMap { photo -> WidgetPhoto? in
            guard let url = photo.cloudinaryURL else { return nil }
            return WidgetPhoto(
                id: photo.id,
                url: url,
                day: photo.dateAdded.map(schedule.dayText),
                isFavorite: photo.isFavorite,
                faces: known[url] ?? nil
            )
        }
        if WidgetPhotoStore.save(list) { reloadWidget() }
        guard search == nil else { return }
        search = Task {
            await findFaces()
            search = nil
        }
    }

    private static func findFaces() async {
        var tried: Set<String> = []
        while let (photo, isUpcoming) = nextWithoutFaces(tried) {
            tried.insert(photo.url)
            guard let url = photo.smallURL,
                  let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let faces = await faceBox(in: data),
                  var list = WidgetPhotoStore.load() else { continue }
            for index in list.indices where list[index].url == photo.url { list[index].faces = faces }
            if WidgetPhotoStore.save(list), isUpcoming { reloadWidget() }
        }
    }

    /// The photos the widget shows next come first.
    private static func nextWithoutFaces(_ tried: Set<String>) -> (WidgetPhoto, isUpcoming: Bool)? {
        let list = WidgetPhotoStore.load() ?? []
        let isWaiting = { (photo: WidgetPhoto) in photo.faces == nil && !tried.contains(photo.url) }
        let schedule = PhotoSchedule()
        let upcoming = schedule.days(from: .now, count: 3).compactMap { schedule.pick(on: $0, in: list) }
        if let photo = upcoming.first(where: isWaiting) { return (photo, true) }
        return list.first(where: isWaiting).map { ($0, false) }
    }

    private static func reloadWidget() {
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetPhotoStore.widgetKind)
    }

    /// One box around every face, with room for hair and chin. nil when the search itself failed.
    /// Vision can tell that a dog is there but often not where, so a photo with a dog always shows whole.
    @concurrent private nonisolated static func faceBox(in data: Data) async -> FaceBox? {
        let faces = VNDetectFaceRectanglesRequest()
        let labels = VNClassifyImageRequest()
        let objects = VNGenerateObjectnessBasedSaliencyImageRequest()
        let requests: [VNRequest] = [faces, labels, objects]
        // Graphics work is refused while the app runs in the background, and in the simulator.
        for request in requests {
            for (stage, devices) in (try? request.supportedComputeStageDevices) ?? [:] {
                for case .cpu(let processor) in devices { request.setComputeDevice(.cpu(processor), for: stage) }
            }
        }
        guard (try? VNImageRequestHandler(data: data).perform(requests)) != nil,
              let found = faces.results, let names = labels.results else { return nil }
        if names.contains(where: { $0.identifier == "dog" && $0.confidence > 0.2 }) { return .everything }
        let things = (objects.results?.first?.salientObjects ?? []).map(\.boundingBox)
        let middleY = things.isEmpty ? nil : Double(1 - things.dropFirst().reduce(things[0]) { $0.union($1) }.midY)
        let boxes = found.map(\.boundingBox)
        guard !boxes.isEmpty else { return .none(middleY: middleY) }
        return FaceBox(
            x0: max(0, boxes.map { $0.minX - 0.15 * $0.width }.min() ?? 0),
            y0: max(0, boxes.map { 1 - $0.maxY - 0.45 * $0.height }.min() ?? 0),
            x1: min(1, boxes.map { $0.maxX + 0.15 * $0.width }.max() ?? 1),
            y1: min(1, boxes.map { 1 - $0.minY + 0.2 * $0.height }.max() ?? 1),
            middleY: middleY
        )
    }
}
