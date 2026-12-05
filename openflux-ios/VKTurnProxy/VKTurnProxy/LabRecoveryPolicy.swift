import Foundation

/// Recovery belongs to a successfully established connection, not a pending start.
struct LabRecoveryIntent {
    private(set) var serverID: UUID?
    private(set) var hasConnected = false
    var canRecover: Bool { serverID != nil && hasConnected }

    mutating func begin(for server: UUID?) {
        if server == nil || server != serverID { hasConnected = false }
        serverID = server
    }

    mutating func connected() {
        guard serverID != nil else { return }
        hasConnected = true
    }
}

enum LabRecoveryPolicy {
    static func retryDelay(attempt: Int) -> TimeInterval {
        min(30, pow(2, Double(max(0, min(attempt, 5)))))
    }
    static func restartAfterFailedChecks(failures: Int, received: Int64, previous: Int64,
                                        wanted: Bool, sinceRestart: TimeInterval) -> Bool {
        failures >= 3 && received <= previous && wanted && sinceRestart > 60
    }
}
