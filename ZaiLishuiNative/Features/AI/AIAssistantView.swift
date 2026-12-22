import SwiftUI

/// AI在溧水：与安卓一致的微信式气泡（AI白底黑字、我绿底黑字）、新建聊天、
/// 每天免费1000次（服务端计数并回 free_left/balance，如实显示）。
struct AIAssistantView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var messages: [ChatMessage] = [
        ChatMessage(text: "你好，我是 AI在溧水。找工作、吃喝玩乐、算工资、写文案、翻译，都可以问我。", isMine: false)
    ]
    @State private var draft: String = ""
    @State private var isSending: Bool = false
    @State private var freeLeft: Int?
    @State private var balance: Int?

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(messages) { m in
                            HStack {
                                if m.isMine { Spacer(minLength: 48) }
                                Text(m.text)
                                    .padding(.horizontal, 12).padding(.vertical, 9)
                                    .background(m.isMine ? Color(red: 0.58, green: 0.93, blue: 0.41) : Color.white)
                                    .foregroundColor(.black)
                                    .cornerRadius(10)
                                if !m.isMine { Spacer(minLength: 48) }
                            }.id(m.id)
                        }
                        if isSending {
                            HStack { ProgressView(); Text("正在想…")
                                .font(.footnote).foregroundColor(ZLSTheme.textSecondary); Spacer() }
                        }
                    }.padding()
                }
                .background(Color(red: 0.93, green: 0.93, blue: 0.93))
                .onChange(of: messages.count) { _ in
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }

            Text(freeText).font(.caption)
                .foregroundColor(ZLSTheme.textSecondary).padding(.vertical, 4)

            HStack(spacing: 8) {
                TextField(session.isGuest ? "登录后就能和AI聊天" : "问点什么…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .disabled(session.isGuest)
                Button("发送") { Task { await send() } }
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || isSending || session.isGuest)
            }.padding()
        }
        .navigationTitle("AI在溧水")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { newChat() } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel("新建聊天")
            }
        }
        .task { await loadPoints() }
    }

    private var freeText: String {
        if session.isGuest { return "每天免费\(AppConfig.aiFreePerDay)次，登录后使用" }
        if let f = freeLeft {
            return "今日免费还剩 \(f) 次" + (balance.map { " · 我的积分 \($0)" } ?? "")
        }
        return "每天免费\(AppConfig.aiFreePerDay)次，超出每次扣1积分"
    }

    private func newChat() {
        messages = [ChatMessage(text: "新聊天开始了，想问点什么？找工作、吃喝玩乐、算工资都可以。", isMine: false)]
    }

    private func loadPoints() async {
        guard !session.isGuest else { return }
        if let p = try? await APIClient.myPoints() {
            balance = p.balance; freeLeft = p.freeLeft
        }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        messages.append(ChatMessage(text: text, isMine: true))
        draft = ""; isSending = true
        defer { isSending = false }
        let history: [[String: String]] = messages.suffix(12).map {
            ["role": $0.isMine ? "user" : "assistant", "content": $0.text]
        }
        do {
            let r = try await APIClient.aiChat(messages: history)
            messages.append(ChatMessage(text: r.reply, isMine: false))
            if let f = r.freeLeft { freeLeft = f }
            if let b = r.balance { balance = b }
        } catch {
            let msg = (error as? LocalizedError)?.errorDescription ?? "AI暂时没连上，请稍后再试"
            messages.append(ChatMessage(text: "\(msg)（不扣积分）", isMine: false))
        }
    }
}
