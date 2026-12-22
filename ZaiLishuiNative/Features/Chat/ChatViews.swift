import SwiftUI

/// 好友聊天列表占位。TODO: 好友/会话接口、离线缓存（7 天规则）、端到端加密后接。
struct ChatListView: View {
    var body: some View {
        List {
            Text("好友和聊天记录接入中，登录后在这里和老乡聊天、语音、视频。")
                .font(.footnote)
                .foregroundColor(ZLSTheme.textSecondary)
        }
        .navigationTitle("好友聊天")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 一对一聊天页占位：消息气泡 + 语音/视频通话入口。
/// TODO: WebRTC 通话（中转优先、秒接通）、媒体发送、本地缓存。
struct ChatView: View {
    let friendNickname: String
    @State private var messages: [ChatMessage] = []
    @State private var draft: String = ""

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(messages) { message in
                        HStack {
                            if message.isMine { Spacer() }
                            Text(message.text)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(message.isMine ? ZLSTheme.primary : ZLSTheme.card)
                                .foregroundColor(message.isMine ? .white : ZLSTheme.textPrimary)
                                .cornerRadius(16)
                            if !message.isMine { Spacer() }
                        }
                    }
                }
                .padding()
            }
            HStack(spacing: 8) {
                TextField("输入消息…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                Button("发送") {
                    let text = draft.trimmingCharacters(in: .whitespaces)
                    guard !text.isEmpty else { return }
                    messages.append(ChatMessage(text: text, isMine: true))
                    draft = ""
                }
            }
            .padding()
        }
        .navigationTitle(friendNickname)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    // TODO: 发起语音通话（WebRTC）。
                } label: { Image(systemName: "phone.fill") }
                Button {
                    // TODO: 发起视频通话（WebRTC）。
                } label: { Image(systemName: "video.fill") }
            }
        }
    }
}
