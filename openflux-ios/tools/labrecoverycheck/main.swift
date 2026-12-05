import Foundation
precondition(LabRecoveryPolicy.retryDelay(attempt: 0) == 1)
precondition(LabRecoveryPolicy.retryDelay(attempt: 100) == 30)
precondition(LabRecoveryPolicy.retryDelay(attempt: -10) == 1)
precondition(!LabRecoveryPolicy.restartAfterFailedChecks(failures: 2, received: 0, previous: 0, wanted: true, sinceRestart: 120))
precondition(!LabRecoveryPolicy.restartAfterFailedChecks(failures: 5, received: 100, previous: 0, wanted: true, sinceRestart: 120))
precondition(!LabRecoveryPolicy.restartAfterFailedChecks(failures: 5, received: 0, previous: 0, wanted: false, sinceRestart: 120))
precondition(!LabRecoveryPolicy.restartAfterFailedChecks(failures: 5, received: 0, previous: 0, wanted: true, sinceRestart: 30))
precondition(LabRecoveryPolicy.restartAfterFailedChecks(failures: 3, received: 0, previous: 0, wanted: true, sinceRestart: 120))
print("Lab recovery: 8 boundary checks passed")

var intent = LabRecoveryIntent()
let first = UUID(), second = UUID()
intent.begin(for: first)
precondition(!intent.canRecover) // First start and failed first start never retry.
intent.begin(for: first)
precondition(!intent.canRecover)
intent.connected()
precondition(intent.canRecover) // A later disconnect may recover.
intent.begin(for: first)
precondition(intent.canRecover) // Keep recovery armed through retry failures.
intent.begin(for: second)
precondition(!intent.canRecover) // A different server must connect first.
intent.connected()
precondition(intent.canRecover)
intent.begin(for: nil)
precondition(!intent.canRecover) // Manual disconnect cancels recovery.
intent.connected()
precondition(!intent.canRecover) // Late notification cannot undo manual stop.
intent.begin(for: second)
precondition(!intent.canRecover)
print("Recovery intent: 9 startup/disconnect transitions passed")
