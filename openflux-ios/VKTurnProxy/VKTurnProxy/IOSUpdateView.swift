import SwiftUI
import UIKit

@MainActor
final class IOSUpdateMonitor: ObservableObject {
    static let shared = IOSUpdateMonitor()
    @Published private(set) var policy = IOSUpdateAPI.cached
    @Published private(set) var deferredBuild = 0
    var required: Bool { policy?.required(for: IOSUpdateAPI.build) == true }
    @Published private(set) var promptsDisabled = IOSUpdatePromptPreference.disabled()
    var showUpdate: Bool {
        IOSUpdatePromptPreference.shouldShow(required: required,
            available: policy?.available(for: IOSUpdateAPI.build) == true,
            deferred: policy?.latestBuild == deferredBuild, disabled: promptsDisabled)
    }
    func disableOptionalPrompts() {
        guard !required else { return }
        IOSUpdatePromptPreference.disable()
        promptsDisabled = true
    }
    func refresh() async {
        policy = await IOSUpdateAPI.fetch(force: true)
        // Keep the VPN available while the user downloads the update.
    }
    func deferOptional() { if !required { deferredBuild = policy?.latestBuild ?? 0 } }
}

struct IOSUpdateView: View {
    @ObservedObject private var monitor = IOSUpdateMonitor.shared
    @State private var accountVisible = false
    @State private var accountPassword = ""
    @State private var checking = false
    @State private var openingInstall = false
    @State private var preparationMessage = ""
    @State private var preparationFailed = false
    @State private var updateTask: Task<Void, Never>?

    private func prepareUpdate() {
        guard !openingInstall else { return }
        openingInstall = true
        preparationFailed = false
        preparationMessage = "Подготавливаем обновление для вашего iPhone…"
        updateTask = Task { @MainActor in
            defer { openingInstall = false }
            let personal = IOSUpdateAPI.installationURL(Bundle.main.object(forInfoDictionaryKey: "OpenFluxUpdateURL") as? String)
            guard personal.path.hasPrefix("/ios/update/") else {
                preparationMessage = "У этой установки нет привязки к сертификату. Откройте кабинет для подготовки версии вашего iPhone."
                preparationFailed = true
                return
            }
            let server = ServerStore.shared.activeServer
            let password = server.useCsqtt ? server.csqttPassword : ""
            let handoff: String
            do {
                handoff = try await IOSUpdateAPI.authorizeDeviceUpdate(password: password, personalURL: personal)
            } catch {
                preparationFailed = true
                preparationMessage = (error as? IOSUpdateAPI.AccountUpdateError)?.errorDescription
                    ?? "Не удалось проверить кабинет. Проверьте интернет и повторите."
                return
            }
            let deadline = Date().addingTimeInterval(180)
            while !Task.isCancelled && Date() < deadline {
                // Changing the connection link requires a fresh account authorization.
                guard ServerStore.shared.activeServer.csqttPassword == password else {
                    preparationFailed = true
                    preparationMessage = "Ссылка подключения изменилась. Нажмите «Обновить» ещё раз."
                    return
                }
                if let status = try? await IOSUpdateAPI.nativeUpdateStatus(handoff: handoff) {
                    if status.attention == true || status.state == "attention" {
                        preparationFailed = true
                        preparationMessage = "Для сертификата требуется проверка. Откройте кабинет или обратитесь в поддержку."
                        return
                    }
                    if status.state == "renewing" {
                        preparationMessage = "Автоматика готовит новый сертификат для вашего iPhone…"
                    }
                    if let install = status.installation {
                        guard !Task.isCancelled else { return }
                        TunnelManager.shared.rememberConnectionForUpdate()
                        let opened = await UIApplication.shared.open(install, options: [:])
                        preparationFailed = !opened
                        preparationMessage = opened
                            ? "Подтвердите установку в окне iOS. Система загрузит и установит обновление."
                            : "Не удалось открыть установщик iOS. Попробуйте ещё раз."
                        return
                    }
                }
                do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
            }
            if !Task.isCancelled {
                preparationFailed = true
                preparationMessage = "Обновление пока не готово или сервер недоступен. Повторите проверку позже; повторная покупка сертификата не требуется."
            }
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("●  OPENFLUX").font(.system(size: 23, weight: .bold)).tracking(3).foregroundColor(OpenFluxStyle.orange)
                Spacer(minLength: 30)
                Text("01  /  ОБНОВЛЕНИЕ").font(.caption.bold()).tracking(2).foregroundColor(OpenFluxStyle.orange)
                Text("Новая версия.\nТот же OpenFlux.").font(.system(size: 36, weight: .bold))
                OpenFluxCard {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Сборка \(monitor.policy?.latestBuild ?? 0)").font(.title2.bold())
                        Text(monitor.policy?.message ?? "Доступно обновление OpenFlux.").foregroundColor(OpenFluxStyle.muted)
                        Text("Сервер проверит привязку к вашей подписке и подготовит обновление для этого iPhone. Действующий сертификат используется повторно; если он недействителен, автоматика подготовит новый.").font(.subheadline).foregroundColor(OpenFluxStyle.muted)
                        Button {
                            prepareUpdate()
                        } label: {
                            Text(openingInstall ? "Подготавливаем обновление…" : "Обновить приложение").font(.headline).frame(maxWidth: .infinity).padding(18)
                                .background(OpenFluxStyle.orange, in: RoundedRectangle(cornerRadius: 14))
                        }.disabled(openingInstall)
                        if !preparationMessage.isEmpty {
                            Text(preparationMessage).font(.subheadline).foregroundColor(OpenFluxStyle.muted)
                        }
                        if openingInstall {
                            ProgressView().tint(OpenFluxStyle.orange)
                            Button("Отменить ожидание") {
                                updateTask?.cancel()
                                preparationMessage = "Ожидание отменено. Можно повторить позже."
                            }.foregroundColor(OpenFluxStyle.muted)
                        }
                        if preparationFailed {
                            Button("Открыть личный кабинет") {
                                accountPassword = ServerStore.shared.activeServer.csqttPassword
                                accountVisible = !accountPassword.isEmpty
                            }.foregroundColor(OpenFluxStyle.orange)
                        }
                        if !monitor.required {
                            Button("Позже") { monitor.deferOptional() }
                                .font(.headline).frame(maxWidth: .infinity).padding(16)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                                .foregroundColor(.white).disabled(openingInstall)
                            Button("Никогда не показывать") { monitor.disableOptionalPrompts() }
                                .font(.subheadline).frame(maxWidth: .infinity).padding(12)
                                .foregroundColor(OpenFluxStyle.muted).disabled(openingInstall)
                        }
                        Text("Дождитесь подготовки и подтвердите установку в системном окне iOS. Вручную скачивать или открывать IPA не нужно. Приложение удалять не нужно.").font(.footnote).foregroundColor(OpenFluxStyle.muted)
                        Text("Во время подготовки OpenFlux сохраняет VPN-соединение. При установке iOS может его прервать. После обновления откройте OpenFlux — приложение попробует восстановить ранее включённый VPN.").font(.footnote).foregroundColor(OpenFluxStyle.muted)
                    }
                }
                Button(checking ? "Проверяем…" : "Проверить обновление") {
                    checking = true
                    Task { await monitor.refresh(); checking = false }
                }.disabled(checking).foregroundColor(OpenFluxStyle.orange)
                Link("Связаться с администратором ↗", destination: URL(string: "https://t.me/Igorekk777")!).foregroundColor(OpenFluxStyle.muted)
            }.padding(24)
        }.foregroundColor(.white).background(OpenFluxStyle.background.ignoresSafeArea()).interactiveDismissDisabled(monitor.required || openingInstall)
        .onDisappear { updateTask?.cancel() }
        .fullScreenCover(isPresented: $accountVisible) {
            NavigationView {
                OpenFluxAccessPortal(password: accountPassword) { link in
                    if let parsed = try? BackupManager.parseConnectionLinkString(link) {
                        _ = ConnectionLinkPrompt.apply(parsed)
                        UserDefaults.standard.set(link, forKey: "openFluxConnectionLink")
                    }
                    accountVisible = false
                }
                .navigationTitle("Личный кабинет").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .navigationBarLeading) {
                    Button("Назад") { accountVisible = false }
                } }
            }.navigationViewStyle(.stack)
        }
    }
}
