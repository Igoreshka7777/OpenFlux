import Foundation

/// Per-start credentials passed through NetworkExtension's start options only.
/// Never put this payload in providerConfiguration, diagnostics or backups.
enum VKSessionHandoff {
    static let optionKey = "openflux.vk.session.v1"
    static let maximumAge: TimeInterval = 120
    private static let maximumSize = 65_536

    struct Session: Codable {
        let cookieHeader: String
        let expiry: Date
        let issuedAt: Date
        let attempt: String
        let subscription: String
    }

    static func make(cookieHeader: String, expiry: Date, attempt: String, subscription: String,
                     now: Date = Date()) -> [String: NSObject]? {
        let session = Session(cookieHeader: cookieHeader, expiry: expiry, issuedAt: now, attempt: attempt, subscription: subscription)
        guard valid(session, attempt: attempt, subscription: subscription, now: now),
              let data = try? JSONEncoder().encode(session), data.count <= maximumSize else { return nil }
        return [optionKey: data as NSData]
    }

    static func read(_ options: [String: NSObject]?, attempt: String, subscription: String,
                     now: Date = Date()) -> Session? {
        guard let data = options?[optionKey] as? Data, data.count <= maximumSize,
              let session = try? JSONDecoder().decode(Session.self, from: data),
              valid(session, attempt: attempt, subscription: subscription, now: now) else { return nil }
        return session
    }

    private static func valid(_ session: Session, attempt: String, subscription: String, now: Date) -> Bool {
        let age = now.timeIntervalSince(session.issuedAt)
        return !attempt.isEmpty && session.attempt == attempt
            && !subscription.isEmpty && session.subscription == subscription
            && session.expiry > now && age >= -5 && age <= maximumAge
            && !session.cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !session.cookieHeader.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
    }
}
