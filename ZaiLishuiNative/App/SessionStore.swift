import Foundation

/// 登录态。游客只听/只看不持久化；登录令牌在 Keychain。
@MainActor
final class SessionStore: ObservableObject {
    @Published private(set) var isLoggedIn: Bool
    @Published var isGuest: Bool = false
    @Published var currentUser: UserProfile?

    init() { self.isLoggedIn = TokenStore.accessToken() != nil }

    func signIn(user: UserProfile) {
        currentUser = user
        isGuest = false
        isLoggedIn = true
    }
    func enterAsGuest() { currentUser = nil; isGuest = true }
    func signOut() {
        TokenStore.clear()
        currentUser = nil; isGuest = false; isLoggedIn = false
    }
}
