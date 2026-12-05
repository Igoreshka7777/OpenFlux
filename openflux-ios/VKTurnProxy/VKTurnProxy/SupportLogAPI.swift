import Foundation

enum SupportLogAPI {
    static func redact(_ text: String, password: String) -> String {
        var value = password.isEmpty ? text : text.replacingOccurrences(of: password, with: "[скрыто]")
        for (pattern, replacement) in [
            (#"(?im)^.*(?:cookie|authorization|set-cookie)\s*[:=].*$"#, "[данные входа скрыты]"),
            (#"(?i)(?:csqtt|openflux)://\S+"#, "[ссылка подключения скрыта]"),
            (#"(?i)(password|access_token|refresh_token|token|secret|private_key|hashes)\s*[=:]\s*[^\s,;]+"#, "$1=[скрыто]"),
            (#"https?://[^\s<>\"']+"#, "[адрес скрыт]")
        ] {
            value = value.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return String(value.suffix(128000))
    }

    static func send(text: String, password: String, nonce: UUID) async throws -> String {
        guard !password.isEmpty else { throw failure("Сначала добавьте ссылку подключения в настройках") }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw failure("Журнал пока пуст") }
        var request = URLRequest(url: URL(string: "https://open-flux.ru/api/client/support-logs")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer " + password, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        request.httpBody = try JSONSerialization.data(withJSONObject: ["nonce": nonce.uuidString, "platform": "ios", "version": "\(version) (\(build))", "log": redact(text, password: password)])
        let (data, response) = try await URLSession.shared.data(for: request)
        let result = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard let response = response as? HTTPURLResponse, (200...299).contains(response.statusCode) else {
            throw failure(result?["error"] as? String ?? "Не удалось отправить журнал. Проверьте интернет.")
        }
        return result?["message"] as? String ?? "Журнал принят для отправки"
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "OpenFluxSupport", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
