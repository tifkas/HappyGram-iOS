import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var nick = ""
    @State private var user = ""
    @State private var status = ""
    @AppStorage("lock") private var lock = false
    @AppStorage("theme") private var theme = 0
    @AppStorage("notifications") private var notifications = true
    var body: some View {
        Form {
                Section("Профиль") {
                    TextField("Имя", text: $nick)
                    TextField("Имя пользователя", text: $user).textInputAutocapitalization(.never)
                    Button("Сохранить") {
                        Task {
                            do {
                                let d = try await store.api("update_profile.php", ["nickname": nick, "username": user])
                                store.me = d["user"] as? J ?? store.me; status = "Сохранено"
                            } catch { status = error.localizedDescription }
                        }
                    }
                    if !status.isEmpty { Text(status).font(.footnote) }
                }
                Section("Оформление и защита") {
                    Picker("Тема", selection: $theme) { Text("Авто").tag(0); Text("Светлая").tag(1); Text("Тёмная").tag(2) }
                    Toggle("Блокировка по Face ID", isOn: $lock)
                    Toggle("Уведомления о сообщениях", isOn: $notifications)
                }
                Button("Выйти из аккаунта", role: .destructive) { store.set(nil) }
        }
        .navigationTitle("Настройки")
        .onAppear { nick = str(store.me["nickname"]); user = str(store.me["username"]) }
    }
}
