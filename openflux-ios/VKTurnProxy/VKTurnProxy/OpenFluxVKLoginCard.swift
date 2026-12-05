import SwiftUI

struct OpenFluxVKLoginCard: View {
    let password: String
    var onSuccess: () -> Void
    @State private var login = false
    @State private var error = ""
    @State private var prompted = false
    var body: some View {
        OpenFluxCard {
            VStack(alignment: .leading, spacing: 16) {
                Text("Сначала войдите в VK").font(.title2.bold())
                Text("Войдите один раз. Мы сохраним вход для вашей ссылки OpenFlux и передадим его VPN. Повторный вход через настройки не нужен.").foregroundColor(OpenFluxStyle.muted)
                Button { login = true } label: {
                    Text("Войти в VK").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .foregroundColor(.black).background(OpenFluxStyle.orange, in: RoundedRectangle(cornerRadius: 16))
                }.disabled(VKLinkBinding.key(password) == nil)
                if VKLinkBinding.key(password) == nil { Text("Сначала добавьте личную ссылку OpenFlux.").foregroundColor(.orange) }
                if !error.isEmpty { Text(error).foregroundColor(.orange) }
            }
        }.onAppear {
            guard !prompted, VKLinkBinding.key(password) != nil,
                  VKLinkSession.load(password) == nil else { return }
            prompted = true
            login = true
        }.sheet(isPresented: $login) {
            VKAuthWebView(freshLogin: true) { result in
                if case let .harvested(cookie, expiry) = result {
                    guard ServerStore.shared.activeServer.csqttPassword == password else {
                        login = false
                        error = "Ссылка изменилась. Повторите вход для выбранной подписки."
                        return
                    }
                    guard VKLinkSession.save(password, cookie: cookie, expiry: expiry),
                          VKLinkSession.load(password)?.cookieHeader == cookie else {
                        error = "Не удалось сохранить вход. Повторите попытку."
                        login = false
                        return
                    }
                    VKCookieStore.delete()
                    login = false
                    error = ""
                    onSuccess()
                } else { login = false }
            }
        }
    }
}
