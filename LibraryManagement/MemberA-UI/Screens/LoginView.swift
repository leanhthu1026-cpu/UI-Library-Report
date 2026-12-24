import SwiftUI
import UIKit

/// Đăng nhập. Không có chỗ chọn role: email quyết định role.
struct LoginView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(Router.self) private var router
    @State private var email = ""
    @State private var password = ""
    @State private var problem: SignInProblem?
    @State private var emailShakes = 0
    @State private var passwordShakes = 0

    private var canSignIn: Bool { email.contains("@") && password.count >= 6 }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                DoodleWheel().rises(0)
                VStack(spacing: 6) {
                    HoppingText("Library", size: 54, colors: [0xE8573B, 0xC97A00, 0x3C8F46, 0x2C86BD, 0x7D59C4, 0xD14D7E]
                        .map { Color(hex: $0) })
                    Text(t("Pick a book, start a story", "Chọn sách, mở chuyện"))
                        .font(LibraryFont.hand(18))
                        .foregroundStyle(Palette.soft)
                }
                .padding(.bottom, 6)
                .rises(1)
                CrayonField(prompt: "Email", text: $email, kind: .email)
                    .shakes(emailShakes)
                    .rises(2)
                CrayonField(prompt: t("Password", "Mật khẩu"), text: $password, kind: .password)
                    .shakes(passwordShakes)
                    .rises(3)
                Text(problem?.text ?? "")
                    .multilineTextAlignment(.center)
                    .font(LibraryFont.bold(15))
                    .foregroundStyle(Palette.tone(.bad))
                    .frame(minHeight: 24)
                CrayonButton(t("Sign In", "Đăng nhập"), action: signIn)
                    .disabled(!canSignIn)
                    .rises(4)
            }
            .padding(.horizontal, Palette.margin)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: email) { problem = nil }
        .onChange(of: password) { problem = nil }
        .onSubmit { if canSignIn { signIn() } }
    }

    private func signIn() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        router.reset()
        problem = nil
        withAnimation { router.isLoading = true }
        Task {
            let result = await store.signIn(email: email, password: password)
            withAnimation { router.isLoading = false }
            if let result { show(result) }
        }
    }

    private func show(_ result: SignInProblem) {
        problem = result
        switch result {
        case .unknownEmail: emailShakes += 1
        case .wrongPassword: passwordShakes += 1
        default:
            emailShakes += 1
            passwordShakes += 1
        }
    }
}

/// Vòng hình vẽ quay chậm quanh bạn nhỏ đang đọc sách.
private struct DoodleWheel: View {
    private let doodles = ["sun", "fish", "star", "plane", "apple", "cat", "rainbow", "rocket", "flower", "pencil"]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: prefersCalm)) { timeline in
            let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60) * 6
            ZStack {
                ForEach(doodles.indices, id: \.self) { index in
                    let angle = Double(index) * 36 + (prefersCalm ? 0 : turn)
                    Drawing("d-" + doodles[index], 60)
                        .rotationEffect(.degrees(-angle))
                        .offset(y: -164)
                        .rotationEffect(.degrees(angle))
                }
            }
        }
        .frame(width: 390, height: 390)
        .offset(y: 5)
        .overlay(alignment: .top) {
            Drawing("kid", 250, 234).sways(lift: 3, tilt: 0.8).padding(.top, 76)
        }
        .frame(height: 318, alignment: .top)
        .mask {
            LinearGradient(colors: [.black, .black, .black, .black, .clear], startPoint: .top, endPoint: .bottom)
                .padding(.horizontal, -Palette.margin)
        }
        .frame(minWidth: 0, maxWidth: .infinity)     // vòng tròn rộng hơn lề một chút, không đẩy trang rộng ra
        .accessibilityHidden(true)
    }
}

// MARK: - Đang tải, mất kết nối

struct LoadingView: View {
    @State private var progress: CGFloat = 0

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .leading) {
                squiggle
                    .trim(from: 0, to: progress)
                    .stroke(Color(hex: 0xFF7F66), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .frame(width: 300, height: 90)
                Drawing("d-pencil", 64).offset(x: -10 + progress * 276, y: -18)
            }
            .frame(width: 300, height: 100)
            Text(t("Opening the library...", "Đang mở thư viện..."))
                .font(LibraryFont.title(25))
                .foregroundStyle(Palette.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Palette.ground(.borrower, isDark: Look.shared.isDark).ignoresSafeArea() }
        .onAppear { withAnimation(.easeInOut(duration: 1.1)) { progress = 1 } }
    }

    private var squiggle: Path {
        Path { path in
            path.move(to: CGPoint(x: 10, y: 60))
            for index in 0..<7 {
                let start = 10 + CGFloat(index) * 40
                path.addQuadCurve(to: CGPoint(x: start + 40, y: 60),
                                  control: CGPoint(x: start + 20, y: index.isMultiple(of: 2) ? 16 : 104))
            }
        }
    }
}

/// Dành cho lúc nối Firebase: hiện trang này khi tải sách bị lỗi, `retry` thì tải lại.
struct NoConnectionView: View {
    let retry: () -> Void

    var body: some View {
        EmptyPage(drawing: "kid-sad", title: t("No connection", "Mất kết nối"),
                  message: t("We could not load the books.\nCheck your connection and try again.",
                             "Chưa tải được sách.\nKiểm tra mạng rồi thử lại nhé."),
                  width: 170, height: 178) {
            CrayonButton(t("Try again", "Thử lại"), action: retry)
        }
        .frame(maxHeight: .infinity)
        .background { Palette.ground(.borrower, isDark: Look.shared.isDark).ignoresSafeArea() }
    }
}

#Preview("No connection") { NoConnectionView {} }
