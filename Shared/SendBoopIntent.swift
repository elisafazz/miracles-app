import AppIntents
import WidgetKit

nonisolated struct SendBoopIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Send a boop"
    static let isDiscoverable = false

    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    @Parameter(title: "Boop") var message: String

    init() {}

    init(message: String) {
        self.message = message
    }

    func perform() async throws -> some IntentResult {
        await WidgetBoopSender.send(message)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetPhotoStore.widgetKind)
        return .result()
    }
}
