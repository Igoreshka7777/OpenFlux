import SwiftUI

struct OpenFluxVKLoginCard: View {
    var onSuccess: () -> Void
    @AppStorage("VKAuth") private var enabled = false
    @State private var warning = false
    @State private var login = false
    @State private var error = ""

    var body: some View {
        OpenFluxCard {
            VStack(alignment: .leading, spacing: 16) {
                Text("Сначала войдите в VK").font(.title2.bold())
                Text("После успешного входа появится кнопка подключения VPN. Данные вводятся на странице VK.")
                    .foregroundColor(OpenFluxStyle.muted)
                Button { warning = true } label: {
                    Text("Войти в VK").font(.headline)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .foregroundColor(.black)
                        .background(OpenFluxStyle.orange, in: RoundedRectangle(cornerRadius: 16))
                }
                if !error.isEmpty { Text(error).foregroundColor(.orange) }
            }
        }
        .alert("Вход с аккаунтом VK", isPresented: $warning) {
            Button("Продолжить") { login = true }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Подключение использует неофициальный способ работы с VK. Возможны проверки и ограничения аккаунта со стороны VK. Сессия сохраняется в защищённом хранилище iPhone.")
        }
        .sheet(isPresented: $login) {
            VKAuthWebView { result in
                login = false
                if case let .harvested(cookie, expiry) = result {
                    guard VKCookieStore.save(cookieHeader: cookie, expiry: expiry), VKCookieStore.isValid() else {
                        enabled = false
                        error = "Не удалось сохранить вход VK. Повторите попытку."
                        return
                    }
                    enabled = true
                    error = ""
                    onSuccess()
                }
            }
        }
    }
}
