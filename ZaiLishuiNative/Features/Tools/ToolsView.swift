import SwiftUI

/// 常用工具页。记工资只是其中一个工具，不做工厂化定位。
struct ToolsView: View {
    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 20) {
                ForEach(PlaceholderData.tools) { tool in
                    NavigationLink {
                        ToolPlaceholderView(tool: tool)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: tool.systemImage)
                                .font(.title)
                                .foregroundColor(ZLSTheme.primary)
                            Text(tool.name)
                                .font(.caption)
                                .foregroundColor(ZLSTheme.textPrimary)
                        }
                    }
                }
            }
            .padding()
        }
        .background(ZLSTheme.background)
        .navigationTitle("常用工具")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ToolPlaceholderView: View {
    let tool: ToolItem

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: tool.systemImage)
                .font(.system(size: 44))
                .foregroundColor(ZLSTheme.primary)
            Text(tool.name).font(.title2.bold())
            Text("功能接入中，敬请期待。")
                .font(.subheadline)
                .foregroundColor(ZLSTheme.textSecondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ZLSTheme.background)
        .navigationTitle(tool.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
