import SwiftUI

/// 外卖拼单占位：商家/拼单列表骨架。
/// TODO: 商家、菜单、下单、付款流程以现有后端与 docs/API-AUDIT.md 为准，
/// 骨架阶段不展示编造的商家和价格。
struct TakeoutView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "bag.fill")
                    .font(.system(size: 48))
                    .foregroundColor(ZLSTheme.primary)
                Text("外卖拼单").font(.title2.bold())
                Text("附近商家和拼单正在接入中，\n接入后可在这里选商家、凑单下单。")
                    .font(.subheadline)
                    .foregroundColor(ZLSTheme.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    // TODO: 发起拼单流程（选商家 → 菜单 → 凑单 → 付款）。
                } label: {
                    Text("发起拼单")
                        .font(.headline)
                        .padding(.horizontal, 32).padding(.vertical, 12)
                        .background(ZLSTheme.primary)
                        .foregroundColor(.white)
                        .cornerRadius(24)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ZLSTheme.background)
            .navigationTitle("外卖")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
