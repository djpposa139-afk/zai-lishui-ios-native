import SwiftUI

/// 在溧水 iOS 原生版入口（SwiftUI，无 WebView / 无 Capacitor）。
@main
struct ZaiLishuiNativeApp: App {
    @StateObject private var session = SessionStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .tint(ZLSTheme.primary)
        }
    }
}
