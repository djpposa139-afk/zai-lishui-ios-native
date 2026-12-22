import SwiftUI

/// 根视图：未登录显示登录页；登录或游客模式进入五栏 Tab。
/// Tab 顺序对齐需求：首页 / 语音 / 发布 / 外卖 / 我的。
struct RootView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var selectedTab: Int = 0

    var body: some View {
        Group {
            if session.isLoggedIn || session.isGuest {
                TabView(selection: $selectedTab) {
                    HomeView()
                        .tabItem { Label("首页", systemImage: "house.fill") }
                        .tag(0)

                    VoiceRoomListView()
                        .tabItem { Label("语音", systemImage: "waveform") }
                        .tag(1)

                    PublishView()
                        .tabItem { Label("发布", systemImage: "plus.circle.fill") }
                        .tag(2)

                    TakeoutView()
                        .tabItem { Label("外卖", systemImage: "bag.fill") }
                        .tag(3)

                    ProfileView()
                        .tabItem { Label("我的", systemImage: "person.fill") }
                        .tag(4)
                }
            } else {
                LoginView()
            }
        }
    }
}

struct RootView_Previews: PreviewProvider {
    static var previews: some View {
        RootView().environmentObject(SessionStore())
    }
}
