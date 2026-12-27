import Foundation
import UIKit

enum BoopSender {
    static let server = "https://ntfy.sh"

    private static let tagKey = "boopDeviceTag"
    private static var shared: UserDefaults? { UserDefaults(suiteName: WidgetPhotoStore.groupID) }

    @MainActor private static var ownTag: String? {
        guard let id = UIDevice.current.identifierForVendor?.uuidString else { return nil }
        return String(id.replacingOccurrences(of: "-", with: "").lowercased().prefix(6))
    }

    /// Stable 6-char device tag used to filter out own sent messages. The widget sends with the app's.
    @MainActor static var deviceTag: String {
        shared?.string(forKey: tagKey) ?? ownTag ?? "unknow"
    }

    @MainActor static func shareDeviceTag() {
        guard let tag = ownTag else { return }
        shared?.set(tag, forKey: tagKey)
    }

    static var title: String {
        "Boop from \(AppIdentity.current?.displayName ?? "Someone") \(HomeBoops.heart)"
    }

    static func post(message: String, title: String) async throws {
        guard let url = URL(string: "\(server)/\(Constants.Boop.topic)") else { return }
        let tag = await MainActor.run { deviceTag }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(title, forHTTPHeaderField: "X-Title")
        req.setValue("high", forHTTPHeaderField: "X-Priority")
        req.setValue("boop,\(tag)", forHTTPHeaderField: "X-Tags")
        req.httpBody = message.data(using: .utf8)
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw BoopError.sendFailed
        }
    }

    static func send(message: String, title: String) async throws {
        try await post(message: message, title: title)
        // APNs push for instant delivery (ntfy above is the fallback for polling)
        await PushSender.send(title: title, body: message)
    }

    @MainActor private static var sending: [String: Task<Void, Never>] = [:]

    /// One boop per tap: a second tap joins the first, also while the button still says "Sent".
    @MainActor static func tap(_ message: String) async {
        if let first = sending[message] { return await first.value }
        if let last = BoopStatus.recent(at: .now), last.message == message, last.outcome == .sent { return }
        let task = Task { @MainActor in
            let outcome = await outcome(of: message)
            BoopStatus(message: message, outcome: outcome, date: .now).save()
            sending[message] = nil
        }
        sending[message] = task
        await task.value
    }

    private static func outcome(of message: String) async -> BoopStatus.Outcome {
        // Without an identity, ntfy would still get the boop, from "Someone".
        guard AppIdentity.current != nil else { return .noIdentity }
        let title = title
        let post = Task { try await post(message: message, title: title) }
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
        // A widget gets no time after the tap ends, so the notifications go out first, within 8 seconds.
        let push = Task { await PushSender.send(title: title, body: message) }
        let pushLimit = Task {
            try await Task.sleep(for: .seconds(8))
            push.cancel()
        }
        await push.value
        pushLimit.cancel()
        return .sent
    }
}

enum BoopError: Error {
    case sendFailed
}

extension MiraclesPerson {
    var statusPageID: String {
        switch self {
        case .elisa:  return Constants.Status.elisaPageID
        case .mom:    return Constants.Status.momPageID
        case .sister: return Constants.Status.sisterPageID
        }
    }
}

enum PushSender {
    /// Send an APNs push to the other 2 family members' devices via the Vercel backend.
    /// Sends are run in parallel; failures on one recipient do not block the other.
    /// Skips empty page IDs so a not-yet-configured page does not get a request.
    static func send(title: String, body: String) async {
        guard let me = AppIdentity.current else { return }
        let all: [MiraclesPerson] = [.elisa, .mom, .sister]
        let recipients = all.filter { $0 != me }.map(\.statusPageID).filter { !$0.isEmpty }
        guard !recipients.isEmpty else { return }

        await withTaskGroup(of: Void.self) { group in
            for pageID in recipients {
                group.addTask { await send(to: pageID, title: title, body: body) }
            }
        }
    }

    private static func send(to pageID: String, title: String, body: String) async {
        guard let token = await deviceToken(pageID: pageID), !token.isEmpty else { return }
        guard let url = URL(string: Constants.Status.pushEndpoint) else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // TODO(miracles-phase-5): miracles-backend may rename this header to X-Miracles-Secret. Coordinate with backend repo before deploy.
        req.setValue(Constants.Status.pushSecret, forHTTPHeaderField: "X-Sunzzari-Secret")
        let payload: [String: String] = ["title": title, "body": body, "deviceToken": token]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        _ = try? await URLSession.shared.data(for: req)
    }

    private static func deviceToken(pageID: String) async -> String? {
        guard let url = URL(string: "https://api.notion.com/v1/pages/\(pageID)") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(Constants.Notion.token)", forHTTPHeaderField: "Authorization")
        req.setValue(Constants.Notion.version, forHTTPHeaderField: "Notion-Version")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let props = json["properties"] as? [String: Any],
              let rtArr = (props["DeviceToken"] as? [String: Any])?["rich_text"] as? [[String: Any]]
        else { return nil }
        return rtArr.compactMap { $0["plain_text"] as? String }.joined()
    }
}
