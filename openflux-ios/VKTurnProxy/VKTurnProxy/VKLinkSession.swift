import Foundation

enum VKLinkSession {
    static func load(_ password: String) -> VKCookieStore.Stored? {
        guard let scope = VKLinkBinding.key(password), let value = VKCookieStore.load(scope: scope),
              value.expiry > Date(), !value.cookieHeader.isEmpty,
              !value.cookieHeader.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else { return nil }
        return value
    }
    static func save(_ password: String, cookie: String, expiry: Date) -> Bool {
        guard let scope = VKLinkBinding.key(password) else { return false }
        return VKCookieStore.save(cookieHeader: cookie, expiry: expiry, scope: scope)
    }
    static func delete(_ password: String) {
        guard let scope = VKLinkBinding.key(password) else { return }
        VKCookieStore.delete(scope: scope)
    }
}
