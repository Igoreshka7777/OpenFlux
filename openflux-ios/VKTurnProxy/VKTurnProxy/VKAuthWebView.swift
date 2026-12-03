import SwiftUI
import WebKit

/// Outcome of a VKAuthWebView login session.
enum VKAuthResult {
    /// The logged-in pair was captured. `cookieHeader` is the ready-to-send
    /// `Cookie:` header ("remixsid=…; p=…"); `expiry` is the earlier of the two
    /// cookies' expiry dates.
    case harvested(cookieHeader: String, expiry: Date)
    /// The user closed the sheet without completing login.
    case cancelled
}

/// VKAuthWebView — embedded VK login for the non-anonymous "VKAuth" cred path
/// (see pkg/proxy/creds_vkcookie.go + VKCookieStore). The user signs in to a
/// (burner) VK account manually; any 2FA "just works" because this is a real
/// browser session. We watch the webview's own cookie store for the logged-in
/// pair — `remixsid` (.vk.com session) + `p` (.login.vk.com auth token) — and,
/// once BOTH appear, build the Cookie header + the pair's expiry and hand them
/// back via `onResult`. VK's auth cookies are HttpOnly, so they're only visible
/// through WKHTTPCookieStore.getAllCookies() (NOT document.cookie) — harvesting
/// happens here in Swift, not via injected JS.
struct VKAuthWebView: View {
    var freshLogin = false
    let onResult: (VKAuthResult) -> Void

    @State private var harvested = false
    @State private var statusText = "Войдите в VK. Если появится запрос, подтвердите вход кодом."

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Вход в VK").font(.headline)
                Spacer()
                Button("Отмена") { onResult(.cancelled) }
                    .font(.headline)
            }
            .padding()

            VKAuthWKWebView(
                freshLogin: freshLogin,
                onHarvested: { header, expiry in
                    guard !harvested else { return }
                    harvested = true
                    onResult(.harvested(cookieHeader: header, expiry: expiry))
                },
                onStatus: { statusText = $0 }
            )

            Text(statusText)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(8)
        }
        .interactiveDismissDisabled()
    }
}

/// UIViewRepresentable wrapping a WKWebView that loads VK login and polls its
/// cookie store for the remixsid + p pair.
struct VKAuthWKWebView: UIViewRepresentable {
    let freshLogin: Bool
    let onHarvested: (_ cookieHeader: String, _ expiry: Date) -> Void
    let onStatus: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onHarvested: onHarvested, onStatus: onStatus)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Keep the VK login/2FA flow when the user leaves to read an SMS code.
        config.websiteDataStore = WKWebsiteDataStore.default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView
        // vk.ru (VK is migrating vk.com->vk.ru) redirects an unauthenticated
        // session through the VK ID flow (login.vk.ru / id.vk.ru), which sets
        // `p`. The cookie harvest above accepts BOTH .vk.com and .vk.ru domains,
        // so whichever family VK lands the session on is caught.
        let coordinator = context.coordinator
        let load = { [weak webView] in
            guard let webView, let url = URL(string: "https://vk.ru/") else { return }
            webView.load(URLRequest(url: url))
            coordinator.startPolling()
        }
        if freshLogin { VKAuthBrowserSession.clear(completion: load) } else { load() }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.stopPolling()
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKHTTPCookieStoreObserver {
        let onHarvested: (_ cookieHeader: String, _ expiry: Date) -> Void
        let onStatus: (String) -> Void
        weak var webView: WKWebView?
        private var timer: Timer?
        private var done = false
        private var reading = false
        private var activeObserver: NSObjectProtocol?

        init(onHarvested: @escaping (_ cookieHeader: String, _ expiry: Date) -> Void,
             onStatus: @escaping (String) -> Void) {
            self.onHarvested = onHarvested
            self.onStatus = onStatus
        }

        func startPolling() {
            webView?.configuration.websiteDataStore.httpCookieStore.add(self)
            activeObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                object: nil, queue: .main) { [weak self] _ in self?.tryHarvest() }
            // The pair appears only after the full login (and any 2FA)
            // completes; poll the cookie store until it does.
            timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
                self?.tryHarvest()
            }
        }

        func stopPolling() {
            done = true
            timer?.invalidate()
            timer = nil
            webView?.configuration.websiteDataStore.httpCookieStore.remove(self)
            if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
            activeObserver = nil
        }

        func cookiesDidChange(in cookieStore: WKHTTPCookieStore) { tryHarvest() }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            tryHarvest()
        }

        private func tryHarvest() {
            guard !done, !reading, let store = webView?.configuration.websiteDataStore.httpCookieStore else { return }
            reading = true
            store.getAllCookies { [weak self] cookies in
                guard let self = self, !self.done else { return }
                guard let session = VKLoginCookies.session(from: cookies) else {
                    self.reading = false
                    self.onStatus("Ожидаю завершения входа…")
                    return
                }
                // Keep the login page open on a storage failure; polling retries
                // after the device becomes available, without another VK login.
                DispatchQueue.global(qos: .userInitiated).async {
                    let saved = VKCookieStore.save(cookieHeader: session.header, expiry: session.expiry)
                    DispatchQueue.main.async {
                        guard !self.done else { return }
                        self.reading = false
                        guard saved else {
                            self.onStatus("Не удалось сохранить вход. Разблокируйте iPhone и оставьте окно открытым — повторим автоматически.")
                            return
                        }
                        self.stopPolling()
                        self.onStatus("Вход сохранён ✓")
                        self.onHarvested(session.header, session.expiry)
                    }
                }
            }
        }
    }
}

enum VKAuthBrowserSession {
    static func clear(completion: @escaping () -> Void = {}) {
        let store = WKWebsiteDataStore.default().httpCookieStore
        store.getAllCookies { cookies in
            let group = DispatchGroup()
            for cookie in cookies {
                let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
                guard domain == "vk.ru" || domain.hasSuffix(".vk.ru") || domain == "vk.com" || domain.hasSuffix(".vk.com") else { continue }
                group.enter()
                store.delete(cookie) { group.leave() }
            }
            group.notify(queue: .main, execute: completion)
        }
    }
}
