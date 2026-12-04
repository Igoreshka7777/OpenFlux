import Foundation

func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    precondition(condition(), name)
}
let policy = IOSUpdatePolicy(schema: 1, applicationID: "org.igoreshka7777.openflux.lab", latestBuild: 459, minimumBuild: 459, message: "Обновление")
check(policy.required(for: 458), "Old build blocked")
check(!policy.required(for: 459), "Current build allowed")
check(!policy.available(for: 460), "No downgrade")
let optional = IOSUpdatePolicy(schema: 1, applicationID: policy.applicationID, latestBuild: 459, minimumBuild: 458, message: "Update")
check(optional.available(for: 458) && !optional.required(for: 458), "Optional update")
check(!IOSUpdatePolicy(schema: 1, applicationID: "other", latestBuild: 459, minimumBuild: 459, message: "").valid, "Wrong application rejected")
check(!IOSUpdatePolicy(schema: 1, applicationID: policy.applicationID, latestBuild: 458, minimumBuild: 459, message: "").valid, "Invalid version policy rejected")
let personal = "https://openfluxvpn.ru/ios/update/" + String(repeating: "a", count: 43)
check(IOSUpdateAPI.installationURL(personal).absoluteString == personal, "Personal update link")
for raw in ["http://openfluxvpn.ru/ios", "https://evil.example/ios", "https://openfluxvpn.ru@evil.example/ios", personal+"?redirect=evil"] {
    check(IOSUpdateAPI.installationURL(raw).absoluteString == "https://158.160.129.197/ios", "Unsafe update destination")
}
let request = IOSCheckoutRequest.make(password: "abc+&=# test")
check(request.httpMethod == "POST", "Private credential uses body")
check(request.url?.query == nil, "No credential in URL")
check(String(data: request.httpBody!, encoding: .utf8) == "password=abc%2B%26%3D%23%20test", "Form encoding")
print("iOS update and payment checks passed")
let manifest = "https://openfluxvpn.ru/ios/install/" + String(repeating: "b", count: 43) + "/manifest.plist"
func installLink(_ target: String) -> String {
    var url = URLComponents(string: "itms-services://")!
    url.queryItems = [URLQueryItem(name: "action", value: "download-manifest"), URLQueryItem(name: "url", value: target)]
    return url.string!
}
check(IOSUpdateAPI.validatedInstallURL(installLink(manifest)) != nil, "Ready signed installation")
for target in [manifest.replacingOccurrences(of: "https:", with: "http:"), manifest.replacingOccurrences(of: "openfluxvpn.ru", with: "evil.example"), manifest + "?redirect=1", manifest.replacingOccurrences(of: "/manifest.plist", with: "/OpenFlux.ipa")] {
    check(IOSUpdateAPI.validatedInstallURL(installLink(target)) == nil, "Reject unsafe signed installation")
}
check(IOSUpdateAPI.validatedInstallURL(installLink(manifest) + "&action=download-manifest") == nil, "Reject duplicate installation parameters")
print("Direct installation URL checks passed")
let recoverySuite = "OpenFlux.update-recovery-test." + UUID().uuidString
let recoveryDefaults = UserDefaults(suiteName: recoverySuite)!
let recoveryServer = UUID()
IOSUpdateConnectionIntent.remember(build: 470, serverID: recoveryServer, defaults: recoveryDefaults, now: 100)
check(!IOSUpdateConnectionIntent.takeAfterUpdate(build: 470, serverID: recoveryServer, defaults: recoveryDefaults, now: 101), "Returning from installer without update does not reconnect")
check(IOSUpdateConnectionIntent.takeAfterUpdate(build: 471, serverID: recoveryServer, defaults: recoveryDefaults, now: 110), "Recover same server after actual app update")
check(!IOSUpdateConnectionIntent.takeAfterUpdate(build: 471, serverID: recoveryServer, defaults: recoveryDefaults, now: 111), "Recovery is one shot")
IOSUpdateConnectionIntent.remember(build: 470, serverID: recoveryServer, defaults: recoveryDefaults, now: 100)
IOSUpdateConnectionIntent.clear(defaults: recoveryDefaults)
check(!IOSUpdateConnectionIntent.takeAfterUpdate(build: 471, serverID: recoveryServer, defaults: recoveryDefaults, now: 110), "Manual disconnect cancels recovery")
for scenario in [(469, recoveryServer, 110.0), (471, UUID(), 110.0), (471, recoveryServer, 86501.0), (471, recoveryServer, 99.0)] {
    IOSUpdateConnectionIntent.remember(build: 470, serverID: recoveryServer, defaults: recoveryDefaults, now: 100)
    check(!IOSUpdateConnectionIntent.takeAfterUpdate(build: scenario.0, serverID: scenario.1, defaults: recoveryDefaults, now: scenario.2), "Reject downgrade, changed server and stale recovery")
}
recoveryDefaults.removePersistentDomain(forName: recoverySuite)
print("Post-update VPN recovery checks passed")

check(IOSUpdateAPI.cabinetURL(personal).absoluteString == "https://158.160.129.197/ios/account/" + String(repeating: "a", count: 43), "Update goes through cabinet with existing device")
check(IOSUpdateAPI.cabinetURL("https://evil.example/ios/update/" + String(repeating: "a", count: 43)).absoluteString == "https://158.160.129.197/account#applications", "Untrusted device URL rejected")
check(request.url?.absoluteString == "https://158.160.129.197/checkout/app", "Renewal authenticates through Yandex cabinet")

let newPersonal = personal.replacingOccurrences(of: "openfluxvpn.ru", with: "open-flux.ru")
check(IOSUpdateAPI.installationURL(newPersonal).absoluteString == newPersonal, "New domain personal update")
check(IOSUpdateAPI.cabinetURL(newPersonal).absoluteString == "https://158.160.129.197/ios/account/" + String(repeating: "a", count: 43), "New domain retains device")
check(IOSUpdateAPI.validatedInstallURL(installLink(manifest.replacingOccurrences(of: "openfluxvpn.ru", with: "open-flux.ru"))) != nil, "New domain manifest")

let promptSuite = "OpenFlux.prompt-tests." + UUID().uuidString
let promptDefaults = UserDefaults(suiteName: promptSuite)!
check(!IOSUpdatePromptPreference.disabled(defaults: promptDefaults), "Prompts enabled by default")
IOSUpdatePromptPreference.disable(defaults: promptDefaults)
check(IOSUpdatePromptPreference.disabled(defaults: UserDefaults(suiteName: promptSuite)!), "Preference survives a fresh defaults instance")
check(!IOSUpdatePromptPreference.shouldShow(required: false, available: true, deferred: false, disabled: true), "Disable optional prompts")
check(IOSUpdatePromptPreference.shouldShow(required: true, available: true, deferred: true, disabled: true), "Required update remains visible")
promptDefaults.removePersistentDomain(forName: promptSuite)
print("Persistent update prompt checks passed")

let nativeReady = IOSUpdateAPI.NativeUpdateStatus(ready: true, version: "999999", install_url: installLink(manifest), state: "valid", attention: false)
check(nativeReady.installation != nil, "Authorized native update accepts verified manifest")
for status in [
    IOSUpdateAPI.NativeUpdateStatus(ready: false, version: "999999", install_url: installLink(manifest), state: "renewing", attention: false),
    IOSUpdateAPI.NativeUpdateStatus(ready: true, version: "0", install_url: installLink(manifest), state: "valid", attention: false),
    IOSUpdateAPI.NativeUpdateStatus(ready: true, version: "999999", install_url: "https://evil.example/app.ipa", state: "valid", attention: false)
] { check(status.installation == nil, "Reject pending, old or untrusted native install") }
print("Participant update installation checks passed")

check(IOSUpdateAPI.updateTransportURL(URL(string: personal)!).host == "158.160.129.197", "Legacy update token uses Yandex transport")
check(IOSUpdateAPI.validatedInstallURL(installLink(manifest.replacingOccurrences(of: "openfluxvpn.ru", with: "158.160.129.197"))) != nil, "Yandex signed manifest accepted")
for host in ["158.160.129.198", "158.160.129.197.evil.test"] {
 check(IOSUpdateAPI.validatedInstallURL(installLink(manifest.replacingOccurrences(of: "openfluxvpn.ru", with: host))) == nil, "Reject untrusted IP manifest")
}
