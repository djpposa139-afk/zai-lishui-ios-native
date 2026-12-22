import Foundation

/// 数据模型骨架。字段名以现有后端实际返回为准，联调时按 docs/API-AUDIT.md 调整。
struct UserProfile: Codable, Identifiable, Equatable {
    let id: String
    var nickname: String
    var avatarURL: String?
    var points: Int
    var invitedCount: Int
}

struct VoiceRoom: Codable, Identifiable, Equatable {
    let id: String
    var title: String
    var hostNickname: String
    var onlineCount: Int
    var tag: String?
}

struct MicSeat: Identifiable, Equatable {
    let id: Int
    var nickname: String?
    var isMuted: Bool = false
    var isSpeaking: Bool = false

    var isEmpty: Bool { nickname == nil }
}

struct PublicScreenMessage: Identifiable, Equatable {
    let id = UUID()
    var nickname: String
    var text: String
    /// 实时字幕（上麦者语音转文字，公屏显示）。
    var isCaption: Bool = false
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var isMine: Bool
}

struct ToolItem: Identifiable, Equatable {
    let id: String
    var name: String
    var systemImage: String
}

/// 常用工具入口（与安卓一致）；房间等数据全部走真实接口，无虚拟房。
enum PlaceholderData {
    static let tools: [ToolItem] = [
        ToolItem(id: "salary", name: "记工资", systemImage: "yensign.circle.fill"),
        ToolItem(id: "weather", name: "天气", systemImage: "cloud.sun.fill"),
        ToolItem(id: "calendar", name: "日历", systemImage: "calendar"),
        ToolItem(id: "calculator", name: "计算器", systemImage: "plus.forwardslash.minus"),
        ToolItem(id: "jobs", name: "找工作", systemImage: "briefcase.fill"),
        ToolItem(id: "translate", name: "翻译", systemImage: "character.bubble.fill")
    ]
}

/// 商家拼团（买家公开接口 /api/groups/public，与安卓 1.0.88 一致；
/// 服务端不下发底价和商家手机号）。
struct MerchantGroup: Identifiable, Equatable {
    let id: String
    var shopName: String
    var title: String
    var dish: String?
    var price: Double
    var singlePrice: Double?
    var targetPeople: Int
    var joined: Int
    var pickup: String?
}
