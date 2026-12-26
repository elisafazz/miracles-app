import SwiftUI
import UIKit
import WidgetKit

struct PhotoEntry: TimelineEntry {
    enum Content {
        case photo(UIImage, faces: FaceBox?, date: String?)
        case message(String)
    }

    var date: Date
    let content: Content
    var boop: BoopStatus?
}

struct PhotoProvider: TimelineProvider {
    private let schedule = PhotoSchedule()

    func placeholder(in context: Context) -> PhotoEntry {
        PhotoEntry(date: .now, content: .message(""))
    }

    func getSnapshot(in context: Context, completion: @escaping (PhotoEntry) -> Void) {
        Task {
            completion(await entries(days: schedule.days(from: .now, count: 1)).entries[0])
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhotoEntry>) -> Void) {
        Task {
            let days = schedule.days(from: .now, count: 3)
            let (entries, complete) = await entries(days: days)
            completion(Timeline(entries: entries, policy: .after(complete ? days[1] : .now + 900)))
        }
    }

    private func entries(days: [Date]) async -> (entries: [PhotoEntry], complete: Bool) {
        let boop = BoopStatus.recent(at: days[0])
        guard let photos = WidgetPhotoStore.load(), !photos.isEmpty else {
            let text = WidgetPhotoStore.load() == nil ? "Open Miracles to load the photos" : "Add photos in Miracles"
            return (withBoop(boop, PhotoEntry(date: days[0], content: .message(text)), before: .distantFuture), true)
        }

        let picks = days.compactMap { schedule.pick(on: $0, in: photos) }
        await PhotoFiles.download(picks)
        var result: [PhotoEntry] = []
        for (index, day) in days.enumerated() {
            let shown = PhotoFiles.isSaved(picks[index]) ? picks[index] : photos.first(where: PhotoFiles.isSaved)
            let entry = PhotoEntry(date: day, content: content(shown))
            let next = index + 1 < days.count ? days[index + 1] : .distantFuture
            result += index == 0 ? withBoop(boop, entry, before: next) : [entry]
        }
        return (result, picks.allSatisfy(PhotoFiles.isSaved))
    }

    private func content(_ photo: WidgetPhoto?) -> PhotoEntry.Content {
        guard let photo, let image = PhotoFiles.image(photo) else { return .message("Photos load when you are online") }
        let date = photo.day.flatMap(schedule.date(fromDay:))?.formatted(.dateTime.month(.wide).day().year())
        return .photo(image, faces: photo.faces, date: date)
    }

    private func withBoop(_ boop: BoopStatus?, _ entry: PhotoEntry, before next: Date) -> [PhotoEntry] {
        guard let boop else { return [entry] }
        var answered = entry
        answered.boop = boop
        guard boop.visibleUntil < next else { return [answered] }
        var after = entry
        after.date = boop.visibleUntil
        return [answered, after]
    }
}

struct PhotoWidget: Widget {
    private static var sizes: [WidgetFamily] {
        if #available(iOS 27.0, *) { return [.systemExtraLargePortrait] }
        return []
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetPhotoStore.widgetKind, provider: PhotoProvider()) { entry in
            PhotoWidgetView(entry: entry)
                .containerBackground(Color.miraclesBackground, for: .widget)
        }
        .configurationDisplayName("Our photos")
        .description("A family photo each day, and boops.")
        .supportedFamilies(Self.sizes)
        .contentMarginsDisabled()
    }
}

@main
struct PhotoWidgetBundle: WidgetBundle {
    var body: some Widget {
        PhotoWidget()
    }
}
