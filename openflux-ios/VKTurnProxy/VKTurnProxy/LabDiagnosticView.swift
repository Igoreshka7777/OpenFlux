import SwiftUI

struct LabDiagnosticView: View {
    let text: String
    @State private var errorsOnly = false
    @State private var events: [LabLogEvent] = []
    private var visible: [LabLogEvent] { events.filter { !errorsOnly || $0.severity == 2 } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Только ошибки", isOn: $errorsOnly).font(.system(size: 14, weight: .medium))
            ScrollView {
                LazyVStack(spacing: 12) {
                    if visible.isEmpty {
                        Text(text.isEmpty ? "Ожидаем события подключения" : "В доступной части журнала ошибки не найдены. Это не заменяет проверку интернета.")
                            .foregroundColor(.secondary).font(.system(size: 14)).padding()
                    }
                    ForEach(visible) { event in
                        let color: Color = event.severity == 2 ? .red : event.severity == 1 ? .orange : .green
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: event.severity == 2 ? "exclamationmark.octagon.fill" : event.severity == 1 ? "arrow.clockwise.circle.fill" : "checkmark.circle.fill").foregroundColor(color)
                                Text(event.severity == 2 ? "ОШИБКА" : event.severity == 1 ? "ВНИМАНИЕ" : "УСПЕШНО").font(.caption.bold()).foregroundColor(color)
                                Spacer()
                                Text(event.time + (event.count > 1 ? " · ×\(event.count)" : "")).font(.caption).foregroundColor(.secondary)
                            }
                            Text(event.title).font(.system(size: 16, weight: .semibold))
                            Text(event.action).font(.system(size: 13)).foregroundColor(.secondary)
                            DisclosureGroup("Технические подробности") {
                                Text(event.detail).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                            }.font(.caption).tint(.orange)
                        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(color.opacity(0.07)).overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.3)))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
        }.padding(14).frame(minHeight: 300)
            .onAppear { events = LabLogEvent.parse(text) }
            .onChange(of: text) { events = LabLogEvent.parse($0) }
    }
}
