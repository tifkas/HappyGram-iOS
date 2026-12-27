import SwiftUI

struct LoginView: View {
    @EnvironmentObject var store: Store
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var step = ""
    @State private var challenge = ""
    @State private var error = ""

    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 54))
                Text("HappyGram").font(.largeTitle.bold())
                if step.isEmpty {
                    TextField("Email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().field()
                    SecureField("Пароль", text: $password).field()
                } else if step == "cloud" {
                    SecureField("Облачный пароль", text: $code).field()
                } else {
                    TextField(step == "mail" ? "Код из письма" : "Код 2FA", text: $code).keyboardType(.numberPad).field()
                }
                Button { go(register: false) } label: { Text(step.isEmpty ? "Войти" : "Подтвердить").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).controlSize(.large)
                Button(step.isEmpty ? "Создать аккаунт" : "Назад") {
                    if step.isEmpty { go(register: true) } else { step = ""; code = ""; error = "" }
                }.buttonStyle(.glass)
                if !error.isEmpty { Text(error).font(.footnote).multilineTextAlignment(.center) }
            }
            .padding(24).glassEffect(.regular, in: .rect(cornerRadius: 32)).padding(20)
        }
    }

    func go(register: Bool) {
        error = ""
        Task {
            do {
                let d: J
                switch step {
                case "mail": d = try await store.api("auth/verify-email.php", ["email": email, "code": code])
                case "cloud": d = try await store.api("cloud_login.php", ["challenge": challenge, "password": code])
                case "totp": d = try await store.api("login_totp.php", ["challenge": challenge, "code": code])
                default: d = try await store.api(register ? "auth/register.php" : "login.php", ["email": email, "password": password])
                }
                if let t = d["token"] as? String { store.set(t); return }
                challenge = str(d["challenge"]); code = ""
                if d["cloud_required"] != nil { step = "cloud" }
                else if d["totp_required"] != nil { step = "totp" }
                else if register { step = "mail" }
                else { step = ""; error = "Войдите с паролем" }
            } catch { self.error = error.localizedDescription }
        }
    }
}

extension View {
    func field() -> some View { padding(14).glassEffect(.regular.interactive(), in: .capsule) }
}
