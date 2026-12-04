import Foundation

let now = Date(timeIntervalSince1970: 1_800_000_000)
let expiry = now.addingTimeInterval(3600)
let attempt = "test-start-1"
let options = VKSessionHandoff.make(cookieHeader: "session=test-only", expiry: expiry, attempt: attempt, now: now)!
func require(_ result: Bool, _ name: String) {
    guard result else { fatalError("FAILED: " + name) }
    print("PASS: " + name)
}
require(VKSessionHandoff.read(options, attempt: attempt, now: now)?.cookieHeader == "session=test-only", "explicit start works without a shared Keychain")
require(VKSessionHandoff.read(options, attempt: "different-start", now: now) == nil, "another attempt cannot reuse the session")
require(VKSessionHandoff.read(options, attempt: attempt, now: now.addingTimeInterval(121)) == nil, "stale handoff is rejected")
require(VKSessionHandoff.read(options, attempt: attempt, now: now.addingTimeInterval(-6)) == nil, "future handoff is rejected")
require(VKSessionHandoff.read(nil, attempt: attempt, now: now) == nil, "system starts have no handoff")
require(VKSessionHandoff.read([VKSessionHandoff.optionKey: "not data" as NSString], attempt: attempt, now: now) == nil, "wrong type rejected")
require(VKSessionHandoff.read([VKSessionHandoff.optionKey: Data("broken".utf8) as NSData], attempt: attempt, now: now) == nil, "malformed payload rejected")
require(VKSessionHandoff.make(cookieHeader: " ", expiry: expiry, attempt: attempt, now: now) == nil, "empty credential rejected")
require(VKSessionHandoff.make(cookieHeader: "test\r\nInjected: value", expiry: expiry, attempt: attempt, now: now) == nil, "header injection rejected")
require(VKSessionHandoff.make(cookieHeader: "test\0hidden", expiry: expiry, attempt: attempt, now: now) == nil, "embedded NUL rejected before C bridge")
require(VKSessionHandoff.make(cookieHeader: "test", expiry: now, attempt: attempt, now: now) == nil, "expired session rejected")
require(VKSessionHandoff.make(cookieHeader: "test", expiry: expiry, attempt: "", now: now) == nil, "missing attempt rejected")
require(VKSessionHandoff.make(cookieHeader: String(repeating: "x", count: 65_537), expiry: expiry, attempt: attempt, now: now) == nil, "oversized credential rejected")
let short = VKSessionHandoff.make(cookieHeader: "test", expiry: now.addingTimeInterval(10), attempt: attempt, now: now)!
require(VKSessionHandoff.read(short, attempt: attempt, now: now.addingTimeInterval(10)) == nil, "session expiring during delivery rejected")
