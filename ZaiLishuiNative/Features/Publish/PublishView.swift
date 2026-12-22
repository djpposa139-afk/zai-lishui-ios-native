import SwiftUI

/// 发布页占位：发动态 / 开语音房 / 发起拼单入口。
struct PublishView: View {
    @EnvironmentObject private var session: SessionStore

    var body: some View {
        NavigationStack {
            List {
                if session.isGuest {
                    Text("游客模式只能看，登录后才能发布。")
                        .font(.footnote)
                        .foregroundColor(ZLSTheme.textSecondary)
                }
                publishRow(title: "开语音房", subtitle: "创建房间，邀请老乡上麦聊天",
                           systemImage: "waveform.circle.fill")
                publishRow(title: "发动态", subtitle: "分享溧水生活（图片/视频后接）",
                           systemImage: "photo.on.rectangle.angled")
                publishRow(title: "发起外卖拼单", subtitle: "选商家、凑单一起下",
                           systemImage: "bag.fill")
            }
            .navigationTitle("发布")
        }
    }

    private func publishRow(title: String, subtitle: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundColor(ZLSTheme.primary)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundColor(ZLSTheme.textSecondary)
            }
        }
        .padding(.vertical, 6)
        .opacity(session.isGuest ? 0.5 : 1)
    }
}
