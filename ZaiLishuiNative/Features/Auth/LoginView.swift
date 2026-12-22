import SwiftUI

/// 登录页：手机号 + 短信验证码 + 协议勾选 + 游客入口。
struct LoginView: View {
    @EnvironmentObject private var session: SessionStore
    @StateObject private var viewModel = AuthViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    phoneField
                    codeField
                    agreementRow

                    if let info = viewModel.infoMessage {
                        Text(info).font(.footnote).foregroundColor(ZLSTheme.primary)
                    }
                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }

                    loginButton
                    guestButton
                }
                .padding(24)
            }
            .background(ZLSTheme.background)
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image("Logo")
                .resizable().scaledToFit()
                .frame(width: 84, height: 84)
                .cornerRadius(20)
            Text("在溧水")
                .font(.largeTitle.bold())
            Text("溧水老乡，都在这里 · 验证码由阿里云发送，5分钟内有效")
                .font(.subheadline)
                .foregroundColor(ZLSTheme.textSecondary)
        }
        .padding(.top, 40)
        .padding(.bottom, 12)
    }

    private var phoneField: some View {
        HStack(spacing: 12) {
            Text("+86").foregroundColor(ZLSTheme.textSecondary)
            TextField("请输入手机号", text: $viewModel.phone)
                .keyboardType(.numberPad)
                .textContentType(.telephoneNumber)
                .onChange(of: viewModel.phone) { newValue in
                    viewModel.phone = String(newValue.filter(\.isNumber).prefix(11))
                }
        }
        .padding()
        .zlsCard()
    }

    private var codeField: some View {
        HStack(spacing: 12) {
            TextField("请输入验证码", text: $viewModel.code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .onChange(of: viewModel.code) { newValue in
                    viewModel.code = String(newValue.filter(\.isNumber).prefix(6))
                }

            Button {
                Task { await viewModel.sendCode() }
            } label: {
                Text(sendCodeTitle)
                    .font(.subheadline.bold())
                    .foregroundColor(viewModel.canSendCode ? ZLSTheme.primary : ZLSTheme.textSecondary)
            }
            .disabled(!viewModel.canSendCode)
        }
        .padding()
        .zlsCard()
    }

    private var sendCodeTitle: String {
        if viewModel.isSendingCode { return "发送中…" }
        if viewModel.countdown > 0 { return "\(viewModel.countdown)秒后重发" }
        return "获取验证码"
    }

    private var agreementRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                viewModel.agreedToTerms.toggle()
            } label: {
                Image(systemName: viewModel.agreedToTerms ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(viewModel.agreedToTerms ? ZLSTheme.primary : ZLSTheme.textSecondary)
                    .font(.title3)
            }
            Text("我已阅读并同意《用户协议》和《隐私政策》")
                .font(.footnote)
                .foregroundColor(ZLSTheme.textSecondary)
            Spacer()
        }
    }

    private var loginButton: some View {
        Button {
            Task {
                if let user = await viewModel.login() {
                    session.signIn(user: user)
                }
            }
        } label: {
            Text(viewModel.isLoggingIn ? "登录中…" : "登录")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(viewModel.canLogin ? ZLSTheme.primary : Color.gray.opacity(0.4))
                .foregroundColor(.white)
                .cornerRadius(28)
        }
        .disabled(!viewModel.canLogin)
    }

    private var guestButton: some View {
        Button("先逛逛（游客模式）") {
            session.enterAsGuest()
        }
        .font(.subheadline)
        .foregroundColor(ZLSTheme.textSecondary)
        .frame(maxWidth: .infinity)
    }
}

struct LoginView_Previews: PreviewProvider {
    static var previews: some View {
        LoginView().environmentObject(SessionStore())
    }
}
