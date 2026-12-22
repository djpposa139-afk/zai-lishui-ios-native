import SwiftUI

/// 我的：资料卡、积分、邀请好友、意见反馈、设置、退出登录。
struct ProfileView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var showFeedback: Bool = false
    @State private var points: Int?
    @State private var invited: Int?

    var body: some View {
        NavigationStack {
            List {
                profileCard
                pointsSection
                menuSection
                if session.isGuest {
                    Section {
                        Button("登录 / 注册") { session.signOut() }
                            .foregroundColor(ZLSTheme.primary)
                    }
                } else {
                    Section {
                        Button("退出登录", role: .destructive) { session.signOut() }
                    }
                }
            }
            .navigationTitle("我的")
            .task {
                if !session.isGuest, let p = try? await APIClient.myPoints() {
                    points = p.balance; invited = p.invited
                }
            }
            .sheet(isPresented: $showFeedback) {
                FeedbackView()
            }
        }
    }

    private var profileCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.circle.fill")
                .font(.system(size: 56))
                .foregroundColor(ZLSTheme.primary)
            VStack(alignment: .leading, spacing: 4) {
                Text(session.isGuest ? "游客" : (session.currentUser?.nickname ?? "溧水老乡"))
                    .font(.headline)
                Text(session.isGuest ? "登录后可上麦、聊天、拼单" : "ID：\(session.currentUser?.id ?? "-")")
                    .font(.caption)
                    .foregroundColor(ZLSTheme.textSecondary)
            }
        }
        .padding(.vertical, 6)
    }

    private var pointsSection: some View {
        Section("积分") {
            HStack {
                Label("我的积分", systemImage: "star.circle.fill")
                Spacer()
                Text(points.map { "\($0)" } ?? "-")
                    .foregroundColor(ZLSTheme.textSecondary)
            }
            HStack {
                Label("已邀请好友", systemImage: "person.2.fill")
                Spacer()
                Text(invited.map { "\($0) 人" } ?? "- 人")
                    .foregroundColor(ZLSTheme.textSecondary)
            }
            // TODO: 分享邀请链接（zailishui.cn）、邀请成功 +100 积分到账提示。
            Label("邀请好友得积分", systemImage: "gift.fill")
                .foregroundColor(ZLSTheme.primary)
        }
    }

    private var menuSection: some View {
        Section {
            NavigationLink {
                ChatListView()
            } label: {
                Label("好友聊天", systemImage: "message.fill")
            }
            NavigationLink {
                AIAssistantView()
            } label: {
                Label("AI在溧水", systemImage: "sparkles")
            }
            Button {
                showFeedback = true
            } label: {
                Label("意见反馈", systemImage: "envelope.fill")
                    .foregroundColor(ZLSTheme.textPrimary)
            }
            NavigationLink {
                ToolsView()
            } label: {
                Label("常用工具", systemImage: "wrench.and.screwdriver.fill")
            }
            HStack {
                Label("版本", systemImage: "info.circle.fill")
                Spacer()
                Text(AppConfig.appVersion).foregroundColor(ZLSTheme.textSecondary)
            }
        }
    }
}

/// 意见反馈占位。TODO: 接客服反馈系统（提交后有明确回执，不静默）。
struct FeedbackView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    @State private var isSubmitting: Bool = false
    @State private var result: String?
    private func submit() async {
        guard let token = TokenStore.accessToken() else { result = "请先登录再提交反馈"; return }
        isSubmitting = true; defer { isSubmitting = false }
        do {
            _ = try await APIClient.request(
                AppConfig.apiBaseURL.appendingPathComponent("api/feedback"),
                method: "POST", headers: ["Authorization": "Bearer \(token)"],
                body: ["kind": "suggest", "content": text, "mediaUrls": [String](),
                       "appVersion": AppConfig.appVersion])
            result = "已收到，桃子酱人工客服会尽快回复"
            text = ""
        } catch {
            result = (error as? LocalizedError)?.errorDescription ?? "提交失败，请稍后再试"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("说说你遇到的问题或建议") {
                    TextEditor(text: $text).frame(minHeight: 140)
                }
                if let result { Section { Text(result).font(.footnote) } }
                Section {
                    Button(isSubmitting ? "提交中…" : "提交反馈") {
                        Task { await submit() }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("意见反馈")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
