import Foundation

enum APIError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let m): return m }
    }
}

/// 与安卓同一后端：短信双路由、Supabase 房间、admin AI/积分。
enum APIClient {
    // MARK: 通用请求，返回 JSON 对象；错误只提取中文 message/error，不把原始 JSON 甩给用户
    static func request(_ url: URL, method: String = "GET",
                        headers: [String: String] = [:],
                        body: [String: Any]? = nil,
                        timeout: TimeInterval = AppConfig.requestTimeout) async throws -> Any {
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch { throw APIError.message("网络连接失败，请检查网络后重试") }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) ?? [:]
        if !(200..<300).contains(status) {
            throw APIError.message(extractMessage(json) ?? "服务器忙，请稍后再试（\(status)）")
        }
        if let dict = json as? [String: Any], let ok = dict["ok"] as? Bool, !ok {
            throw APIError.message(extractMessage(json) ?? "操作失败，请稍后再试")
        }
        return json
    }

    static func extractMessage(_ json: Any) -> String? {
        guard let d = json as? [String: Any] else { return nil }
        for k in ["message", "error", "msg"] {
            if let s = d[k] as? String, !s.isEmpty, !s.hasPrefix("{") { return s }
        }
        return nil
    }

    private static var anonHeaders: [String: String] {
        ["apikey": AppConfig.supabaseAnonKey,
         "Authorization": "Bearer \(AppConfig.supabaseAnonKey)"]
    }

    // MARK: 短信：双路由竞速语义（先 admin 代理，失败再 Supabase 直连），与安卓一致
    static func smsAuth(_ body: [String: Any]) async throws -> [String: Any] {
        let urls = [AppConfig.apiBaseURL.appendingPathComponent("sms-auth"),
                    AppConfig.supabaseURL.appendingPathComponent("functions/v1/sms-auth")]
        var lastError: Error = APIError.message("短信服务忙，请稍后再试")
        for url in urls {
            do {
                let json = try await request(url, method: "POST", headers: anonHeaders, body: body)
                if let d = json as? [String: Any] { return d }
            } catch { lastError = error }
        }
        throw lastError
    }

    // MARK: 语音房真实列表（游客可读）；过滤已关闭/0人/150秒无心跳残留房，与安卓一致
    static func fetchRooms() async throws -> [VoiceRoom] {
        var comps = URLComponents(url: AppConfig.supabaseURL.appendingPathComponent("rest/v1/rooms"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "is_public", value: "eq.true"),
            URLQueryItem(name: "status", value: "not.in.(\"closed\",\"archived\",\"deleted\",\"ended\")"),
            URLQueryItem(name: "order", value: "created_at.desc"),
            URLQueryItem(name: "limit", value: "100")
        ]
        let token = TokenStore.accessToken() ?? AppConfig.supabaseAnonKey
        let json = try await request(comps.url!, headers: [
            "apikey": AppConfig.supabaseAnonKey, "Authorization": "Bearer \(token)"])
        guard let rows = json as? [[String: Any]] else { return [] }
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fmt2 = ISO8601DateFormatter()
        return rows.compactMap { r -> VoiceRoom? in
            let count = (r["member_count"] as? NSNumber)?.intValue ?? 0
            guard count > 0, let id = r["id"] as? String else { return nil }
            let stamp = (r["updated_at"] as? String) ?? (r["created_at"] as? String) ?? ""
            if let d = fmt.date(from: stamp) ?? fmt2.date(from: stamp),
               Date().timeIntervalSince(d) > 150 { return nil }
            var topic: String? = nil
            if let desc = r["description"] as? String,
               let dd = desc.data(using: .utf8),
               let obj = (try? JSONSerialization.jsonObject(with: dd)) as? [String: Any] {
                topic = obj["topic"] as? String
            }
            return VoiceRoom(id: id,
                             title: (r["name"] as? String) ?? "语音房",
                             hostNickname: "房主",
                             onlineCount: count,
                             tag: topic ?? (r["category"] as? String))
        }
    }

    // MARK: AI 聊天（admin Worker -> Render 网关），每天免费 1000 次，服务端计数
    struct AIResult { let reply: String; let freeLeft: Int?; let balance: Int? }
    static func aiChat(messages: [[String: String]]) async throws -> AIResult {
        guard let token = TokenStore.accessToken() else {
            throw APIError.message("请先登录再和AI聊天")
        }
        let json = try await request(
            AppConfig.apiBaseURL.appendingPathComponent("api/ai/chat"),
            method: "POST",
            headers: ["Authorization": "Bearer \(token)"],
            body: ["messages": messages], timeout: 60)
        guard let d = json as? [String: Any], let reply = d["reply"] as? String else {
            throw APIError.message("AI暂时没回复，请稍后再试，不扣积分")
        }
        let points = d["points"] as? [String: Any]
        return AIResult(reply: reply,
                        freeLeft: (points?["free_left"] as? NSNumber)?.intValue
                            ?? (points?["freeLeft"] as? NSNumber)?.intValue,
                        balance: (points?["balance"] as? NSNumber)?.intValue)
    }

    // MARK: AI 预热（进 AI 页 ping 网关防冷启，不扣分；失败静默，与安卓 1.0.87+ 一致）
    static func aiPing() async {
        var req = URLRequest(url: AppConfig.apiBaseURL.appendingPathComponent("api/ai/ping"),
                             timeoutInterval: 10)
        req.httpMethod = "GET"
        _ = try? await URLSession.shared.data(for: req)
    }

    // MARK: AI 流式聊天（stream:true 逐字进气泡；旧服务端回 JSON 时自动兼容）
    static func aiChatStream(messages: [[String: String]],
                             onDelta: @escaping @MainActor (String) -> Void,
                             onBalance: @escaping @MainActor (Int) -> Void) async throws -> String {
        guard let token = TokenStore.accessToken() else {
            throw APIError.message("请先登录再和AI聊天")
        }
        var req = URLRequest(url: AppConfig.apiBaseURL.appendingPathComponent("api/ai/chat"),
                             timeoutInterval: 60)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(
            withJSONObject: ["messages": messages, "stream": true])
        let bytes: URLSession.AsyncBytes
        let resp: URLResponse
        do { (bytes, resp) = try await URLSession.shared.bytes(for: req) }
        catch { throw APIError.message("网络连接失败，请检查网络后重试") }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let ctype = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
        var full = ""
        var raw = ""
        for try await line in bytes.lines {
            raw += line + "\n"
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("data:") else { continue }
            let payload = String(t.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" || payload.isEmpty { continue }
            guard let d = payload.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
            else { continue }
            if let pts = obj["zls_points"] as? [String: Any],
               let b = (pts["balance"] as? NSNumber)?.intValue {
                await onBalance(b)
            }
            if let choices = obj["choices"] as? [[String: Any]], let first = choices.first {
                let delta = (first["delta"] as? [String: Any])?["content"] as? String
                let msg = (first["message"] as? [String: Any])?["content"] as? String
                if let piece = delta ?? msg, !piece.isEmpty {
                    full += piece
                    await onDelta(full)
                }
            }
        }
        if !full.isEmpty { return full }
        // 非流式兼容：旧服务端忽略 stream、整段回 JSON {reply, points}
        if let d = raw.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
            if let pts = obj["points"] as? [String: Any],
               let b = (pts["balance"] as? NSNumber)?.intValue {
                await onBalance(b)
            }
            if let reply = obj["reply"] as? String, !reply.isEmpty {
                await onDelta(reply)
                return reply
            }
            if !(200..<300).contains(status) || ctype.contains("json") {
                throw APIError.message(extractMessage(obj) ?? "AI暂时没回复，请稍后再试，不扣积分")
            }
        }
        throw APIError.message("AI暂时没回复，请稍后再试，不扣积分")
    }

    // MARK: 商家拼团公开列表（买家端，与安卓一致；无商家后台入口）
    static func fetchPublicGroups() async throws -> [MerchantGroup] {
        let json = try await request(
            AppConfig.apiBaseURL.appendingPathComponent("api/groups/public"))
        guard let d = json as? [String: Any],
              let rows = d["groups"] as? [[String: Any]] else { return [] }
        return rows.compactMap { r in
            guard let id = r["id"] as? String ?? (r["id"] as? NSNumber).map({ "\($0.intValue)" })
            else { return nil }
            return MerchantGroup(
                id: id,
                shopName: (r["shop_name"] as? String) ?? "商家",
                title: (r["title"] as? String) ?? (r["dish"] as? String) ?? "拼团",
                dish: r["dish"] as? String,
                price: (r["price"] as? NSNumber)?.doubleValue ?? 0,
                singlePrice: (r["single_price"] as? NSNumber)?.doubleValue,
                targetPeople: (r["target_people"] as? NSNumber)?.intValue ?? 0,
                joined: (r["joined"] as? NSNumber)?.intValue ?? 0,
                pickup: r["pickup"] as? String)
        }
    }

    static func myPoints() async throws -> (balance: Int, invited: Int, freeLeft: Int?) {
        guard let token = TokenStore.accessToken() else { throw APIError.message("请先登录") }
        let json = try await request(AppConfig.apiBaseURL.appendingPathComponent("api/points/me"),
                                     headers: ["Authorization": "Bearer \(token)"])
        let d = json as? [String: Any] ?? [:]
        return ((d["balance"] as? NSNumber)?.intValue ?? 0,
                (d["invitedCount"] as? NSNumber)?.intValue ?? 0,
                (d["freeLeft"] as? NSNumber)?.intValue ?? (d["free_left"] as? NSNumber)?.intValue)
    }

    static func fetchNickname(userId: String) async -> String? {
        var comps = URLComponents(url: AppConfig.supabaseURL.appendingPathComponent("rest/v1/profiles"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "select", value: "nickname,display_name"),
                            URLQueryItem(name: "id", value: "eq.\(userId)")]
        let token = TokenStore.accessToken() ?? AppConfig.supabaseAnonKey
        guard let json = try? await request(comps.url!, headers: [
                "apikey": AppConfig.supabaseAnonKey, "Authorization": "Bearer \(token)"]),
              let rows = json as? [[String: Any]], let first = rows.first else { return nil }
        return (first["nickname"] as? String) ?? (first["display_name"] as? String)
    }
}
