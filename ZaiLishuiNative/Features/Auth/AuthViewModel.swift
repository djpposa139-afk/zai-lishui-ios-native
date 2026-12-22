import Foundation

/// 短信登录：与安卓同一接口 POST /sms-auth {action:send/verify}，双路由。
@MainActor
final class AuthViewModel: ObservableObject {
    @Published var phone: String = ""
    @Published var code: String = ""
    @Published var agreedToTerms: Bool = false
    @Published var countdown: Int = 0
    @Published var isSendingCode: Bool = false
    @Published var isLoggingIn: Bool = false
    @Published var errorMessage: String?
    @Published var infoMessage: String?

    private var countdownTask: Task<Void, Never>?

    var isPhoneValid: Bool { phone.count == 11 && phone.first == "1" && phone.allSatisfy(\.isNumber) }
    var canSendCode: Bool { isPhoneValid && countdown == 0 && !isSendingCode }
    var canLogin: Bool { isPhoneValid && code.count >= 4 && agreedToTerms && !isLoggingIn }

    private var deviceId: String {
        let key = "sms-device-id"
        if let v = UserDefaults.standard.string(forKey: key) { return v }
        let v = UUID().uuidString
        UserDefaults.standard.set(v, forKey: key)
        return v
    }

    func sendCode() async {
        guard canSendCode else {
            if !isPhoneValid { errorMessage = "请输入正确的11位手机号" }
            return
        }
        isSendingCode = true; errorMessage = nil; infoMessage = nil
        defer { isSendingCode = false }
        do {
            _ = try await APIClient.smsAuth([
                "action": "send", "phone": phone,
                "deviceId": deviceId, "requestId": UUID().uuidString])
            infoMessage = "验证码已发送，5分钟内有效"
            startCountdown(60)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "验证码发送失败，请稍后再试"
        }
    }

    func login() async -> UserProfile? {
        guard canLogin else {
            if !agreedToTerms { errorMessage = "请先勾选同意用户协议和隐私政策" }
            return nil
        }
        isLoggingIn = true; errorMessage = nil
        defer { isLoggingIn = false }
        do {
            let d = try await APIClient.smsAuth([
                "action": "verify", "phone": phone, "code": code])
            guard let access = d["accessToken"] as? String else {
                errorMessage = "登录失败，请重新获取验证码再试"
                return nil
            }
            let user = d["user"] as? [String: Any]
            let userId = (user?["id"] as? String) ?? ""
            TokenStore.save(access: access,
                            refresh: d["refreshToken"] as? String,
                            userId: userId.isEmpty ? nil : userId)
            let nickname = userId.isEmpty ? nil : await APIClient.fetchNickname(userId: userId)
            return UserProfile(id: userId, nickname: nickname ?? "溧水老乡",
                               avatarURL: nil, points: 0, invitedCount: 0)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "登录失败，请检查验证码"
            return nil
        }
    }

    private func startCountdown(_ seconds: Int) {
        countdown = seconds
        countdownTask?.cancel()
        countdownTask = Task { [weak self] in
            while let self, self.countdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                self.countdown -= 1
            }
        }
    }
}
