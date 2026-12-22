import Foundation

/// 全局配置：与安卓 1.0.88 同一后端。anon key 是公开的 publishable key（安卓包内同款），
/// 不是 secret；真正的密钥只在服务器上。
enum AppConfig {
    static let siteURL = URL(string: "https://zailishui.cn")!
    static let apiBaseURL = URL(string: "https://admin.zailishui.dpdns.org")!
    static let supabaseURL = URL(string: "https://bhofbhgapadepqhvcelv.supabase.co")!
    static let supabaseAnonKey: String = "sb_publishable_Th-fONeDjtsWQX2VhAXYCg_JhiMyvQZ"
    static let appVersion: String = "1.0.88"
    static let requestTimeout: TimeInterval = 30
    /// AI 每天免费次数（与安卓/服务端一致）
    static let aiFreePerDay: Int = 1000
}
