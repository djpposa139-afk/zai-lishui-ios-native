import SwiftUI

/// AI在溧水：与安卓 1.0.88 一致——微信式气泡（AI白底黑字、我绿底黑字）、
/// 新建聊天、流式逐字进气泡、进页预热；顶部只显示「我的积分」，
/// 不显示今日免费剩余/超出扣积分提示，无黑底白字悬浮弹窗；
/// AI 头像为方形的在溧水 logo。
struct AIAssistantView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var messages: [ChatMessage] = [
        ChatMessage(text: "你好，我是 AI在溧水。找工作、吃喝玩乐、算工资、写文案、翻译，都可以问我。", isMine: false)
    ]
    @State private var draft: String = ""
    @State private var isSending: Bool = false
    @State private var balance: Int?

    var body: some View {
        VStack(spacing: 0) {
            // 顶部只留积分（与安卓 1.0.88 一致）
            HStack(spacing: 8) {
                Image("Logo")
                    .resizable().scaledToFill()
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Text("AI在溧水").font(.headline)
                Spacer()
                Text(balance.map { "我的积分 \($0)" } ?? "我的积分 —")
                    .font(.subheadline)
                    .foregroundColor(ZLSTheme.textSecondary)
            }
            .padding(.horizontal).padding(.vertical, 8)
            .background(Color.white)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(messages) { m in
                            HStack(alignment: .top, spacing: 8) {
                                if m.isMine {
                                    Spacer(minLength: 48)
                                } else {
                                    Image("Logo")
                                        .resizable().scaledToFill()
                                        .frame(width: 30, height: 30)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                }
                                Text(m.text.isEmpty ? "正在想…" : m.text)
                                    .padding(.horizontal, 12).padding(.vertical, 9)
                                    .background(m.isMine ? Color(red: 0.58, green: 0.93, blue: 0.41) : Color.white)
                                    .foregroundColor(.black)
                                    .cornerRadius(10)
                                if !m.isMine { Spacer(minLength: 48) }
                            }.id(m.id)
                        }
                    }.padding()
                }
                .background(Color(red: 0.93, green: 0.93, blue: 0.93))
                .onChange(of: messages) { _ in
                    if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }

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
        .task {
            await APIClient.aiPing()
            await loadPoints()
        }
    }

    private func newChat() {
        messages = [ChatMessage(text: "新聊天开始了，想问点什么？找工作、吃喝玩乐、算工资都可以。", isMine: false)]
    }

    private func loadPoints() async {
        guard !session.isGuest else { return }
        if let p = try? await APIClient.myPoints() {
            balance = p.balance
        }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        messages.append(ChatMessage(text: text, isMine: true))
        draft = ""; isSending = true
        defer { isSending = false }
        // 历史只带最近 6 条（与安卓一致，首字更快）
        let history: [[String: String]] = messages.suffix(6).map {
            ["role": $0.isMine ? "user" : "assistant", "content": $0.text]
        }
        // 先放一个空气泡，流式逐字往里填（同安卓/Muse，不在底部黑条显示）
        let bubble = ChatMessage(text: "", isMine: false)
        messages.append(bubble)
        do {
            let reply = try await APIClient.aiChatStream(
                messages: history,
                onDelta: { partial in
                    if let i = messages.firstIndex(where: { $0.id == bubble.id }) {
                        messages[i].text = partial
                    }
                },
                onBalance: { b in balance = b })
            if let i = messages.firstIndex(where: { $0.id == bubble.id }) {
                messages[i].text = reply
            }
            await loadPoints()
        } catch {
            let msg = (error as? LocalizedError)?.errorDescription ?? "AI暂时没连上，请稍后再试"
            if let i = messages.firstIndex(where: { $0.id == bubble.id }) {
                messages[i].text = "\(msg)（不扣积分）"
            }
        }
    }
}
