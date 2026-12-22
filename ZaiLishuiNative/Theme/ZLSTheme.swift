import SwiftUI

/// 在溧水主题。主色为在溧水绿（占位色值，上线前与安卓/官网品牌色逐一核对）。
enum ZLSTheme {
    static let primary = Color(red: 0.06, green: 0.64, blue: 0.38) // #0FA361 近似
    static let primaryDark = Color(red: 0.04, green: 0.48, blue: 0.28)
    static let background = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    static let textPrimary = Color.primary
    static let textSecondary = Color.secondary
    static let cornerRadius: CGFloat = 16
}

extension View {
    /// 统一卡片样式。
    func zlsCard() -> some View {
        self
            .background(ZLSTheme.card)
            .cornerRadius(ZLSTheme.cornerRadius)
    }
}
