import SwiftUI

struct Row: Identifiable, Hashable { let id: Int; let name: String; let sub: String; var unread = 0 }

struct Home: View {
    @EnvironmentObject var store: Store
    @AppStorage("notifications") private var notifications = true
    var body: some View {
        TabView {
            Tab("Чаты", systemImage: "bubble.left.and.bubble.right.fill") { ChatList() }
            Tab("Группы", systemImage: "person.3.fill") { GroupsView() }
            Tab("Каналы", systemImage: "megaphone.fill") { ChannelsView() }
            Tab("Ещё", systemImage: "ellipsis.circle.fill") { MoreView() }
            Tab(role: .search) { SearchView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .task { if let u = try? await store.api("me.php")["user"] as? J { store.me = u } }
        .task(id: notifications) {
            if notifications { Notify.shared.start() }
            var seen: [Int: Int]?
            while !Task.isCancelled {
                if let list = try? await store.api("chats.php")["chats"] as? [J] {
                    var now: [Int: Int] = [:]
                    for c in list {
                        let id = num(c["chat_id"]); now[id] = num(c["unread"])
                        if notifications, let seen, now[id]! > seen[id, default: 0] { Notify.shared.show(str(c["peer_nickname"]), str(c["last_text"])) }
                    }
                    seen = now
                }
                try? await Task.sleep(for: .seconds(6))
            }
        }
    }
}

struct Avatar: View {
    let name: String
    var body: some View {
        Text(String(name.prefix(1)).uppercased()).font(.headline).foregroundStyle(.white)
            .frame(width: 48, height: 48).background(Color.accentColor.gradient, in: .circle)
    }
}

struct ChatList: View {
    @EnvironmentObject var store: Store
    @State private var rows: [Row] = []
    @State private var searchText = ""
    @State private var error = ""
    @State private var pinned: Set<Int> = Set(UserDefaults.standard.string(forKey: "pinnedChats")?
        .split(separator: ",").compactMap { Int($0) } ?? [])
    private var filteredRows: [Row] {
        let matches = searchText.isEmpty ? rows : rows.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.sub.localizedCaseInsensitiveContains(searchText)
        }
        return matches.sorted {
            let aPinned = pinned.contains($0.id)
            let bPinned = pinned.contains($1.id)
            if aPinned != bPinned { return aPinned }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
    var body: some View {
        NavigationStack {
            List(filteredRows) { c in
                NavigationLink(value: c) {
                    HStack {
                        Avatar(name: c.name)
                        VStack(alignment: .leading) {
                            Text(c.name).bold()
                            Text(c.sub).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }.badge(c.unread)
                    .swipeActions(edge: .leading) {
                        Button(pinned.contains(c.id) ? "Открепить" : "Закрепить", systemImage: pinned.contains(c.id) ? "pin.slash" : "pin") {
                            togglePin(c.id)
                        }.tint(.orange)
                    }
            }
            .listStyle(.plain)
            .searchable(text: $searchText, prompt: "Поиск чатов")
            .overlay { if filteredRows.isEmpty { ContentUnavailableView(error.isEmpty ? "Чатов не найдено" : error, systemImage: "bubble", description: Text("Найдите друга через поиск")) } }
            .navigationTitle("Чаты")
            .navigationDestination(for: Row.self) { ChatView(chat: $0.id, title: $0.name) }
            .task {
                while !Task.isCancelled {
                    do {
                        let list = try await store.api("chats.php")["chats"] as? [J] ?? []
                        rows = list.map { Row(id: num($0["chat_id"]), name: str($0["peer_nickname"]), sub: str($0["last_text"]), unread: num($0["unread"])) }
                        error = ""
                    } catch { self.error = error.localizedDescription }
                    try? await Task.sleep(for: .seconds(5))
                }
            }
        }
    }
    func togglePin(_ id: Int) {
        if pinned.contains(id) { pinned.remove(id) } else { pinned.insert(id) }
        UserDefaults.standard.set(pinned.sorted().map(String.init).joined(separator: ","), forKey: "pinnedChats")
    }
}

struct SearchView: View {
    @EnvironmentObject var store: Store
    @State private var q = ""
    @State private var users: [Row] = []
    @State private var open: Row?
    var body: some View {
        NavigationStack {
            List(users) { u in
                Button {
                    Task {
                        if let d = try? await store.api("chats.php", ["user_id": u.id]) { open = Row(id: num(d["chat_id"]), name: u.name, sub: "") }
                    }
                } label: { HStack { Avatar(name: u.name); VStack(alignment: .leading) { Text(u.name); Text(u.sub).foregroundStyle(.secondary) } } }
            }
            .navigationTitle("Поиск")
            .searchable(text: $q, prompt: "Имя или ник")
            .navigationDestination(item: $open) { ChatView(chat: $0.id, title: $0.name) }
            .task(id: q) {
                guard q.count > 1, let s = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { users = []; return }
                try? await Task.sleep(for: .milliseconds(300))
                let list = (try? await store.api("search_users.php?q=" + s))?["users"] as? [J] ?? []
                users = list.map { Row(id: num($0["id"]), name: str($0["nickname"]).isEmpty ? str($0["username"]) : str($0["nickname"]), sub: "@" + str($0["username"])) }
            }
        }
    }
}
