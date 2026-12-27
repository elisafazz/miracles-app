import Foundation
import UIKit

private struct NtfyEvent: Codable {
    let id: String
    let time: Int
    let event: String
    let title: String?
    let message: String
    let tags: [String]?
}

final class BoopService: @unchecked Sendable {
    static let shared = BoopService()
    private init() {}

    private let baseURL = BoopSender.server
    private let topic = Constants.Boop.topic
    private let lastCheckKey = "miracles_boop_last_check"
    private let handledKey = "miracles_boop_handled"
    private let lookback = 24 * 3600
    private let overlap = 300
    private let lock = NSLock()

    // MARK: - Send

    func send(message: String, notificationTitle: String? = nil) async throws {
        try await BoopSender.send(message: message, title: notificationTitle ?? BoopSender.title)
    }

    // MARK: - Receive (foreground polling)

    /// True once per boop, also after it was read or cleared from the inbox.
    private func claim(_ event: NtfyEvent) -> Bool {
        lock.withLock {
            let defaults = UserDefaults.standard
            var handled = defaults.dictionary(forKey: handledKey) as? [String: Int] ?? [:]
            guard handled[event.id] == nil else { return false }
            let oldest = Int(Date().timeIntervalSince1970) - 2 * lookback
            handled = handled.filter { $0.value > oldest }
            handled[event.id] = event.time
            defaults.set(handled, forKey: handledKey)
            return true
        }
    }

    /// Fills the inbox silently: only the push rings.
    func checkForBoops() async {
        let lastCheck = UserDefaults.standard.integer(forKey: lastCheckKey)
        let now = Int(Date().timeIntervalSince1970)

        // First launch: just record timestamp, no history to check
        guard lastCheck > 0 else {
            UserDefaults.standard.set(now, forKey: lastCheckKey)
            return
        }

        // Without poll=1 ntfy keeps the connection open and the request never ends.
        let since = max(lastCheck, now - lookback)
        guard let url = URL(string: "\(baseURL)/\(topic)/json?poll=1&since=\(since)") else { return }
        var pollReq = URLRequest(url: url)
        pollReq.timeoutInterval = 10
        guard let (data, response) = try? await URLSession.shared.data(for: pollReq),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return }
        // ntfy can store a boop a little after its own time, so the next check looks back over this one.
        UserDefaults.standard.set(now - overlap, forKey: lastCheckKey)

        let lines = String(data: data, encoding: .utf8)?
            .components(separatedBy: "\n")
            .filter { !$0.isEmpty } ?? []

        let deviceTag = BoopSender.deviceTag
        for line in lines {
            guard
                let lineData = line.data(using: .utf8),
                let event = try? JSONDecoder().decode(NtfyEvent.self, from: lineData),
                event.event == "message"
            else { continue }

            // Skip boops sent from this device
            if (event.tags ?? []).contains(deviceTag) { continue }
            guard claim(event) else { continue }

            let rawTitle = (event.title ?? "").trimmingCharacters(in: .whitespaces)
            let title = rawTitle.isEmpty ? "Boop 💛" : rawTitle
            NotificationInboxService.shared.append(
                id: "miracles-boop-\(event.id)",
                type: .boop,
                title: title,
                subtitle: event.message,
                timestamp: Date(timeIntervalSince1970: TimeInterval(event.time))
            )
        }
    }
}
