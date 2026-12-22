# 在溧水 iOS 原生版（SwiftUI）

纯 SwiftUI 原生工程，**不用 Capacitor、不用 WebView 网页套壳**。
功能对齐安卓 1.0.88（AI流式逐字+预热、顶部只显示积分、无黑底悬浮提示、方形logo头像、买家拼团列表无商家入口），复用现有后端，不新增付费服务。

> 当前是工程骨架：界面与网络层骨架可编译，接口路径/字段、WebRTC 通话、
> 字幕识别等联调项以 `docs/API-AUDIT.md` 审计结果为准逐项接入。
> 骨架里的占位数据（房间/工具列表）禁止当真实数据上线。

## 已有骨架

- App 入口 + 登录态（Keychain 存令牌，游客只听/只看不持久化）
- 五栏 Tab：首页 / 语音 / 发布 / 外卖 / 我的
- 登录页：手机号 + 短信验证码（60 秒倒计时）+ 协议勾选 + 游客入口
- 首页：天气/AI 双卡（左右等宽）、常用工具、语音房列表、外卖拼单入口、好友聊天入口
- 语音房列表 + 房间页：8 麦位、公屏、实时字幕条、上麦/静音/离开（状态占位）
- 好友聊天/通话入口、AI 助手（App 内页）、外卖拼单、发布、我的（积分/邀请/反馈）
- 网络层：`URLSession` async/await、统一错误中文提示、路径集中在 `APIEndpoints`
- 主题：在溧水绿（`ZLSTheme`，色值上线前与品牌色核对）

## 还没接（联调清单）

1. 接口路径/字段：按 `docs/API-AUDIT.md` 替换 `APIEndpoints` 与模型字段。
2. 短信登录真机联调（发送限频、验证码校验、令牌刷新）。
3. WebRTC：语音房上麦、1 对 1 语音/视频，先接通出声、密钥后台协商；
   腾讯 TURN 中转优先、稳定后切 P2P；TURN 凭据由服务端下发，不写死。
4. 公屏实时字幕：上麦者本地语音识别（zh-CN）实时上公屏。
5. AI 网关、积分扣减/余额提示、邀请到账提示、反馈客服系统。
6. 外卖拼单交易流程、常用工具逐个落地、天气接口。
7. 图标（1024）、启动屏、权限文案真机核对；推送/CallKit 需开发者账号，另行评估。

## 配置与密钥

- `AppConfig` 只放公开地址；**不写任何 secret**。
- Supabase anon key、TURN 凭据等走构建注入或服务端下发，不进仓库。

## 构建

- 本地：用 Xcode 打开 `ZaiLishuiNative.xcodeproj`，选模拟器直接 Run（无需签名）。
- CI：`.github/workflows/build-ios-native.yml` 在 `macos-latest` 上
  `xcodebuild` 未签名构建（模拟器），验证 Swift 编译。
- 部署目标 iOS 16.0，Bundle ID `org.dpdns.zailishui.app`（与既有 iOS 工程一致）。
- 真机安装/TestFlight/App Store 需要苹果开发者账号与签名，不在本骨架范围内，
  也不假装已产出可安装包。

## 目录

```
ZaiLishuiNative.xcodeproj/   Xcode 工程
ZaiLishuiNative/
  App/          入口、根视图、登录态
  Theme/        在溧水绿主题
  Config/       公开配置占位（无 secret）
  Networking/   APIClient（URLSession async）、Keychain 令牌
  Models/       数据模型与占位数据
  Features/     Auth / Home / VoiceRooms / Publish / Takeout / Chat / AI / Tools / Profile
  Assets.xcassets/
docs/           API-AUDIT.md 由审计任务维护，本骨架不覆盖
.github/workflows/build-ios-native.yml
```
