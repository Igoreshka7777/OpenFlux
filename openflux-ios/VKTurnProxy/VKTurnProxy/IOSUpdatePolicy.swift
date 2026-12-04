import Foundation

struct IOSUpdateConnectionIntent: Codable {
    let build: Int
    let serverID: UUID
    let created: TimeInterval
    private static let key = "openflux-update-connection-intent-v1"

    static func remember(build: Int, serverID: UUID, defaults: UserDefaults = .standard, now: TimeInterval = Date().timeIntervalSince1970) {
        let value = Self(build: build, serverID: serverID, created: now)
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
    static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    static func takeAfterUpdate(build: Int, serverID: UUID, defaults: UserDefaults = .standard, now: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        guard let data = defaults.data(forKey: key), let intent = try? JSONDecoder().decode(Self.self, from: data) else { return false }
        guard build != intent.build else { return false }
        clear(defaults: defaults) // One attempt, never a reconnect loop.
        return build > intent.build && intent.build > 0 && intent.serverID == serverID && now >= intent.created && now - intent.created <= 86400
    }
}

struct IOSUpdatePolicy: Codable, Equatable {
    let schema: Int
    let applicationID: String
    let latestBuild: Int
    let minimumBuild: Int
    let message: String
    enum CodingKeys: String, CodingKey {
        case schema, message
        case applicationID = "application_id", latestBuild = "latest_build", minimumBuild = "minimum_build"
    }
    var valid: Bool {
        schema == 1 && applicationID == "org.igoreshka7777.openflux.lab" && latestBuild > 0 &&
        minimumBuild >= 0 && minimumBuild <= latestBuild && latestBuild < 10000000 && message.count <= 1000
    }
    func required(for build: Int) -> Bool { valid && build > 0 && build < minimumBuild }
    func available(for build: Int) -> Bool { valid && build > 0 && build < latestBuild }
}

enum IOSCheckoutRequest {
    static func make(password: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://158.160.129.197/checkout/app")!)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        request.httpBody = Data(("password=" + (password.addingPercentEncoding(withAllowedCharacters: safe) ?? "")).utf8)
        return request
    }
}

private final class IOSUpdateRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

enum IOSUpdateAPI {
    private struct DeliveryStatus: Decodable {
        let ready: Bool
        let version: String
        let install_url: String?
    }
    static var build: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }
    private static var defaults: UserDefaults { UserDefaults(suiteName: "group.org.igoreshka7777.openflux.lab") ?? .standard }
    private static let key = "openflux-ios-update-policy-v1"
    private static let session = URLSession(configuration: .ephemeral, delegate: IOSUpdateRedirectPolicy(), delegateQueue: nil)
    static var cached: IOSUpdatePolicy? {
        guard let data = defaults.data(forKey: key), let policy = try? JSONDecoder().decode(IOSUpdatePolicy.self, from: data), policy.valid else { return nil }
        return policy
    }
    static func installationURL(_ raw: String?) -> URL {
        if let raw = raw, let url = URL(string: raw), url.scheme == "https", ["open-flux.ru", "openfluxvpn.ru", "158.160.129.197"].contains(url.host ?? ""),
           url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil,
           url.path.range(of: "^/ios/update/[A-Za-z0-9_-]{43}$", options: .regularExpression) != nil { return url }
        return URL(string: "https://158.160.129.197/ios")!
    }
    static func cabinetURL(_ raw: String?) -> URL {
        let personal = installationURL(raw)
        guard personal.path.hasPrefix("/ios/update/") else { return URL(string: "https://158.160.129.197/account#applications")! }
        return URL(string: "https://158.160.129.197/ios/account/" + personal.lastPathComponent)!
    }
    static func validatedInstallURL(_ raw: String?) -> URL? {
        guard let raw, let parts = URLComponents(string: raw), parts.scheme == "itms-services",
              (parts.host ?? "").isEmpty, parts.path.isEmpty, parts.fragment == nil,
              parts.user == nil, parts.password == nil, parts.port == nil,
              let items = parts.queryItems, items.count == 2,
              items.filter({ $0.name == "action" && $0.value == "download-manifest" }).count == 1,
              let manifest = items.first(where: { $0.name == "url" })?.value,
              let url = URL(string: manifest), url.scheme == "https", ["open-flux.ru", "openfluxvpn.ru", "158.160.129.197"].contains(url.host ?? ""),
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil,
              url.path.range(of: "^/ios/install/[A-Za-z0-9_-]{43}/manifest\\.plist$", options: .regularExpression) != nil
        else { return nil }
        return parts.url
    }
    struct NativeUpdateStatus: Decodable {
        let ready: Bool
        let version: String
        let install_url: String?
        let state: String?
        let attention: Bool?
        var installation: URL? {
            guard ready, let number = Int(version), number > IOSUpdateAPI.build,
                  number >= (IOSUpdateAPI.cached?.latestBuild ?? 0) else { return nil }
            return IOSUpdateAPI.validatedInstallURL(install_url)
        }
    }
    enum AccountUpdateError: LocalizedError {
        case binding, authentication, server
        var errorDescription: String? {
            switch self {
            case .binding: return "Привяжите этот iPhone к текущей подписке через значок личного кабинета."
            case .authentication: return "Ссылка подключения не найдена. Проверьте её в настройках."
            case .server: return "Не удалось проверить кабинет. Проверьте интернет и повторите."
            }
        }
    }
    static func authorizeDeviceUpdate(password: String, personalURL: URL) async throws -> String {
        guard !password.isEmpty, password.utf8.count <= 2048,
              !password.contains("\r"), !password.contains("\n"),
              installationURL(personalURL.absoluteString) == personalURL,
              personalURL.path.hasPrefix("/ios/update/") else { throw AccountUpdateError.binding }
        var request = URLRequest(url: URL(string: "https://158.160.129.197/api/client/ios/update")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("Bearer " + password, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["device_token": personalURL.lastPathComponent])
        let (data,response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode
        if code == 409 || code == 403 { throw AccountUpdateError.binding }
        if code == 401 { throw AccountUpdateError.authentication }
        struct Ticket: Decodable { let handoff: String }
        guard code == 200, data.count < 16384, let ticket = try? JSONDecoder().decode(Ticket.self, from: data),
              !ticket.handoff.isEmpty, ticket.handoff.count <= 4096 else { throw AccountUpdateError.server }
        return ticket.handoff
    }
    static func nativeUpdateStatus(handoff: String) async throws -> NativeUpdateStatus {
        var request = URLRequest(url: URL(string: "https://158.160.129.197/ios/native-update/status")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["handoff": handoff])
        let (data,response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 16384 else { throw AccountUpdateError.server }
        return try JSONDecoder().decode(NativeUpdateStatus.self, from: data)
    }
    static func updateTransportURL(_ validatedPersonalURL: URL) -> URL {
        var parts = URLComponents(url: validatedPersonalURL, resolvingAgainstBaseURL: false)!
        parts.host = "158.160.129.197"
        return parts.url!
    }
    static func readyInstallationURL(_ personalURL: URL) async -> URL? {
        guard installationURL(personalURL.absoluteString) == personalURL,
              personalURL.path.hasPrefix("/ios/update/") else { return nil }
        var request = URLRequest(url: updateTransportURL(personalURL).appendingPathComponent("status"))
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await session.data(for: request)
            guard !Task.isCancelled, (response as? HTTPURLResponse)?.statusCode == 200, data.count < 16384,
                  let status = try? JSONDecoder().decode(DeliveryStatus.self, from: data), status.ready,
                  let version = Int(status.version), version > build, version < 10000000,
                  version >= (cached?.latestBuild ?? 0) else { return nil }
            return validatedInstallURL(status.install_url)
        } catch { return nil }
    }
    static func fetch(force: Bool = false) async -> IOSUpdatePolicy? {
        if !force && Date().timeIntervalSince1970 - defaults.double(forKey: key + "-checked") < 60 { return cached }
        var request = URLRequest(url: URL(string: "https://158.160.129.197/ios/updates/policy")!)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await session.data(for: request)
            guard !Task.isCancelled, (response as? HTTPURLResponse)?.statusCode == 200, data.count < 16384,
                  let policy = try? JSONDecoder().decode(IOSUpdatePolicy.self, from: data), policy.valid else { return cached }
            defaults.set(data, forKey: key)
            defaults.set(Date().timeIntervalSince1970, forKey: key + "-checked")
            return policy
        } catch { return cached }
    }
}

// This preference hides optional reminders across releases and app restarts.
enum IOSUpdatePromptPreference {
    private static let key = "openflux-update-prompts-disabled"
    static func disabled(defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: key) }
    static func disable(defaults: UserDefaults = .standard) { defaults.set(true, forKey: key) }
    static func shouldShow(required: Bool, available: Bool, deferred: Bool, disabled: Bool) -> Bool {
        required || (available && !deferred && !disabled)
    }
}
