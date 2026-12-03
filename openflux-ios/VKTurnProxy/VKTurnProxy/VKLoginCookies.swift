import Foundation

enum VKLoginCookies {
    struct Session { let header: String; let expiry: Date }
    static func session(from cookies: [HTTPCookie], now: Date = Date()) -> Session? {
        let fallback = now.addingTimeInterval(30 * 24 * 3600)
        func usable(_ c: HTTPCookie) -> Bool {
            !c.value.isEmpty && !c.value.contains("\r") && !c.value.contains("\n") &&
                !c.value.contains(";") && (c.expiresDate ?? fallback) > now
        }
        // Do not mix the session of one domain family with the token of another.
        for family in ["vk.ru", "vk.com"] {
            let session = cookies.filter {
                $0.name == "remixsid" && $0.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")) == family && usable($0)
            }.max { ($0.expiresDate ?? fallback) < ($1.expiresDate ?? fallback) }
            let auth = cookies.filter {
                $0.name == "p" && $0.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")) == "login." + family && usable($0)
            }.max { ($0.expiresDate ?? fallback) < ($1.expiresDate ?? fallback) }
            if let session, let auth {
                return Session(header: "remixsid=\(session.value); p=\(auth.value)",
                    expiry: min(session.expiresDate ?? fallback, auth.expiresDate ?? fallback))
            }
        }
        return nil
    }
}
