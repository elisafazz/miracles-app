import UIKit

enum WidgetBoopSender {
    private static var sending: [String: Task<Void, Never>] = [:]

    /// One boop per tap: a second tap joins the first, also while the button still says "Sent".
    static func send(_ message: String) async {
        if let first = sending[message] { return await first.value }
        if let last = BoopStatus.recent(at: .now), last.message == message, last.outcome == .sent { return }
        let task = Task {
            let outcome = await post(message)
            BoopStatus(message: message, outcome: outcome, date: .now).save()
            sending[message] = nil
        }
        sending[message] = task
        await task.value
    }

    private static func post(_ message: String) async -> BoopStatus.Outcome {
        // Without an identity, ntfy would still get the boop, from "Someone".
        guard AppIdentity.current != nil else { return .noIdentity }
        let title = BoopService.shared.boopTitle
        let post = Task { try await BoopService.shared.post(message: message, title: title) }
        let limit = Task {
            try await Task.sleep(for: .seconds(10))
            post.cancel()
        }
        defer { limit.cancel() }
        do {
            try await post.value
        } catch {
            return .failed
        }
        push(message, title: title)
        return .sent
    }

    /// The boop is out, so the button answers now. The notifications finish in the background.
    private static func push(_ message: String, title: String) {
        let push = Task { await StatusService.shared.sendPush(title: title, body: message) }
        let background = UIApplication.shared.beginBackgroundTask { push.cancel() }
        Task {
            await push.value
            UIApplication.shared.endBackgroundTask(background)
        }
    }
}
