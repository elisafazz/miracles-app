import AppIntents
import WidgetKit

nonisolated struct SendBoopIntent: AppIntent {
    static let title: LocalizedStringResource = "Send a boop"
    static let isDiscoverable = false

    @Parameter(title: "Boop") var message: String

    init() {}

    init(message: String) {
        self.message = message
    }

    func perform() async throws -> some IntentResult {
        await BoopSender.tap(message)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetPhotoStore.widgetKind)
        return .result()
    }
}
