import SwiftUI

/// 房间页占位：麦位网格 + 公屏（消息/实时字幕）+ 上麦/静音/离开。
/// TODO（原生联调）：WebRTC 音频（先接通出声、密钥后台协商）、腾讯 TURN 中转优先、
/// 上麦者本地语音识别字幕实时上公屏。骨架阶段不假装已通话。
struct VoiceRoomView: View {
    let room: VoiceRoom
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: SessionStore

    @State private var seats: [MicSeat] = (1...8).map { MicSeat(id: $0) }
    @State private var messages: [PublicScreenMessage] = [
        PublicScreenMessage(nickname: "系统", text: "欢迎来到语音房，文明聊天。")
    ]
    @State private var draft: String = ""
    @State private var isOnMic: Bool = false
    @State private var isMuted: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            seatGrid
            captionBar
            publicScreen
            inputBar
            controlBar
        }
        .background(ZLSTheme.background)
        .navigationTitle(room.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var seatGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
            ForEach(seats) { seat in
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(seat.isEmpty ? Color.gray.opacity(0.2) : ZLSTheme.primary.opacity(0.2))
                            .frame(width: 56, height: 56)
                            .overlay(
                                Circle().stroke(seat.isSpeaking ? ZLSTheme.primary : Color.clear, lineWidth: 2)
                            )
                        Image(systemName: seat.isEmpty ? "plus" : "person.fill")
                            .foregroundColor(seat.isEmpty ? ZLSTheme.textSecondary : ZLSTheme.primary)
                        if seat.isMuted {
                            Image(systemName: "mic.slash.fill")
                                .font(.caption)
                                .foregroundColor(.red)
                                .offset(x: 18, y: 18)
                        }
                    }
                    Text(seat.nickname ?? "\(seat.id) 号麦")
                        .font(.caption)
                        .lineLimit(1)
                }
            }
        }
        .padding()
    }

    /// 公屏字幕条：谁在说话显示谁的字幕（骨架占位，识别逻辑后接）。
    private var captionBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "captions.bubble.fill").foregroundColor(ZLSTheme.primary)
            Text("实时字幕接入中，上麦说话后这里显示字幕")
                .font(.footnote)
                .foregroundColor(ZLSTheme.textSecondary)
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(ZLSTheme.primary.opacity(0.08))
    }

    private var publicScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(messages) { message in
                    HStack(alignment: .top, spacing: 6) {
                        Text(message.nickname)
                            .font(.footnote.bold())
                            .foregroundColor(ZLSTheme.primaryDark)
                        Text(message.text).font(.footnote)
                        Spacer()
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField(session.isGuest ? "游客只能听，登录后可发言" : "说点什么…", text: $draft)
                .textFieldStyle(.roundedBorder)
                .disabled(session.isGuest)
            Button("发送") { sendDraft() }
                .disabled(session.isGuest || draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private var controlBar: some View {
        HStack(spacing: 24) {
            controlButton(
                title: isOnMic ? "下麦" : "上麦",
                systemImage: isOnMic ? "mic.slash.circle.fill" : "mic.circle.fill",
                action: toggleMic
            )
            controlButton(
                title: isMuted ? "取消静音" : "静音",
                systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                action: { isMuted.toggle() }
            )
            controlButton(title: "离开", systemImage: "phone.down.fill") {
                dismiss()
            }
        }
        .padding()
    }

    private func controlButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.title2)
                Text(title).font(.caption)
            }
            .foregroundColor(ZLSTheme.primary)
            .frame(maxWidth: .infinity)
        }
        .disabled(session.isGuest && title != "离开")
    }

    private func toggleMic() {
        isOnMic.toggle()
        if let index = seats.firstIndex(where: { $0.isEmpty }) , isOnMic {
            seats[index].nickname = session.currentUser?.nickname ?? "我"
        } else if !isOnMic, let index = seats.firstIndex(where: { $0.nickname == (session.currentUser?.nickname ?? "我") }) {
            seats[index].nickname = nil
        }
    }

    private func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        messages.append(PublicScreenMessage(
            nickname: session.currentUser?.nickname ?? "我", text: text))
        draft = ""
    }
}
