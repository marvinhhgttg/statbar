import Foundation
import AppKit
import Combine
import Security
import CryptoKit
import Darwin

// StatBar direct Gmail v1. Only gmail.send, no inbox access.
enum HSVGMError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let value) = self { return value }; return nil }
}
struct HSVGMConfig: Codable, Equatable, Sendable {
    let clientID: String
    let clientSecret: String?
    static func parse(_ data: Data) throws -> HSVGMConfig {
        guard data.count <= 65536,
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let installed = root["installed"] as? [String: Any],
              let id = installed["client_id"] as? String,
              id.hasSuffix(".apps.googleusercontent.com"),
              id.count < 512, !id.contains(where: { $0.isWhitespace || $0.isNewline }) else {
            throw HSVGMError.message("Bitte die Google-OAuth-JSON eines Desktop-App-Clients importieren, keine Web- oder Servicekonto-JSON.")
        }
        return HSVGMConfig(clientID: id, clientSecret: installed["client_secret"] as? String)
    }
}
struct HSVGMCredentials: Codable {
    var config: HSVGMConfig
    var accessToken: String?
    var refreshToken: String?
    var expiresAt: Date?
}
enum HSVGMSecrets {
    private static let service = "com.getstatbar.StatBar.Gmail.v1"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: "personal-report-mail"]
    }
    static func read() throws -> HSVGMCredentials? {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw HSVGMError.message("Schlüsselbund konnte nicht gelesen werden (\(status)).") }
        return try JSONDecoder().decode(HSVGMCredentials.self, from: data)
    }
    static func save(_ value: HSVGMCredentials) throws {
        let data = try JSONEncoder().encode(value)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var q = query; q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw HSVGMError.message("Gmail-Konfiguration konnte nicht im Schlüsselbund gespeichert werden.") }
        } else if status != errSecSuccess { throw HSVGMError.message("Schlüsselbund konnte nicht aktualisiert werden (\(status)).") }
    }
}
enum HSVGMOAuth {
    static let scope = "https://www.googleapis.com/auth/gmail.send"
    static let recipient = "marc.reichpietsch@gmail.com"
    static func b64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func random() throws -> String {
        var data = Data(count: 32)
        let status = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!) }
        guard status == errSecSuccess else { throw HSVGMError.message("Sichere Zufallswerte konnten nicht erzeugt werden.") }
        return b64url(data)
    }
    static func challenge(_ verifier: String) -> String { b64url(Data(SHA256.hash(data: Data(verifier.utf8)))) }
    static func equal(_ a: String, _ b: String) -> Bool {
        let left = Array(a.utf8), right = Array(b.utf8)
        guard left.count == right.count else { return false }
        return zip(left, right).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
    static func form(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return Data(fields.sorted { $0.key < $1.key }.map {
            ($0.key.addingPercentEncoding(withAllowedCharacters: allowed) ?? "") + "=" + ($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
        }.joined(separator: "&").utf8)
    }
    static func callback(_ target: String, path: String, state: String) throws -> String? {
        guard target.hasPrefix(path + "?"), let c = URLComponents(string: "http://127.0.0.1" + target), c.path == path else { return nil }
        let items = c.queryItems ?? []
        let states = items.filter { $0.name == "state" }
        guard states.count == 1, equal(states[0].value ?? "", state) else { return nil }
        if items.contains(where: { $0.name == "error" }) { throw HSVGMError.message("Google-Anmeldung abgebrochen oder nicht freigegeben.") }
        let codes = items.filter { $0.name == "code" }
        guard codes.count == 1, let code = codes[0].value, !code.isEmpty, code.count <= 4096 else { return nil }
        return code
    }
}
struct HSVGMLoopback: Sendable {
    let fd: Int32
    let port: UInt16
    static func create() throws -> HSVGMLoopback {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw HSVGMError.message("Lokaler Google-Anmeldeport konnte nicht angelegt werden.") }
        var success = false
        defer { if !success { Darwin.close(fd) } }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0, Darwin.listen(fd, 8) == 0 else { throw HSVGMError.message("Lokale Google-Rückleitung blockiert. Firewall/Sandbox prüfen.") }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.getsockname(fd, $0, &length) }
        }
        guard result == 0 else { throw HSVGMError.message("Lokaler Anmeldeport nicht ermittelbar.") }
        success = true
        return HSVGMLoopback(fd: fd, port: UInt16(bigEndian: address.sin_port))
    }
    func wait(path: String, state: String) throws -> String {
        defer { Darwin.close(fd) }
        let deadline = Date().addingTimeInterval(180)
        while Date() < deadline {
            try Task.checkCancellation()
            var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = Darwin.poll(&event, 1, 500)
            if ready == 0 { continue }
            if ready < 0 { if errno == EINTR { continue }; throw HSVGMError.message("Lokale Anmeldung unterbrochen.") }
            let connection = Darwin.accept(fd, nil, nil)
            if connection < 0 { continue }
            defer { Darwin.close(connection) }
            var timeout = timeval(tv_sec: 1, tv_usec: 0), one: Int32 = 1
            _ = withUnsafePointer(to: &timeout) { setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, $0, socklen_t(MemoryLayout<timeval>.size)) }
            _ = withUnsafePointer(to: &timeout) { setsockopt(connection, SOL_SOCKET, SO_SNDTIMEO, $0, socklen_t(MemoryLayout<timeval>.size)) }
            _ = withUnsafePointer(to: &one) { setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, $0, socklen_t(MemoryLayout<Int32>.size)) }
            var request = Data(), buffer = [UInt8](repeating: 0, count: 2048)
            let clientDeadline = min(deadline, Date().addingTimeInterval(3))
            while request.count < 8192 && Date() < clientDeadline && !request.containsHeaderEnd {
                try Task.checkCancellation()
                let size = buffer.withUnsafeMutableBytes { Darwin.recv(connection, $0.baseAddress, $0.count, 0) }
                if size <= 0 { break }; request.append(contentsOf: buffer.prefix(size))
            }
            guard request.containsHeaderEnd, let text = String(data: request, encoding: .utf8) else { continue }
            let lines = text.components(separatedBy: "\r\n")
            let first = (lines.first ?? "").split(separator: " ")
            let host = lines.dropFirst().first { $0.lowercased().hasPrefix("host:") }?.dropFirst(5).trimmingCharacters(in: .whitespaces) ?? ""
            guard first.count == 3, first[0] == "GET", host == "127.0.0.1:\(port)" else { continue }
            do {
                guard let code = try HSVGMOAuth.callback(String(first[1]), path: path, state: state) else {
                    reply(connection, text: "Ungueltige Rueckleitung. Bitte zur Google-Anmeldung zurueckkehren.", status: "400 Bad Request"); continue
                }
                reply(connection, text: "Google-Freigabe empfangen. Dieses Fenster schliessen und zu StatBar zurueckkehren.", status: "200 OK")
                return code
            } catch {
                reply(connection, text: "Anmeldung nicht abgeschlossen. Zu StatBar zurueckkehren.", status: "400 Bad Request"); throw error
            }
        }
        throw HSVGMError.message("Anmeldung nach drei Minuten abgelaufen. Bitte erneut verbinden.")
    }
    private func reply(_ fd: Int32, text: String, status: String) {
        let body = Data(text.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'\r\nConnection: close\r\nContent-Length: \(body.count)\r\n\r\n"
        let response = Data(header.utf8) + body
        response.withUnsafeBytes { bytes in
            var written = 0
            while written < bytes.count {
                let n = Darwin.send(fd, bytes.baseAddress!.advanced(by: written), bytes.count - written, 0)
                if n <= 0 { break }; written += n
            }
        }
    }
}
private extension Data {
    var containsHeaderEnd: Bool { range(of: Data([13, 10, 13, 10])) != nil }
}
private final class HSVGMNoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
@MainActor
final class HSVGMService: ObservableObject {
    static let shared = HSVGMService()
    @Published private(set) var hasConfig = false
    @Published private(set) var connected = false
    @Published private(set) var busy = false
    @Published private(set) var authenticating = false
    @Published private(set) var status = "Noch keine Gmail-Verbindung."
    private var credentials: HSVGMCredentials?
    private var operation: Task<Void, Never>?
    private let session: URLSession
    private init() {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil; c.httpCookieStorage = nil; c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 30; c.timeoutIntervalForResource = 45
        session = URLSession(configuration: c, delegate: HSVGMNoRedirect(), delegateQueue: nil)
        do {
            credentials = try HSVGMSecrets.read(); hasConfig = credentials != nil
            connected = credentials?.refreshToken != nil
            if hasConfig { status = connected ? "Gmail-Freigabe gespeichert. Zielkonto: \(HSVGMOAuth.recipient)" : "Client importiert. Jetzt Gmail verbinden." }
        } catch { status = error.localizedDescription }
    }
    func importJSON() {
        guard !busy else { return }
        let panel = NSOpenPanel(); panel.allowedFileTypes = ["json"]; panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false; panel.title = "Google Desktop-Client-JSON lokal importieren"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard ((attributes[.size] as? NSNumber)?.intValue ?? 65537) <= 65536 else { throw HSVGMError.message("Die JSON-Datei ist zu groß.") }
            let config = try HSVGMConfig.parse(Data(contentsOf: url))
            if hasConfig {
                let alert = NSAlert(); alert.messageText = "Gmail-Konfiguration ersetzen?"
                alert.informativeText = "Die bisherige lokale Anmeldung wird entfernt. Danach neu mit deinem Google-Konto verbinden."
                alert.addButton(withTitle: "Ersetzen"); alert.addButton(withTitle: "Abbrechen")
                guard alert.runModal() == .alertFirstButtonReturn else { return }
            }
            let value = HSVGMCredentials(config: config, accessToken: nil, refreshToken: nil, expiresAt: nil)
            try HSVGMSecrets.save(value); credentials = value; hasConfig = true; connected = false
            status = "JSON lokal im Schlüsselbund importiert. Jetzt Gmail verbinden."
        } catch { status = error.localizedDescription }
    }
    func connect() {
        guard !busy, let current = credentials else { return }
        busy = true; authenticating = true; status = "Google-Anmeldung im Browser …"
        operation = Task {
            defer { busy = false; authenticating = false; operation = nil }
            do {
                let verifier = try HSVGMOAuth.random(), state = try HSVGMOAuth.random()
                let path = "/"
                let listener = try HSVGMLoopback.create()
                let redirect = "http://127.0.0.1:\(listener.port)"
                let waiting = Task.detached(priority: .userInitiated) { try listener.wait(path: path, state: state) }
                var url = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
                url.queryItems = ["client_id": current.config.clientID, "redirect_uri": redirect, "response_type": "code",
                    "scope": HSVGMOAuth.scope, "state": state, "code_challenge": HSVGMOAuth.challenge(verifier),
                    "code_challenge_method": "S256", "access_type": "offline", "prompt": "consent select_account",
                    "login_hint": HSVGMOAuth.recipient, "include_granted_scopes": "false"].map { URLQueryItem(name: $0.key, value: $0.value) }
                guard let browserURL = url.url, NSWorkspace.shared.open(browserURL) else { waiting.cancel(); throw HSVGMError.message("Browser konnte nicht geöffnet werden.") }
                let code = try await withTaskCancellationHandler(operation: { try await waiting.value }, onCancel: { waiting.cancel() })
                try Task.checkCancellation()
                var fields = ["client_id": current.config.clientID, "code": code, "code_verifier": verifier,
                              "redirect_uri": redirect, "grant_type": "authorization_code"]
                if let secret = current.config.clientSecret { fields["client_secret"] = secret }
                let result = try await token(fields)
                try Task.checkCancellation()
                guard let refresh = result.refresh_token, !refresh.isEmpty else { throw HSVGMError.message("Google hat keine dauerhafte Freigabe zurückgegeben. Erneut verbinden.") }
                let updated = HSVGMCredentials(config: current.config, accessToken: result.access_token,
                    refreshToken: refresh, expiresAt: Date().addingTimeInterval(Double(result.expires_in)))
                try HSVGMSecrets.save(updated); credentials = updated; connected = true
                status = "Gmail-Freigabe gespeichert. Beim Versand ausschließlich Zielkonto \(HSVGMOAuth.recipient)."
                NSApp.activate(ignoringOtherApps: true)
            } catch is CancellationError { status = "Google-Anmeldung abgebrochen." }
            catch { status = error.localizedDescription }
        }
    }
    func cancelLogin() { if authenticating { operation?.cancel() } }
    func disconnect() {
        guard !busy, var value = credentials else { return }
        do {
            value.accessToken = nil; value.refreshToken = nil; value.expiresAt = nil
            try HSVGMSecrets.save(value); credentials = value; connected = false
            status = "Lokal getrennt. Google-Freigabe bei Bedarf unter myaccount.google.com/permissions widerrufen."
        } catch { status = error.localizedDescription }
    }
    private struct Token: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Int
        let scope: String?
        let token_type: String?
    }
    private func token(_ fields: [String: String]) async throws -> Token {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"; request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = HSVGMOAuth.form(fields)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw HSVGMError.message("Keine gültige Google-Antwort.") }
        guard http.statusCode == 200 else {
            let error = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            if error == "invalid_grant" {
                if var value = credentials {
                    value.accessToken = nil; value.refreshToken = nil; value.expiresAt = nil
                    try HSVGMSecrets.save(value); credentials = value; connected = false
                }
                throw HSVGMError.message("Google-Freigabe abgelaufen oder widerrufen. Bitte erneut Gmail verbinden (Testmodus häufig nach 7 Tagen).")
            }
            throw HSVGMError.message("Google-Anmeldung fehlgeschlagen (HTTP \(http.statusCode)). Desktop-Client, Testnutzer und Gmail-API prüfen.")
        }
        let value = try JSONDecoder().decode(Token.self, from: data)
        let scopes = Set((value.scope ?? HSVGMOAuth.scope).split(separator: " ").map(String.init))
        guard scopes == Set([HSVGMOAuth.scope]), value.expires_in > 0, !value.access_token.isEmpty,
              !value.access_token.contains(where: \.isNewline), (value.token_type ?? "Bearer").lowercased() == "bearer" else {
            throw HSVGMError.message("Unerwartete Google-Freigabe. Ausschließlich gmail.send zulassen; ggf. separates StatBar-Projekt verwenden.")
        }
        return value
    }
    private func accessToken() async throws -> String {
        guard var value = credentials, let refresh = value.refreshToken else { throw HSVGMError.message("Bitte zuerst Gmail verbinden.") }
        if let access = value.accessToken, (value.expiresAt ?? .distantPast).timeIntervalSinceNow > 60 { return access }
        var fields = ["client_id": value.config.clientID, "refresh_token": refresh, "grant_type": "refresh_token"]
        if let secret = value.config.clientSecret { fields["client_secret"] = secret }
        let result = try await token(fields)
        value.accessToken = result.access_token
        value.refreshToken = result.refresh_token ?? refresh
        value.expiresAt = Date().addingTimeInterval(Double(result.expires_in))
        try HSVGMSecrets.save(value); credentials = value
        return result.access_token
    }
    func previousSend(_ envelope: HSVGMEnvelope) -> String? {
        let records = UserDefaults.standard.dictionary(forKey: "StatBar.Gmail.SentReports.v1") as? [String: Date] ?? [:]
        return records[envelope.fingerprint].map { $0.formatted(date: .abbreviated, time: .shortened) }
    }
    func pendingAttempt(_ envelope: HSVGMEnvelope) -> String? {
        let values = UserDefaults.standard.dictionary(forKey: "StatBar.Gmail.PendingReports.v1") as? [String: Date] ?? [:]
        return values[envelope.fingerprint].map { $0.formatted(date: .abbreviated, time: .shortened) }
    }
    private func attempt(_ envelope: HSVGMEnvelope, pending: Bool) {
        var values = UserDefaults.standard.dictionary(forKey: "StatBar.Gmail.PendingReports.v1") as? [String: Date] ?? [:]
        values = values.filter { Date().timeIntervalSince($0.value) < 365 * 86400 }
        if pending { values[envelope.fingerprint] = Date() } else { values.removeValue(forKey: envelope.fingerprint) }
        UserDefaults.standard.set(values, forKey: "StatBar.Gmail.PendingReports.v1")
    }
    func send(_ envelope: HSVGMEnvelope) {
        guard !busy, connected else { return }
        guard !UserDefaults.standard.bool(forKey: "StatBar.HSVFan.Spoiler.v1"), envelope.recipient == HSVGMOAuth.recipient else { status = "Versand gesperrt: Spoilerschutz oder abweichender Empfänger."; return }
        busy = true; status = "Bericht wird direkt über Gmail gesendet …"
        operation = Task {
            defer { busy = false; operation = nil }
            var submitted = false
            do {
                let access = try await accessToken()
                try Task.checkCancellation()
                guard !UserDefaults.standard.bool(forKey: "StatBar.HSVFan.Spoiler.v1") else { throw HSVGMError.message("Versand wegen Spoilerschutz abgebrochen.") }
                var request = URLRequest(url: URL(string: "https://gmail.googleapis.com/gmail/v1/users/marc.reichpietsch%40gmail.com/messages/send")!)
                request.httpMethod = "POST"; request.setValue("Bearer " + access, forHTTPHeaderField: "Authorization")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONEncoder().encode(["raw": HSVGMOAuth.b64url(try envelope.mime())])
                attempt(envelope, pending: true)
                submitted = true
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw HSVGMError.message("Versandstatus unklar. Gesendet-Ordner in Gmail prüfen; nicht blind erneut senden.") }
                guard (200..<300).contains(http.statusCode) else {
                    if http.statusCode == 401 { attempt(envelope, pending: false); throw HSVGMError.message("Gmail-Anmeldung nicht mehr gültig. Erneut verbinden; diese Mail wurde nicht als gesendet bestätigt.") }
                    if http.statusCode == 403 || http.statusCode == 404 { attempt(envelope, pending: false); throw HSVGMError.message("Gmail verweigert den Versand (HTTP \(http.statusCode)). Mit marc.reichpietsch@gmail.com anmelden, Gmail-API und gmail.send prüfen.") }
                    throw HSVGMError.message("Gmail meldet HTTP \(http.statusCode). Keine Versandbestätigung. Vor erneutem Versuch den Gesendet-Ordner prüfen.")
                }
                let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                guard let id = object?["id"] as? String, !id.isEmpty else { throw HSVGMError.message("Gmail-Antwort ohne Nachrichten-ID. Versandstatus unklar; Gesendet-Ordner prüfen.") }
                attempt(envelope, pending: false)
                var records = UserDefaults.standard.dictionary(forKey: "StatBar.Gmail.SentReports.v1") as? [String: Date] ?? [:]
                records = records.filter { Date().timeIntervalSince($0.value) < 365 * 86400 }; records[envelope.fingerprint] = Date()
                UserDefaults.standard.set(records, forKey: "StatBar.Gmail.SentReports.v1")
                status = "Gmail hat den Versand an \(envelope.recipient) bestätigt. Das ist keine Zustellgarantie für den Posteingang."
            } catch let error as HSVGMError { status = error.localizedDescription }
            catch { status = submitted ? "Versandstatus unklar (Netz-/Antwortfehler). Gesendet-Ordner prüfen; kein automatischer Wiederholungsversuch." : "Keine Mail übergeben. Verbindung/Schlüsselbund prüfen und erneut versuchen." }
        }
    }
}
