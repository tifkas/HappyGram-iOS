import SwiftUI
import UserNotifications

struct MoreView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink { AIView() } label: { Label("Cocoon AI", systemImage: "sparkles") }
                NavigationLink { GiftsView() } label: { Label("Подарки и звёзды", systemImage: "gift.fill") }
                NavigationLink { SettingsView() } label: { Label("Настройки", systemImage: "gearshape.fill") }
            }.navigationTitle("Ещё")
        }
    }
}

struct AIView: View {
    @EnvironmentObject var store: Store
    @State private var history: [[String: String]] = []
    @State private var draft = ""
    @State private var picture: URL?
    @State private var busy = false
    @State private var error = ""
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(Array(history.enumerated()), id: \.offset) { _, m in
                    Text(m["content"] ?? "").textSelection(.enabled).padding(12)
                        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 18))
                        .frame(maxWidth: .infinity, alignment: m["role"] == "user" ? .trailing : .leading)
                }
                if let picture { AsyncImage(url: picture) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }.clipShape(.rect(cornerRadius: 18)) }
                if busy { ProgressView() }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }.padding(12)
        }
        .defaultScrollAnchor(.bottom)
        .safeAreaInset(edge: .bottom) {
            HStack {
                TextField("Спросите ИИ", text: $draft, axis: .vertical).lineLimit(1...5).field()
                Button("Картинка", systemImage: "paintbrush") { ask(image: true) }.labelStyle(.iconOnly).buttonStyle(.glass)
                Button("Отправить", systemImage: "arrow.up") { ask(image: false) }.labelStyle(.iconOnly).buttonStyle(.glassProminent)
            }.disabled(busy).padding(12)
        }
        .navigationTitle("Cocoon AI").toolbar(.hidden, for: .tabBar)
    }
    func ask(image: Bool) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""; busy = true; error = ""; history.append(["role": "user", "content": text])
        Task {
            do {
                if image {
                    let d = try await store.api("ai/image.php", ["prompt": text])
                    picture = URL(string: str(d["url"]), relativeTo: URL(string: "https://happygram.online/"))
                } else {
                    let d = try await store.api("ai/chat.php", ["lang": "ru", "messages": Array(history.suffix(16))])
                    history.append(["role": "assistant", "content": str(d["reply"])])
                }
            } catch { self.error = error.localizedDescription }
            busy = false
        }
    }
}

struct GiftsView: View {
    @EnvironmentObject var store: Store
    @State private var gifts: [J] = []
    @State private var balance = 0
    @State private var nick = ""
    @State private var status = ""
    @State private var busy = false
    var body: some View {
        List {
            Section { LabeledContent("Ваши звёзды", value: "⭐ \(balance)") }
            Section("Кому") { TextField("Имя пользователя", text: $nick).textInputAutocapitalization(.never).autocorrectionDisabled() }
            Section("Подарки") {
                ForEach(gifts.indices, id: \.self) { i in
                    Button("\(str(gifts[i]["emoji"]))  \(str(gifts[i]["name"])) · \(num(gifts[i]["price"])) ⭐") { send(str(gifts[i]["code"])) }
                        .disabled(nick.count < 2 || busy)
                }
            }
            if !status.isEmpty { Text(status) }
        }
        .navigationTitle("Подарки")
        .task { gifts = (try? await store.api("gifts/catalog.php"))?["gifts"] as? [J] ?? []; await wallet() }
    }
    func wallet() async { if let d = try? await store.api("stars.php?action=balance") { balance = num(d["balance"]) } }
    func send(_ code: String) {
        let name = nick.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        guard let q = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return }
        busy = true
        Task {
            do {
                let users = try await store.api("search_users.php?q=" + q)["users"] as? [J] ?? []
                // только точное совпадение ника, чтобы подарок не ушёл чужому человеку
                guard let u = users.first(where: { str($0["username"]).lowercased() == name }) else { throw Fail(errorDescription: "Пользователь не найден") }
                _ = try await store.api("gifts/send.php", ["recipientId": num(u["id"]), "giftCode": code])
                status = "Подарок отправлен"; await wallet()
            } catch { status = error.localizedDescription }
            busy = false
        }
    }
}

// Уведомления, пока приложение открыто
final class Notify: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notify()
    func start() {
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }
    func show(_ title: String, _ body: String) {
        let c = UNMutableNotificationContent(); c.title = title; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
