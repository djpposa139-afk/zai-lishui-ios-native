import SwiftUI

/// 语音房列表：真实接口，无虚拟房；没人开房就如实显示空状态。
struct VoiceRoomListView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var rooms: [VoiceRoom] = []
    @State private var isLoading: Bool = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && rooms.isEmpty {
                    ProgressView("正在加载语音房…")
                } else if rooms.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "waveform.circle")
                            .font(.system(size: 52)).foregroundColor(ZLSTheme.textSecondary)
                        Text(errorMessage ?? "现在还没有正在开的语音房")
                            .font(.headline)
                        Text(session.isGuest ? "登录后可以自己开房聊天" : "点右上角开房，喊老乡进来聊")
                            .font(.subheadline).foregroundColor(ZLSTheme.textSecondary)
                        Button("刷新看看") { Task { await loadRooms() } }
                            .foregroundColor(ZLSTheme.primary)
                    }
                    .padding()
                } else {
                    List(rooms) { room in
                        NavigationLink { VoiceRoomView(room: room) } label: {
                            VoiceRoomRow(room: room)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ZLSTheme.background)
            .navigationTitle("语音房")
            .refreshable { await loadRooms() }
            .task { await loadRooms() }
        }
    }

    private func loadRooms() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rooms = try await APIClient.fetchRooms()
            errorMessage = nil
        } catch {
            rooms = []
            errorMessage = "房间列表没连上服务器，下拉刷新再试"
        }
    }
}

struct VoiceRoomRow: View {
    let room: VoiceRoom
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 40)).foregroundColor(ZLSTheme.primary)
            VStack(alignment: .leading, spacing: 4) {
                Text(room.title).font(.headline).foregroundColor(ZLSTheme.textPrimary)
                Text("\(room.onlineCount) 人在听")
                    .font(.caption).foregroundColor(ZLSTheme.textSecondary)
            }
            Spacer()
            if let tag = room.tag, !tag.isEmpty {
                Text(tag).font(.caption.bold())
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(ZLSTheme.primary.opacity(0.15))
                    .foregroundColor(ZLSTheme.primaryDark).cornerRadius(8)
            }
        }
        .padding(.vertical, 4)
    }
}
