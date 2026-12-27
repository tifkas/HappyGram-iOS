import SwiftUI

// Общая лента для групп и каналов
struct Line: Identifiable, Equatable { let id: Int; let author: String; let text: String; let mine: Bool }

struct Feed: View {
    let title: String
    let load: () async throws -> [Line]
    let send: ((String) async throws -> Void)?
    @State private var lines: [Line] = []
    @State private var draft = ""
    @State private var error = ""
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(lines) { l in
                    VStack(alignment: .leading, spacing: 2) {
                        if !l.author.isEmpty && !l.mine { Text(l.author).font(.caption.bold()).foregroundStyle(.tint) }
                        Text(l.text).textSelection(.enabled)
                    }
                    .padding(12)
                    .background(l.mine ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(Color(.secondarySystemBackground)), in: .rect(cornerRadius: 18))
                    .frame(maxWidth: .infinity, alignment: l.mine ? .trailing : .leading)
                }
            }.padding(12)
        }
        .defaultScrollAnchor(.bottom)
        .safeAreaInset(edge: .bottom) {
            VStack {
                if !error.isEmpty { Text(error).font(.footnote).padding(8).glassEffect() }
                if send != nil {
                    HStack {
                        TextField("Сообщение", text: $draft, axis: .vertical).lineLimit(1...5).field()
                        Button("Отправить", systemImage: "arrow.up") { post() }.labelStyle(.iconOnly).buttonStyle(.glassProminent).disabled(draft.isEmpty)
                    }
                }
            }.padding(.horizontal, 12).padding(.bottom, 6)
        }
        .navigationTitle(title).toolbar(.hidden, for: .tabBar)
        .task { while !Task.isCancelled { await refresh(); try? await Task.sleep(for: .seconds(4)) } }
    }
    func refresh() async {
        do { let new = try await load(); if new != lines { withAnimation(.snappy) { lines = new } } }
        catch { self.error = error.localizedDescription }
    }
    func post() {
        let text = draft; draft = ""
        Task {
            do { try await send?(text); error = ""; await refresh() }
            catch { self.error = error.localizedDescription; draft = text }
        }
    }
}

struct Item: Identifiable, Hashable { let id: Int; let title: String; let sub: String; var owner = false; var joined = true }

struct GroupsView: View {
    @EnvironmentObject var store: Store
    @State private var items: [Item] = []
    @State private var creating = false
    @State private var title = ""
    @State private var members = ""
    @State private var code = ""
    @State private var error = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { g in NavigationLink(value: g) { Label(g.title, systemImage: "person.3.fill") } }
                Section("Вступить по приглашению") {
                    TextField("Код", text: $code).textInputAutocapitalization(.never)
                    Button("Вступить") { run(["action": "join", "code": code.components(separatedBy: "/").last ?? code]) }.disabled(code.isEmpty)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Группы")
            .toolbar { Button("Создать", systemImage: "plus") { creating = true } }
            .alert("Новая группа", isPresented: $creating) {
                TextField("Название", text: $title)
                TextField("Ники через запятую", text: $members).textInputAutocapitalization(.never)
                Button("Создать") {
                    run(["action": "create", "title": title, "members": members.split { ", @".contains($0) }.map(String.init)])
                }
                Button("Отмена", role: .cancel) {}
            }
            .navigationDestination(for: Item.self) { g in
                Feed(title: g.title, load: {
                    let rows = try await store.api("groups.php?action=history&group_id=\(g.id)")["messages"] as? [J] ?? []
                    return rows.filter { str($0["deleted_at"]).isEmpty }.map { Line(id: num($0["id"]), author: str($0["nickname"]), text: str($0["text"]), mine: num($0["sender_id"]) == num(store.me["id"])) }
                }, send: { _ = try await store.api("groups.php", ["action": "send", "group_id": g.id, "text": $0]) })
            }
            .task { await reload() }
            .refreshable { await reload() }
        }
    }
    func run(_ body: J) {
        Task {
            do { _ = try await store.api("groups.php", body); error = ""; title = ""; members = ""; code = ""; await reload() }
            catch { self.error = error.localizedDescription }
        }
    }
    func reload() async {
        do { items = (try await store.api("groups.php?action=list")["groups"] as? [J] ?? []).map { Item(id: num($0["id"]), title: str($0["title"]), sub: "") } }
        catch { self.error = error.localizedDescription }
    }
}

struct ChannelsView: View {
    @EnvironmentObject var store: Store
    @State private var items: [Item] = []
    @State private var q = ""
    @State private var creating = false
    @State private var title = ""
    @State private var slug = ""
    @State private var error = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { c in
                    NavigationLink(value: c) { VStack(alignment: .leading) { Text(c.title).bold(); Text(c.sub).foregroundStyle(.secondary) } }
                        .swipeActions {
                            if !c.owner { Button(c.joined ? "Выйти" : "Подписаться") { run("channels/join.php", ["channel_id": c.id, "action": c.joined ? "leave" : "join"]) } }
                        }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Каналы")
            .searchable(text: $q, prompt: "Найти канал")
            .toolbar { Button("Создать", systemImage: "plus") { creating = true } }
            .alert("Новый канал", isPresented: $creating) {
                TextField("Название", text: $title)
                TextField("Ссылка (латиницей)", text: $slug).textInputAutocapitalization(.never)
                Button("Создать") { run("channels/create.php", ["title": title, "slug": slug, "description": ""]) }
                Button("Отмена", role: .cancel) {}
            }
            .navigationDestination(for: Item.self) { c in
                Feed(title: c.title, load: {
                    let rows = try await store.api("channels/posts.php?channel_id=\(c.id)")["posts"] as? [J] ?? []
                    return rows.reversed().map { Line(id: num($0["id"]), author: "", text: str($0["text"]), mine: false) }
                }, send: c.owner ? { _ = try await store.api("channels/posts.php", ["channel_id": c.id, "text": $0]) } : nil)
            }
            .task(id: q) { await reload() }
            .refreshable { await reload() }
        }
    }
    func run(_ path: String, _ body: J) {
        Task {
            do { _ = try await store.api(path, body); error = ""; await reload() }
            catch { self.error = error.localizedDescription }
        }
    }
    func reload() async {
        let s = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        guard let rows = try? await store.api("channels/search.php?q=" + s)["channels"] as? [J] else { return }
        items = rows.map { Item(id: num($0["id"]), title: str($0["title"]), sub: "Подписчиков: \(num($0["members"]))", owner: $0["isOwner"] as? Bool ?? false, joined: $0["joined"] as? Bool ?? false) }
    }
}
