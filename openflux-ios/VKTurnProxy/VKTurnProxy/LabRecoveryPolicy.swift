import Foundation

enum LabRecoveryPolicy {
    static func retryDelay(attempt: Int) -> TimeInterval {
        min(30, pow(2, Double(max(0, min(attempt, 5)))))
    }
    static func restartAfterFailedChecks(failures: Int, received: Int64, previous: Int64,
                                        wanted: Bool, sinceRestart: TimeInterval) -> Bool {
        failures >= 3 && received <= previous && wanted && sinceRestart > 60
    }
}
