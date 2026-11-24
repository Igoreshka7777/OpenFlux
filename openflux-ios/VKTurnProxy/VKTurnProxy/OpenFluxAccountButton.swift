import SwiftUI

// Keep account presentation below the NavigationView host.
struct OpenFluxAccountButton: View {
    private struct Account: Identifiable {
        let id = UUID()
        let password: String
    }
    @State private var account: Account?
    @State private var showError = false
    @State private var error = ""

    var body: some View {
        Button {
            let server = ServerStore.shared.activeServer
            guard server.useCsqtt, !server.csqttPassword.isEmpty else {
                error = "Добавьте ссылку подключения OpenFlux в настройках."
                showError = true
                return
            }
            account = Account(password: server.csqttPassword)
        } label: {
            Image(systemName: "person")
                .font(.system(size: 23, weight: .regular))
                .foregroundColor(OpenFluxStyle.orange)
                .frame(width: 44, height: 44)
                .background(Color(red: 0.13, green: 0.10, blue: 0.08), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(OpenFluxStyle.orange.opacity(0.55), lineWidth: 1))
        }
        .accessibilityLabel("Личный кабинет")
        .alert("Личный кабинет", isPresented: $showError) {
            Button("Понятно", role: .cancel) {}
        } message: { Text(error) }
        .fullScreenCover(item: $account) { current in
            NavigationView {
                OpenFluxAccessPortal(password: current.password) { link in
                    do {
                        let parsed = try BackupManager.parseConnectionLinkString(link)
                        _ = ConnectionLinkPrompt.apply(parsed)
                        UserDefaults.standard.set(link, forKey: "openFluxConnectionLink")
                    } catch {
                        self.error = "Не удалось принять ссылку. Проверьте её в настройках."
                        showError = true
                    }
                    account = nil
                }
                .navigationTitle("Личный кабинет")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Назад") { account = nil }
                    }
                }
            }.navigationViewStyle(.stack)
        }
    }
}
