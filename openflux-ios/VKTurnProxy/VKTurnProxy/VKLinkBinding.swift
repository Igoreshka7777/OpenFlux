import Foundation
import CryptoKit

enum VKLinkBinding {
    static func key(_ password: String) -> String? {
        guard password.count >= 16 else { return nil }
        return SHA256.hash(data: Data(("openflux-vk-link-v1:" + password).utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
