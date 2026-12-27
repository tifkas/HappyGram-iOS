import SwiftUI
import LocalAuthentication

// Блокировка по Face ID, скрытие экрана в переключателе приложений и тема
struct Guard<Content: View>: View {
    @ViewBuilder let content: Content
    @AppStorage("lock") private var lock = false
    @AppStorage("theme") private var theme = 0
    @Environment(\.scenePhase) private var phase
    @State private var locked = UserDefaults.standard.bool(forKey: "lock")

    var body: some View {
        content
            .overlay {
                if locked || (lock && phase != .active) {
                    ZStack {
                        Rectangle().fill(.background).ignoresSafeArea()
                        Button("Разблокировать", systemImage: "faceid") { unlock() }.buttonStyle(.glassProminent)
                    }
                }
            }
            .preferredColorScheme(theme == 1 ? .light : theme == 2 ? .dark : nil)
            .task { if locked { unlock() } }
            .onChange(of: phase) { if phase == .background && lock { locked = true } }
    }

    func unlock() {
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Открыть HappyGram") { ok, _ in
            if ok { Task { @MainActor in locked = false } }
        }
    }
}
