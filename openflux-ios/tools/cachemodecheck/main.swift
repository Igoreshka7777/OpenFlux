import Foundation
func check(_ value: Bool, _ message: String) { if !value { fatalError(message) } }
var resets = 0
struct Denied: Error {}
let unavailable = AuthModeCacheGuard.run(last: "anon", current: "cookie", persistentCacheEnabled: false) { resets += 1; throw Denied() }
check(unavailable.outcome == .unchanged && unavailable.marker == nil && resets == 0, "Unavailable container must not block a nonpersistent session or change its marker")
let restored = AuthModeCacheGuard.run(last: "anon", current: "cookie") { resets += 1; throw Denied() }
if case .blocked = restored.outcome {} else { fatalError("Restored container must not bypass reset failures") }
check(restored.marker == nil && resets == 1, "Failed reset must keep old marker")
let cleared = AuthModeCacheGuard.run(last: "anon", current: "cookie") { resets += 1 }
check(cleared.outcome == .cleared && cleared.marker == "cookie" && resets == 2, "Successful reset can advance marker")
print("Cache mode recovery checks passed")
