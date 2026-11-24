import Foundation

/// Always describe the installed binary, never the latest available download.
enum OpenFluxAppVersion {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }
    static var display: String { "OpenFlux \(version) · \(build)" }
}
