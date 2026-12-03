import Foundation

enum VKLoginCookies {
    struct Session { let header: String; let expiry: Date }
    static func session(from cookies: [HTTPCookie], now: Date = Date()) -> Session? {
        let fallback = now.addingTimeInterval(30 * 24 * 3600)
        func usable(_ c: HTTPCookie) -> Bool {
            !c.value.isEmpty && !c.value.contains("\r") && !c.value.contains("\n") &&
                !c.value.contains(";") && (c.expiresDate ?? fallback) > now
        }
        func belongs(_ cookie: HTTPCookie, to domain: String) -> Bool {
            let host = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return host == domain || host.hasSuffix("." + domain)
        }
        // Prefer a complete family, while preserving VK's cross-domain migration.
        for family in ["vk.ru", "vk.com"] {
            let session = cookies.filter {
                $0.name == "remixsid" && belongs($0, to: family) && usable($0)
            }.max { ($0.expiresDate ?? fallback) < ($1.expiresDate ?? fallback) }
            let auth = cookies.filter {
                $0.name == "p" && belongs($0, to: "login." + family) && usable($0)
            }.max { ($0.expiresDate ?? fallback) < ($1.expiresDate ?? fallback) }
            if let session, let auth {
                return Session(header: "remixsid=\(session.value); p=\(auth.value)",
                    expiry: min(session.expiresDate ?? fallback, auth.expiresDate ?? fallback))
            }
        }
        let sessions = cookies.filter { $0.name == "remixsid" && usable($0) && (belongs($0, to: "vk.ru") || belongs($0, to: "vk.com")) }
        let auths = cookies.filter { $0.name == "p" && usable($0) && (belongs($0, to: "login.vk.ru") || belongs($0, to: "login.vk.com")) }
        if sessions.count == 1, auths.count == 1 {
            return Session(header: "remixsid=\(sessions[0].value); p=\(auths[0].value)",
                expiry: min(sessions[0].expiresDate ?? fallback, auths[0].expiresDate ?? fallback))
        }
        return nil
    }
}
