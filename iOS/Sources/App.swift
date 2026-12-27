import SwiftUI
import Security

typealias J = [String: Any]
func str(_ v: Any?) -> String { v.map { $0 is NSNull ? "" : "\($0)" } ?? "" }
func num(_ v: Any?) -> Int { Int(str(v)) ?? 0 }

enum Token {
    static let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "hg_token"]
    static func read() -> String? {
        var out: AnyObject?
        SecItemCopyMatching(q.merging([kSecReturnData as String: true]) { a, _ in a } as CFDictionary, &out)
        return (out as? Data).flatMap { String(data: $0, encoding: .utf8) }
    }
    static func save(_ t: String?) {
        SecItemDelete(q as CFDictionary)
        if let t { SecItemAdd(q.merging([kSecValueData as String: Data(t.utf8), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { a, _ in a } as CFDictionary, nil) }
    }
}

struct Fail: LocalizedError { let errorDescription: String? }

@MainActor final class Store: ObservableObject {
    @Published var token = Token.read()
    @Published var me: J = [:]
    func set(_ t: String?) { Token.save(t); token = t; if t == nil { me = [:] } }
    func upload(_ data: Data, name: String, mime: String) async throws -> String {
        let b = UUID().uuidString
        var r = URLRequest(url: URL(string: "https://happygram.online/api/upload.php")!)
        r.httpMethod = "POST"
        r.setValue("Bearer " + (token ?? ""), forHTTPHeaderField: "Authorization")
        r.setValue("multipart/form-data; boundary=" + b, forHTTPHeaderField: "Content-Type")
        var body = Data("--\(b)\r\nContent-Disposition: form-data; name=\"kind\"\r\n\r\nmedia\r\n--\(b)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8)
        body.append(data); body.append(Data("\r\n--\(b)--\r\n".utf8))
        let (out, _) = try await URLSession.shared.upload(for: r, from: body)
        let d = (try? JSONSerialization.jsonObject(with: out)) as? J ?? [:]
        guard let url = d["url"] as? String else { throw Fail(errorDescription: d["error"] as? String ?? "Не удалось загрузить файл") }
        return url
    }
    func api(_ path: String, _ body: J? = nil) async throws -> J {
        var r = URLRequest(url: URL(string: "https://happygram.online/api/" + path)!)
        if let token { r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body {
            r.httpMethod = "POST"
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: r)
        let d = (try? JSONSerialization.jsonObject(with: data)) as? J ?? [:]
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 && !me.isEmpty { set(nil) }
        if !(200..<300).contains(code) { throw Fail(errorDescription: d["error"] as? String ?? "Сервер не отвечает (\(code))") }
        return d
    }
}

@main struct HappyGramApp: App {
    @StateObject var store = Store()
    var body: some Scene {
        WindowGroup {
            Guard { if store.token == nil { LoginView() } else { Home() } }
                .environmentObject(store)
                .tint(Color(red: 0.53, green: 0.45, blue: 0.88))
        }
    }
}
