import SwiftUI

/// 首页与安卓一致：左天气右AI等宽双卡、常用工具、真实语音房、外卖拼单。
struct HomeView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var rooms: [VoiceRoom] = []
    @State private var roomsLoaded: Bool = false
    @State private var weatherText: String = "溧水天气"
    @State private var weatherSub: String = "正在获取天气…"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    weatherAndAICards
                    toolsSection
                    roomsSection
                    takeoutEntry
                }
                .padding(16)
            }
            .background(ZLSTheme.background)
            .navigationTitle("在溧水")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Image("Logo").resizable().scaledToFit()
                        .frame(width: 30, height: 30).cornerRadius(8)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink { ChatListView() } label: {
                        Image(systemName: "message.fill")
                    }.accessibilityLabel("好友聊天")
                }
            }
            .refreshable { await loadAll() }
            .task { await loadAll() }
        }
    }

    private func loadAll() async {
        async let r: [VoiceRoom]? = try? APIClient.fetchRooms()
        async let w: Void = loadWeather()
        rooms = await r ?? []
        roomsLoaded = true
        _ = await w
    }

    private func loadWeather() async {
        // 溧水坐标，免费天气接口，无需钥匙；失败如实提示不编温度
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=31.65&longitude=119.02&current=temperature_2m,weather_code&timezone=Asia%2FShanghai")!
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cur = obj["current"] as? [String: Any],
              let temp = (cur["temperature_2m"] as? NSNumber)?.doubleValue else {
            weatherSub = "天气暂时获取不到"
            return
        }
        weatherText = "溧水 \(Int(temp.rounded()))°C"
        weatherSub = "南京 · 溧水"
    }

    private var header: some View {
        HStack {
            Image(systemName: "mappin.circle.fill").foregroundColor(ZLSTheme.primary)
            Text("南京 · 溧水").font(.headline)
            if session.isGuest {
                Text("游客").font(.caption.bold())
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Color.gray.opacity(0.2)).cornerRadius(8)
            }
            Spacer()
        }
    }

    private var weatherAndAICards: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "cloud.sun.fill").font(.title).foregroundColor(.orange)
                Text(weatherText).font(.headline)
                Text(weatherSub).font(.caption).foregroundColor(ZLSTheme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding().zlsCard()

            NavigationLink { AIAssistantView() } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AI在溧水").font(.headline).foregroundColor(.black)
                    Text("点我语音聊").font(.subheadline).foregroundColor(.black)
                    Text("找工作 / 吃喝玩乐 / 算工资")
                        .font(.caption).foregroundColor(ZLSTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding().zlsCard()
            }
        }
    }

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("常用工具").font(.headline); Spacer()
                NavigationLink("全部") { ToolsView() }
                    .font(.subheadline).foregroundColor(ZLSTheme.primary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                ForEach(PlaceholderData.tools) { tool in
                    NavigationLink { ToolPlaceholderView(tool: tool) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: tool.systemImage).font(.title2)
                                .foregroundColor(ZLSTheme.primary)
                            Text(tool.name).font(.caption)
                                .foregroundColor(ZLSTheme.textPrimary)
                        }
                    }
                }
            }.padding().zlsCard()
        }
    }

    private var roomsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("语音房").font(.headline)
            if !roomsLoaded {
                Text("正在加载语音房…").font(.subheadline)
                    .foregroundColor(ZLSTheme.textSecondary)
            } else if rooms.isEmpty {
                Text("现在还没有正在开的语音房，登录后可以自己开房")
                    .font(.subheadline).foregroundColor(ZLSTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding().zlsCard()
            } else {
                ForEach(rooms) { room in
                    NavigationLink { VoiceRoomView(room: room) } label: {
                        VoiceRoomRow(room: room).padding(.horizontal).zlsCard()
                    }
                }
            }
        }
    }

    private var takeoutEntry: some View {
        NavigationLink { TakeoutView() } label: {
            HStack {
                Image(systemName: "bag.fill").foregroundColor(ZLSTheme.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("外卖拼单").font(.headline).foregroundColor(ZLSTheme.textPrimary)
                    Text("附近商家 · 一起拼更划算")
                        .font(.caption).foregroundColor(ZLSTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(ZLSTheme.textSecondary)
            }.padding().zlsCard()
        }
    }
}
