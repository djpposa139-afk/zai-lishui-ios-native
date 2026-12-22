import SwiftUI

/// 外卖拼团（买家端，与安卓 1.0.88 一致）：商家发团、买家看团参团；
/// 买家端无「商家后台·发拼团」入口（只在商家 App/网页后台）；
/// 无悬浮按钮遮挡；无拼单商品时不显示助力入口。
/// 数据走真实公开接口 /api/groups/public（不下发底价/商家手机号）。
struct TakeoutView: View {
    @State private var groups: [MerchantGroup] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("正在加载拼团…")
                            .font(.subheadline)
                            .foregroundColor(ZLSTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if groups.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "bag.fill")
                            .font(.system(size: 48))
                            .foregroundColor(ZLSTheme.primary)
                        Text("拼团外卖").font(.title2.bold())
                        Text(errorText ?? "商家开团后会出现在这里，邀好友一起拼。")
                            .font(.subheadline)
                            .foregroundColor(ZLSTheme.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("刷新") { Task { await load() } }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(groups) { g in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(g.shopName).font(.headline)
                                Spacer()
                                Text("已拼 \(g.joined)/\(g.targetPeople) 人")
                                    .font(.caption)
                                    .foregroundColor(ZLSTheme.textSecondary)
                            }
                            Text(g.title).font(.subheadline)
                            HStack(spacing: 8) {
                                Text("拼团价 ¥\(String(format: "%.2f", g.price))")
                                    .font(.headline)
                                    .foregroundColor(.red)
                                if let s = g.singlePrice, s > g.price {
                                    Text("单买 ¥\(String(format: "%.2f", s))")
                                        .font(.caption)
                                        .foregroundColor(ZLSTheme.textSecondary)
                                        .strikethrough()
                                }
                                Spacer()
                                // 助力入口只跟在有拼单商品后面，不悬浮
                                ShareLink(item: URL(string: "https://zailishui.cn")!,
                                          subject: Text("在溧水拼团"),
                                          message: Text("来在溧水一起拼：\(g.shopName) \(g.title)")) {
                                    Text("邀好友砍价")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(Color(red: 0.58, green: 0.93, blue: 0.41))
                                        .foregroundColor(.black)
                                        .cornerRadius(14)
                                }
                            }
                            if let pickup = g.pickup, !pickup.isEmpty {
                                Text("取餐：\(pickup)")
                                    .font(.caption)
                                    .foregroundColor(ZLSTheme.textSecondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listStyle(.plain)
                    .refreshable { await load() }
                }
            }
            .background(ZLSTheme.background)
            .navigationTitle("拼团外卖")
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
        }
    }

    private func load() async {
        loading = groups.isEmpty
        do {
            groups = try await APIClient.fetchPublicGroups()
            errorText = nil
        } catch {
            errorText = "拼团加载失败，检查网络后点刷新再试。"
        }
        loading = false
    }
}
