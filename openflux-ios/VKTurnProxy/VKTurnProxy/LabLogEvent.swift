import Foundation

struct LabLogEvent: Identifiable {
    let id: String
    let severity: Int // 2 error, 1 recovery/warning, 0 success/information
    let title: String
    let action: String
    var time: String
    var detail: String
    var count: Int = 1

    static func redact(_ text: String) -> String {
        var result = text.replacingOccurrences(of: #"(?i)(https?://|csqtt://)\S+"#, with: "[ссылка скрыта]", options: .regularExpression)
        result = result.replacingOccurrences(of: #"(?i)(cookie|authorization|token|password|remixsid|credential)\s*[:=]\s*[^\s;,]+"#, with: "$1=[скрыто]", options: .regularExpression)
        result = result.replacingOccurrences(of: #"[A-Za-z0-9_+/=-]{24,}"#, with: "[данные скрыты]", options: .regularExpression)
        return String(result.prefix(600))
    }

    static func parse(_ text: String) -> [LabLogEvent] {
        var events: [LabLogEvent] = []
        var positions: [String: Int] = [:]
        for raw in text.split(separator: "\n").suffix(2000) {
            let line = String(raw), lower = line.lowercased()
            let severity: Int, title: String, action: String, key: String
            if lower.contains("cancelled by the user") || lower.contains("user pressed disconnect") || lower.contains("отключено пользователем") {
                continue // An intentional stop is not a failure.
            } else if lower.contains("10 устройств") || lower.contains("call_full") {
                (severity,key,title,action) = (1,"capacity","В звонке заняты все 10 мест","Ожидаем свободное место. Повтор выполняется автоматически.")
            } else if lower.contains("delete this app first:") || lower.contains("that means the ipa was re-signed") || lower.contains("[журнал:ограничение]") || (lower.contains("app group") && (lower.contains("unavailable") || lower.contains("not entitled"))) {
                (severity,key,title,action) = (1,"log-access","Доступен неполный журнал","Часть данных расширения недоступна. Это предупреждение само по себе не означает отказ VPN.")
            } else if lower.contains("dns") && (lower.contains("timeout") || lower.contains("не ответ") || lower.contains("timed out") || lower.contains("недоступ")) {
                (severity,key,title,action) = (2,"dns","Не удалось определить адрес сервера","Проверяем сеть и повторяем подключение. Если повторяется, сравните Wi-Fi и мобильный интернет.")
            } else if lower.contains("cookie rejected") || lower.contains("session rejected") || lower.contains("requires sign-in") {
                (severity,key,title,action) = (2,"vk-auth","Сервер потерял авторизацию VK","Нужен повторный вход владельца VK на сервере. Бесконечные повторы вход не восстановят.")
            } else if lower.contains("lease_expired") || lower.contains("место в звонке") || lower.contains("не удалось продлить") {
                (severity,key,title,action) = (1,"lease","Не подтверждено место в звонке","Старая сессия останавливается. Повторное подключение запросит новое место.")
            } else if lower.contains("[восстановление]") {
                (severity,key,title,action) = (1,"recovery","Восстанавливаем соединение","Приложение повторяет подключение с паузой. Нажатие «Отключить» остановит повторы.")
            } else if lower.contains("timeout") || lower.contains("timed out") || lower.contains("deadline exceeded") {
                (severity,key,title,action) = (2,"timeout","Сервер не ответил вовремя","Проверяем доступность сети и повторяем запрос. Один таймаут ещё не означает постоянную неисправность.")
            } else if lower.contains("интернет подтверждён") || lower.contains("сервер выдал данные подключения") || lower.contains("поток готов") {
                (severity,key,title,action) = (0,"success","Этап подключения выполнен",lower.contains("интернет подтверждён") ? "Получен ответ через действующее соединение." : "Продолжаем подключение; доступ в интернет проверяется отдельно.")
            } else if lower.range(of: #"\b(error|failed|failure)\b"#, options: .regularExpression) != nil && !lower.contains("error=0") && !lower.contains("error: nil") && !lower.contains("no error") {
                (severity,key,title,action) = (2,"other","Сбой подключения","Подробности сохранены ниже. Если повторяется, отправьте журнал в поддержку.")
            } else { continue }
            // Old os_log entries survive an update. Do not repeat their obsolete
            // blanket deletion advice inside the new diagnostic cards.
            let detail = key == "log-access" ? "Общий журнал приложения и VPN-расширения недоступен. Показаны доступные записи. Удалять приложение из-за этого сообщения не нужно; причина отказа VPN определяется отдельно." : redact(line)
            let time = line.range(of: #"\d{2}:\d{2}:\d{2}"#, options: .regularExpression).map { String(line[$0]) } ?? "—"
            if let i = positions[key] {
                events[i].count += 1; events[i].time = time; events[i].detail = detail
            } else {
                positions[key] = events.count
                events.append(LabLogEvent(id:key,severity:severity,title:title,action:action,time:time,detail:detail))
            }
        }
        return events.sorted { $0.severity != $1.severity ? $0.severity > $1.severity : $0.time > $1.time }
    }
}
