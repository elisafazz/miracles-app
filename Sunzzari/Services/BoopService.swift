import Foundation
import UIKit
import UserNotifications

enum BoopError: Error {
    case sendFailed
}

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

    private let baseURL = "https://ntfy.sh"
    private let topic = Constants.Boop.topic
    private let lastCheckKey = "miracles_boop_last_check"
    private let handledKey = "miracles_boop_handled"
    private let lookback = 24 * 3600
    private let bannerWindow = 3600
    private let lock = NSLock()
    private var opened: Set<String> = []

    /// Stable 6-char device tag used to filter out own sent messages
    private var deviceTag: String {
        let raw = UIDevice.current.identifierForVendor?.uuidString
            .replacingOccurrences(of: "-", with: "").lowercased() ?? "unknown"
        return String(raw.prefix(6))
    }

    // MARK: - Send

    func send(message: String, notificationTitle: String? = nil) async throws {
        let title = notificationTitle ?? boopTitle
        try await post(message: message, title: title)
        // APNs push for instant delivery (ntfy above is the fallback for polling)
        await StatusService.shared.sendPush(title: title, body: message)
    }

    var boopTitle: String {
        "Boop from \(AppIdentity.current?.displayName ?? "Someone") \(HomeBoops.heart)"
    }

    func post(message: String, title: String) async throws {
        guard let url = URL(string: "\(baseURL)/\(topic)") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(title, forHTTPHeaderField: "X-Title")
        req.setValue("high", forHTTPHeaderField: "X-Priority")
        req.setValue("boop,\(deviceTag)", forHTTPHeaderField: "X-Tags")
        req.httpBody = message.data(using: .utf8)
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw BoopError.sendFailed
        }
    }

    // MARK: - Receive (foreground polling)

    /// A tapped push leaves the delivered list, so it is remembered here instead.
    func markOpened(title: String, body: String) {
        lock.withLock { _ = opened.insert(pushKey(title: title, body: body)) }
    }

    /// iOS drops emoji from the X-Title header, so the ntfy copy of a title lacks what its push has.
    private func pushKey(title: String, body: String) -> String {
        title.filter { $0.isASCII && ($0.isLetter || $0.isNumber) } + "\n" + body
    }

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

    func checkForBoops(showsBanner: Bool = true) async {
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
        UserDefaults.standard.set(now, forKey: lastCheckKey)

        let lines = String(data: data, encoding: .utf8)?
            .components(separatedBy: "\n")
            .filter { !$0.isEmpty } ?? []
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
            .map { pushKey(title: $0.request.content.title, body: $0.request.content.body) }
        let shown = lock.withLock { opened }.union(delivered)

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
            let inboxID = "miracles-boop-\(event.id)"
            NotificationInboxService.shared.append(
                id: inboxID,
                type: .boop,
                title: title,
                subtitle: event.message,
                timestamp: Date(timeIntervalSince1970: TimeInterval(event.time))
            )

            guard showsBanner, now - event.time <= bannerWindow,
                  !shown.contains(pushKey(title: title, body: event.message)) else { continue }
            let currentBadge = await UIApplication.shared.applicationIconBadgeNumber
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = event.message
            content.sound = .default
            content.badge = NSNumber(value: currentBadge + 1)
            let req = UNNotificationRequest(
                identifier: inboxID,
                content: content,
                trigger: nil // deliver immediately
            )
            try? await UNUserNotificationCenter.current().add(req)
        }
    }
}
