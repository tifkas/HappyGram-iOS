import SwiftUI
import PhotosUI

struct Msg: Identifiable, Equatable { let id: Int; let mine: Bool; let text: String; let time: String; let reactions: String; let type: String; let media: URL? }

struct ChatView: View {
    @EnvironmentObject var store: Store
    let chat: Int
    let title: String
    @State private var list: [Msg] = []
    @State private var draft = ""
    @State private var editing: Int?
    @State private var error = ""
    @State private var calling = false
    @State private var searchText = ""
    @State private var photo: PhotosPickerItem?
    @StateObject private var voice = Voice()
    private var filteredList: [Msg] {
        guard !searchText.isEmpty else { return list }
        return list.filter {
            $0.text.localizedCaseInsensitiveContains(searchText) ||
            $0.reactions.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 6) { ForEach(filteredList) { bubble($0) } }.padding(12)
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Поиск в чате")
        .defaultScrollAnchor(.bottom)
        .safeAreaInset(edge: .bottom) {
            VStack {
                if !error.isEmpty { Text(error).font(.footnote).padding(8).glassEffect() }
                GlassEffectContainer {
                    HStack(alignment: .bottom) {
                        PhotosPicker(selection: $photo, matching: .images) { Image(systemName: "photo").frame(width: 30, height: 34) }
                            .buttonStyle(.glass).buttonBorderShape(.circle)
                        Button { mic() } label: { Image(systemName: voice.recording ? "stop.fill" : "mic.fill").frame(width: 30, height: 34) }
                            .buttonStyle(.glass).buttonBorderShape(.circle).tint(voice.recording ? .red : nil)
                        TextField("Сообщение", text: $draft, axis: .vertical).lineLimit(1...5)
                            .padding(12).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                        Button { send() } label: { Image(systemName: editing == nil ? "arrow.up" : "checkmark").font(.title3.bold()).frame(width: 30, height: 34) }
                            .buttonStyle(.glassProminent).buttonBorderShape(.circle)
                            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }.padding(.horizontal, 12).padding(.bottom, 6)
        }
        .onChange(of: photo) {
            guard let item = photo else { return }
            photo = nil
            Task {
                guard let raw = try? await item.loadTransferable(type: Data.self), let jpg = UIImage(data: raw)?.jpegData(compressionQuality: 0.8) else { error = "Не удалось открыть фото"; return }
                await sendMedia(jpg, name: "photo.jpg", mime: "image/jpeg", type: "image")
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar { Button("Позвонить", systemImage: "phone") { calling = true } }
        .alert("Извините, временно недоступно", isPresented: $calling) { Button("Понятно", role: .cancel) {} } message: {
            Text("Разрабатываем функцию для наилучшего использования.")
        }
        .onAppear {
            draft = UserDefaults.standard.string(forKey: "draft.\(chat)") ?? ""
        }
        .onChange(of: draft) {
            UserDefaults.standard.set(draft.isEmpty ? nil : draft, forKey: "draft.\(chat)")
        }
        .task { while !Task.isCancelled { await load(); try? await Task.sleep(for: .seconds(3)) } }
    }

    func bubble(_ m: Msg) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            if m.type == "image", let url = m.media {
                AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { ProgressView().frame(width: 220, height: 160) }
                    .frame(maxWidth: 260, maxHeight: 320).clipShape(.rect(cornerRadius: 14))
            } else if m.type == "voice", let url = m.media {
                Button("Голосовое", systemImage: "play.circle.fill") { voice.play(url) }.font(.headline)
            } else {
                Text(m.text).textSelection(.enabled)
            }
            Text(m.reactions.isEmpty ? m.time : m.reactions + "  " + m.time).font(.caption2).opacity(0.7)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .foregroundStyle(m.mine ? Color.white : Color.primary)
        .background(m.mine ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemBackground)), in: .rect(cornerRadius: 20))
        .contextMenu {
            ForEach(["👍", "❤️", "😂"], id: \.self) { e in Button(e) { act("react.php", ["message_id": m.id, "emoji": e]) } }
            Button("Копировать", systemImage: "doc.on.doc") { UIPasteboard.general.string = m.text }
            if m.mine {
                if m.type == "text" { Button("Изменить", systemImage: "pencil") { editing = m.id; draft = m.text } }
                Button("Удалить", systemImage: "trash", role: .destructive) { act("msg_extra.php", ["action": "delete", "message_id": m.id]) }
            }
        }
        .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
    }

    func load() async {
        guard let rows = try? await store.api("messages.php?chat_id=\(chat)")["messages"] as? [J] else { return }
        let new = rows.filter { str($0["deleted_at"]).isEmpty }.map { m in
            let type = str(m["type"]).isEmpty ? "text" : str(m["type"])
            let text = type == "text" ? str(m["text"]) : "📎 Вложение"
            let path = str(m["media_path"])
            let media = path.isEmpty ? nil : URL(string: path, relativeTo: URL(string: "https://happygram.online/"))
            let re = (m["reactions"] as? [J] ?? []).map { str($0["emoji"]) }.joined()
            return Msg(id: num(m["id"]), mine: num(m["sender_id"]) == num(store.me["id"]), text: text, time: String(str(m["created_at"]).dropFirst(11).prefix(5)), reactions: re, type: type, media: media)
        }
        if new != list { withAnimation(.snappy) { list = new } }
    }

    func mic() {
        if voice.recording {
            if let (data, sec) = voice.stop() { Task { await sendMedia(data, name: "voice.m4a", mime: "audio/mp4", type: "voice", seconds: sec) } }
        } else { Task { await voice.start() } }
    }

    func sendMedia(_ data: Data, name: String, mime: String, type: String, seconds: Int = 0) async {
        do {
            let url = try await store.upload(data, name: name, mime: mime)
            _ = try await store.api("send_message.php", ["chat_id": chat, "type": type, "media_path": url, "duration_sec": seconds])
            error = ""; await load()
        } catch { self.error = error.localizedDescription }
    }

    func act(_ path: String, _ body: J) {
        Task {
            do { _ = try await store.api(path, body); error = ""; await load() }
            catch { self.error = error.localizedDescription }
        }
    }

    func send() {
        let text = draft, edit = editing
        draft = ""; editing = nil
        Task {
            do {
                if let edit { _ = try await store.api("msg_extra.php", ["action": "edit", "message_id": edit, "text": text]) }
                else { _ = try await store.api("send_message.php", ["chat_id": chat, "type": "text", "text": text]) }
                error = ""; await load()
            } catch { self.error = error.localizedDescription; draft = text; editing = edit }
        }
    }
}
