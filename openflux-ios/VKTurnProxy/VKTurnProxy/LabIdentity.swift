import Foundation

enum LabIdentity {
    static var device: String {
        if let value = UserDefaults.standard.string(forKey: "lab.device.v1"), UUID(uuidString: value) != nil { return value }
        let value = UUID().uuidString
        UserDefaults.standard.set(value, forKey: "lab.device.v1")
        return value
    }
    static var session = UUID().uuidString
    static func configure(_ password: String) {
        password.withCString { p in device.withCString { d in session.withCString { s in wgSetVKServerLab(p, d, s) } } }
    }
}
