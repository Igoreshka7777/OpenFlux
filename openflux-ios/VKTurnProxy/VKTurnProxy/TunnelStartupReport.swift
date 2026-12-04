import Foundation
import Security

// Small, credential-free checkpoints. App Group and provider IPC are not required.
enum TunnelStartupReport {
    struct Record: Codable {
        let attempt: String
        let phase: String
        let timestamp: TimeInterval
    }
    private static func query() -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "org.openflux.startup-diagnostic",
            kSecAttrAccount as String: "latest"]
        let e = AppEntitlements.current
        if let team = e.effectiveTeam {
            let group = team + ".org.igoreshka7777.openflux.lab.shared"
            if e.keychainAccessGroups.contains(group) { q[kSecAttrAccessGroup as String] = group }
        }
        return q
    }
    static func write(attempt: String, phase: String) {
        guard UUID(uuidString: attempt) != nil,
              let data = try? JSONEncoder().encode(Record(attempt: attempt, phase: String(phase.prefix(600)), timestamp: Date().timeIntervalSince1970)) else { return }
        let attrs: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        let status = SecItemUpdate(query() as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var add = query(); attrs.forEach { add[$0.key] = $0.value }
            SecItemAdd(add as CFDictionary, nil)
        }
    }
    static func read(attempt: String) -> Record? {
        var q = query(); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let record = try? JSONDecoder().decode(Record.self, from: data),
              record.attempt == attempt else { return nil }
        return record
    }
}
