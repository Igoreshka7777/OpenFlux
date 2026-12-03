import Foundation

let now = Date()
func cookie(_ name: String, _ domain: String, _ value: String = "value", _ seconds: Double = 3600) -> HTTPCookie {
    HTTPCookie(properties: [.name:name, .domain:domain, .path:"/", .value:value,
        .expires:now.addingTimeInterval(seconds), .secure:"TRUE"])!
}
let ru = [cookie("remixsid", ".vk.ru", "session"), cookie("p", "login.vk.ru", "auth", 1800)]
assert(VKLoginCookies.session(from: ru, now: now)?.header == "remixsid=session; p=auth")
assert(VKLoginCookies.session(from: [ru[0]], now: now) == nil)
assert(VKLoginCookies.session(from: [ru[0], cookie("p", "login.vk.com")], now: now) == nil)
assert(VKLoginCookies.session(from: [cookie("remixsid", "evilvk.ru"), ru[1]], now: now) == nil)
assert(VKLoginCookies.session(from: [cookie("remixsid", "vk.ru", "expired", -60), ru[1]], now: now) == nil)
assert(VKLoginCookies.session(from: [cookie("remixsid", "vk.ru", ""), ru[1]], now: now) == nil)
assert(VKLoginCookies.session(from: [cookie("remixsid", "vk.ru", "expired", -60)] + ru, now: now)?.header == "remixsid=session; p=auth")
assert(VKLoginCookies.session(from: [cookie("remixsid", ".vk.com"), cookie("p", ".login.vk.com")], now: now) != nil)
print("VK login cookie validation: 8 checks passed")
