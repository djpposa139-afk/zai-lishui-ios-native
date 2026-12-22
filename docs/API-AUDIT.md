# 在溧水 iOS 原生版后端接口审计（基准：安卓 1.0.77）

> 日期：2026-12-22。只读审计，未改服务端、未发请求验证线上、未花钱。
> 目标：SwiftUI 原生（非网页套壳），功能与安卓 1.0.77 一致，复用现有后端。
> **本报告不含任何 secret 值**：anon key、access/refresh token、TURN 凭据、地图 key 等只写变量名与来源文件，值由开发时从安卓源码对应变量复制到 iOS 配置（见 §1）。

## 0. 审计来源与可信度

| 来源 | 用途 | 可信度 |
|---|---|---|
| `~/workspace/apk-build/app/assets/index.html`（1.0.77 打包网页，约 5.7MB，含 supabase-js 与多段注入脚本） | 全部客户端实际调用：URL、方法、参数、返回字段消费方式 | **最高**，本报告主依据 |
| `~/workspace/apk-build/app/src/com/zailishui/app/MainActivity.java` | 安卓原生桥（版本、字幕等）；无 `getServiceConfig/getIceServers` 原生实现 | 高 |
| `~/workspace/zai-lishui-ios/iOS-安卓功能对照表-1.0.77.md` | 功能一致性与已知断点（外卖/拼单 Ct 接口等） | 高 |
| `~/memory/topics/zai-lishui-app.md` | 现网状态、未确认项（1.0.77 真机未确认、本地 admin 源码已过期须 patch 线上 Worker） | 高 |
| `~/workspace/zai-lishui-admin/server-deploy-2026-12-21/01-join-room.sql`、`02-claim-mic-seat.sql` | RPC 服务端定义（参数/返回/授权） | 中：是部署脚本，**是否已在线上 Supabase 执行未在本审计核实** |
| `~/workspace/zai-lishui-signaling/src/worker.js` | 备用信令 Worker 消息格式 | 中低：注释自述 JWT 鉴权 TODO，且 1.0.77 主信令已不是它（见 §6） |

重要前提：安卓 1.0.77 本身多项功能未经用户真机确认（语音房/通话秒接入、AI、字幕、下载速度等，见记忆详情）。iOS 原生版"与安卓一致"指接口与行为一致，不等于这些功能已被证明可用。

## 1. 全局配置：Supabase URL / anon key 引用方式

安卓网页内硬编码配置对象（变量名 `Ih`，在 `assets/index.html` 中，supabase-js 代码之后）：

| 字段（变量名） | 值/形态 | 说明 |
|---|---|---|
| `Ih.supabaseUrl` | `https://bhofbhgapadepqhvcelv.supabase.co` | Supabase 项目 `zai-lishui`（新加坡、Free，ref 与记忆一致）。URL 非 secret，可写 |
| `Ih.anonKey` | **不在此写值** | 公开 anon key，硬编码在 `Ih.anonKey`；iOS 开发时从该变量复制到 `Config.swift`/`Info.plist`，不要进 git 公开仓 |
| `Ih.r2PresignUrl` | `https://upload.zailishui.dpdns.org/presign` | R2 预签名上传 |
| `Ih.cdnBase` / `Ih.cdnBases` | `https://cdn.zailishui.dpdns.org`、`https://cdn.zailishui.us.ci` | 媒体 CDN 主/备（备域名在版本接口里被过滤，见 §10） |
| `Ih.domains` | `zailishui.dpdns.org`、`zailishui.us.ci` | — |
| `Ih.signalingUrls` | `wss://zailishui.cn/ws`、`wss://signal.zailishui.dpdns.org/signal`、`wss://signal.zailishui.us.ci/signal` | 备用信令（见 §6） |
| `Ih.signalingEnabled` | `false` | **备用 wss 信令默认关**，主信令走 Supabase Realtime |
| `Ih.turnConfigured` / `Ih.smsConfigured` | `false`（运行时探测后更新） | 不要照抄为功能开关 |
| `Ih.configured` / `Ih.r2Configured` | `true` | — |

配置加载逻辑（函数 `Yo()` / `pA()`）：

- 本地 App 模式（`location.hostname == "app.zailishui.local"` 或 `file:`，即安卓 APK / iOS 套壳）**直接用硬编码 `Ih`**，不请求远程配置。
- 网页模式才调 `Ct.getServiceConfig({})`（原 ts-spaces 后端 actions）合并覆盖；该后端在 APK 内连不上（对照表已注明外卖/拼单 Ct 接口大概率断）。
- **Swift 要点**：原生版等同"本地 App 模式"，把 `Ih` 全部字段做成静态配置即可，**不要实现 `Ct.getServiceConfig`**。supabase 客户端单例创建参数：`auth.persistSession=true, autoRefreshToken=true, detectSessionInUrl=true`（原生无 URL 回调，后者不需要）；Realtime `heartbeatIntervalMs=15000, timeout=10000`，重连退避 `min(500*2^n, 8000)ms`。REST 读超时约 8s、写约 20s、Storage 写 60s（自定义 fetch `Mee`）。

### 鉴权模型总览

| 场景 | 请求头 |
|---|---|
| Supabase REST/RPC/Realtime/Storage（已登录） | `apikey: <anonKey>` + `Authorization: Bearer <用户 access_token>` |
| Supabase（游客/未登录） | `apikey: <anonKey>` + `Authorization: Bearer <anonKey>`（靠 RLS 放行只读） |
| 短信接口 | `apikey: <anonKey>` + `Authorization: Bearer <anonKey>`（登录前，无用户 token） |
| admin API（AI/积分/反馈/ICE） | `Authorization: Bearer <用户 access_token>`（无 apikey 头） |
| R2 presign/delete | `Authorization: Bearer <用户 access_token>` |
| 版本接口 | 无鉴权 |
| TTS | 无鉴权（GET 查询参数，见 §8） |
| wss `/ws`（房间 RTC/TURN 凭据） | **无鉴权**（已知审计遗留：TURN 凭据接口未鉴权） |

**Swift 要点**：统一 `APIClient`（URLSession + async/await），access token 存 Keychain（不要 UserDefaults 明文存 refresh token）；401 时先 refresh 一次再重试（安卓 presign/AI 均有此模式）；所有 JSON 用 Codable + `CodingKeys` 做 snake_case 映射，且**字段全部设可选**（服务端列可能缺失，安卓大量 `?? ""` 兜底）。

## 2. 短信登录流程

双路由竞速，同一请求体，任一返回带布尔 `ok` 字段即采用并记住路由（localStorage `sms-route-v1`，7 天有效）：

| 项 | 内容 |
|---|---|
| 路由 A（proxy） | `POST https://admin.zailishui.dpdns.org/sms-auth` |
| 路由 B（direct） | `POST {supabaseUrl}/functions/v1/sms-auth`（Supabase Edge Function） |
| 请求头 | `apikey: <anonKey>`、`Authorization: Bearer <anonKey>`、`Content-Type: application/json` |
| 超时 | send 30s、verify 25/20/20s 三次重试、captcha 15s、probe 10s |

### 2.1 动作一览（请求体 `action` 区分）

| action | 参数 | 成功返回（客户端消费字段） | 失败返回 |
|---|---|---|---|
| `probe` | 无 | `{ok:true, configured:boolean}` | 404=未部署、503/400=未配钥匙 |
| `send` | `phone`（11 位）、`deviceId`（本机持久 UUID，localStorage `sms-device-id`）、`requestId`（客户端生成，防重）、可选 `captchaId`+`captchaAnswer` | `{ok:true}` | `{ok:false, error, retryAfter(秒), captchaRequired?}`；404/503 同上 |
| `captcha` | `phone` | `{ok:true, captchaId, captchaImage}`（图片 data URL/URL，4 字符） | `{ok:false, error}` |
| `verify` | `phone`、`code` | `{ok:true, accessToken, refreshToken, user}` 或 `{ok:true, tokenHash, user}`（见下） | 401=验证码错/过期（或已用掉）、502/503=服务忙可重试、`{error, retryAfter}` |

### 2.2 流程要点（与安卓一致）

1. 客户端限频：同号 60s 内不重发（localStorage `sms-last-send-<尾号4位>`）；服务端 `retryAfter` 写入 `sms-retry-until-<尾号4位>` 并倒计时提示。原生版用 UserDefaults 存同样语义（只存尾号与时间戳）。
2. `send` 返回 `captchaRequired` → 调 `captcha` 弹图形验证码 → 带 `captchaId/captchaAnswer` 重发（最多 3 轮）。
3. `verify` 成功主路径：拿 `accessToken+refreshToken` → supabase `auth.setSession`（等价 `POST {supabaseUrl}/auth/v1/user` 校验 + 本地存 session，安卓还手写了 `sb-<ref>-auth-token` localStorage）。**Swift 要点**：直接保存 token 对到 Keychain，后续请求带 access token；过期用 `POST {supabaseUrl}/auth/v1/token?grant_type=refresh_token`，体 `{refresh_token}`，头 `apikey`+`Authorization: Bearer <anonKey>`，返回新 `access_token/refresh_token/expires_at/user`。若用官方 supabase-swift SDK（免费开源），对应 `auth.setSession(accessToken:refreshToken:)`；SDK 版本 API 未在本审计核实，引入前须查其文档并锁定版本。
4. `verify` 备路径：只回 `tokenHash` 时安卓走 supabase OTP 校验（`POST {supabaseUrl}/auth/v1/verify`）。**未核实**：`tokenHash` 分支的完整参数（type 取值）在打包代码中未完整读出，开发时须再定位该分支或向服务端确认，不要猜。
5. 登录后补资料：`profiles` upsert（见 §7.3），含 `username` 由手机号经函数 `t$()` 派生（形态与 `p<手机号>@sms.zailishui.dpdns.org` 的合成邮箱 `Lee()` 相关）；**未核实**：`t$()` 派生规则未完整读出，搜索好友按手机号查 `profiles.username` 依赖它（见 §7.2），必须核清再实现。
6. 退出登录、session 恢复：supabase-js 标准行为；原生版启动时读 Keychain → 有 refresh token 则刷新/校验，无则游客模式（只读大厅，身份不持久化）。

## 3. 房间：列表 / 开房 / join_room 等 RPC

数据层 = Supabase PostgREST：`{supabaseUrl}/rest/v1/<表>`，RPC = `POST {supabaseUrl}/rest/v1/rpc/<函数名>`，体为命名参数 JSON。表：`rooms`、`room_members`、`mic_seats`、`messages`（公屏）。

### 3.1 房间列表（大厅）

| 项 | 内容 |
|---|---|
| 请求 | `GET /rest/v1/rooms?select=*&is_public=eq.true&status=not.in.("closed","archived","deleted","ended")&order=created_at.desc&limit=100`（默认 limit 参数 100） |
| 鉴权 | 游客可读（anon）/ 登录用户 |
| 返回行字段（客户端消费） | `id`(uuid)、`name`、`description`（**JSON 字符串**，内含 `topic, micSeats, announcement, owner`）、`category`、`owner_id`、`is_public`、`member_count`、`status`、`created_at`、`updated_at` |
| 客户端过滤 | `member_count<=0` 丢弃；`updated_at/created_at` 超过 150s 前丢弃（残留房过滤） |
| 附带调用 | 列表拉取时若距上次 >60s，顺手 `POST /rest/v1/rpc/cleanup_stale_rooms`（无参，游客也可调，失败忽略） |
| 实时 | Realtime channel `rooms-list`：postgres_changes `*` 监听 `rooms` 与 `mic_seats` 两表，变化即重拉列表 |

### 3.2 开房

| 项 | 内容 |
|---|---|
| 请求 | `POST /rest/v1/rooms`，头 `Prefer: return=representation`（supabase-js `.insert(f).select().single()`） |
| 请求体 | `{name, description: JSON.stringify({topic, micSeats(默认10), announcement, owner}), category(默认"闲聊"), owner_id, is_public:true, member_count:1}` |
| 鉴权 | 必须登录（RLS）；密码房客户端直接拒绝（"暂时只支持公开房"），`is_public` 恒 true |
| 返回 | 完整房间行（含服务端生成的 `id`） |
| 超时/重试 | 8s 超时可取消；超时后按 `owner_id+name+created_at>=2分钟前` 回查是否已建上（防重复开房），原生版须保留此幂等回查 |
| 错误映射 | JWT 过期→提示重登；RLS 拒绝（42501）→提示重登；列不存在（PGRST204）→提示表结构对不上 |

### 3.3 join_room / leave_room / cleanup_stale_rooms（RPC）

| RPC | 方法/路径 | 参数 | 返回 | 鉴权 |
|---|---|---|---|---|
| `join_room` | `POST /rest/v1/rpc/join_room` | `{p_room: uuid}` | void（只看 error） | authenticated（SQL revoke anon） |
| `leave_room` | `POST /rest/v1/rpc/leave_room` | `{p_room: uuid}` | void | authenticated |
| `cleanup_stale_rooms` | `POST /rest/v1/rpc/cleanup_stale_rooms` | 无 | void | anon + authenticated |

语义（据 `01-join-room.sql`）：`join_room` = 进房登记 + **心跳**（安卓进房后每 30s 调一次）：清本房 150s 无心跳成员及残留麦位、upsert 自己 `room_members.last_seen_at`、按 150s 内人数更新 `rooms.member_count/updated_at`。`leave_room` = 删自己成员行+麦位并重算人数（安卓调用前先直删自己 `mic_seats` 行）。`cleanup_stale_rooms` = 全站清 150s 过期成员/麦位、重算人数、关空房（`status='closed'`）。

客户端调用纪律（原生版照抄）：`join_room` 5s 超时、最多 3 次重试（间隔 700ms×次数）；JWT 类错误不重试、提示重登；房 id 必须是 uuid 格式才调（本地演示房不调）。

### 3.4 麦位 claim_mic_seat 与成员/麦位读取

| 项 | 内容 |
|---|---|
| 占麦 RPC | `POST /rest/v1/rpc/claim_mic_seat`，体 `{p_room:uuid, p_seat_index:int(0..63), p_is_muted:bool}`，authenticated |
| 返回 | jsonb：`{ok:true, seat:{id,room_id,seat_index,user_id,is_muted,updated_at}}` 或 `{ok:false, error, occupied?:true}` |
| 语义 | 原子占麦：空位占、自己位更新、他人位且占位者 150s 无心跳可回收、活人占位拒绝；占麦同时刷新成员心跳；一人一房一麦（换座清旧座） |
| 客户端纪律 | 5s 超时、网络类错误重试 3 次；RPC 失败后有直写 `mic_seats` 的兜底路径（select/update/insert/delete，含 150s 残留判断）；静音切换（muteOnly）只直写 update，不走 RPC |
| 成员列表 | `GET /rest/v1/room_members?select=user_id,last_seen_at,joined_at&room_id=eq.<id>`，客户端按 150s 过滤 |
| 麦位列表 | `GET /rest/v1/mic_seats?select=seat_index,user_id,is_muted,updated_at&room_id=eq.<id>&order=seat_index` |
| 资料批量 | `GET /rest/v1/profiles?select=id,nickname,display_name,avatar_url,pub_key&id=in.(...)` |
| 实时 | channel `room-presence-<roomId>`：postgres_changes `*` 监听 `mic_seats`、`room_members`（filter `room_id=eq.<id>`），变化重拉成员/麦位 |
| 下麦 | 直删：`DELETE /rest/v1/mic_seats?room_id=eq.<id>&user_id=eq.<me>` |

### 3.5 房间公屏消息

| 项 | 内容 |
|---|---|
| 拉取 | `GET /rest/v1/messages?select=*&room_id=eq.<id>&order=created_at.desc&limit=100` 后反转 |
| 发送 | `POST /rest/v1/messages`，体 `{room_id, sender_id, content: JSON.stringify(其余字段)}`，`Prefer: return=representation` |
| content 内字段 | 客户端消息对象除 `room_id/sender_key` 外全部塞进 content JSON：`text`、`kind`（text/image/video/voice/location/caption 等）、`media_url`、`cipher_text`、`enc_meta` 等（加密字段见 §7.4 未核实） |
| 实时 | channel `room-messages-<roomId>`：postgres_changes INSERT `messages` filter `room_id=eq.<id>` |

**Swift 要点（房间）**：`description` 与 `content` 都是"JSON 字符串套娃"，Codable 先解外层、再解内层字符串；心跳用 `Task` 循环 30s 调 `join_room`，退房/切后台取消并调 `leave_room`；150s 过滤逻辑在客户端复刻（服务端清理不保证及时）。

## 4. 信令（wss 与 Realtime broadcast）

1.0.77 实际是**多路并行 + 去重**，不是单条 wss。原生版必须全路复刻，否则与安卓互通会丢信令：

### 4.1 主路：Supabase Realtime broadcast

连接：`wss://<ref>.supabase.co/realtime/v1/websocket?apikey=<anonKey>&vsn=1.0.0`（supabase-js 自动；原生用 SDK 或自实现 Phoenix channel 协议——**自实现成本高，优先评估 supabase-swift**）。

| 频道 topic | event | 用途 | 发送方式 |
|---|---|---|---|
| `signal-<roomKey>` | `signal` | 一对一/房间握手（offer/answer/ice 等） | channel send，`config.broadcast.self=false` |
| `call-inbox-<userId>` | `call` | 来电信令收件箱 | HTTP broadcast 优先，失败退 channel send |
| `dm-inbox-<userId>` | `dm` | 私聊即时提醒 | HTTP broadcast |
| `room-rtc-<roomId>` | `rtc` | 语音房 RTC 信令 | HTTP broadcast（与 wss 并行） |

HTTP broadcast：`POST {supabaseUrl}/realtime/v1/api/broadcast`，头 `apikey` + `Authorization: Bearer <access_token 或 anonKey>`，体 `{messages:[{topic, event, payload}]}`。

信令 payload 通用形态：`{from, to?, type, payload, at}`；`type` 已见 `offer/answer/ice/hangup/reject` 等（完整枚举未核实，开发时从安卓通话状态机逐个抄）。接收端过滤：`from==自己` 丢弃、`to` 存在且不是自己丢弃。

### 4.2 并行路：腾讯云 wss（语音房 RTC）

| 项 | 内容 |
|---|---|
| 地址 | `wss://zailishui.cn/ws?room=rtc-<roomId>&id=<userId>` |
| 发送 | JSON 原样转发：`{from, to?, type, payload, _mid, ...}`；连接未开时排队，`onopen` 后补发 |
| 接收 | 过滤 `type=="joined"` 与 `type=="pong"`（服务端帧）；其余同 broadcast 路合并，按 `_mid`（或 `type|from|payload前200字`）去重，去重集上限 600 |
| 重连 | 断线指数退避 1s→15s 自动重连（房内期间） |
| 鉴权 | 无（query 里只有 room/id） |

### 4.3 备用路：signal 域名 wss（默认关）

`signalingUrls` 三条（`wss://zailishui.cn/ws`、`wss://signal.zailishui.dpdns.org/signal`、`wss://signal.zailishui.us.ci/signal`），仅当主路 channel 订阅失败**且** `signalingEnabled=true` 时才逐条试（当前配置 false，即实际不启用）。连接形态：`<url>?room=<roomKey>&user=<userId>`，发送 `{to, type, payload}`，接收 `{from, type, payload, at}`（与 `zai-lishui-signaling/src/worker.js` 一致；该 Worker 未做 JWT 校验，`user` 参数自报）。

**Swift 要点**：`URLSessionWebSocketTask` 实现 wss 两路；ping/pong 与 `joined` 帧吞掉；信令消息用宽松 Codable（`payload` 为任意 JSON，用 `JSONValue` 枚举或 `Data` 透传，SDP/ICE 不要强类型解析丢字段）；去重与过滤逻辑照抄；后台/锁屏信令中断是 iOS 平台限制（对照表：正式版需 CallKit+PushKit+开发者账号，免费阶段如实降级）。

## 5. TURN / ICE 凭据接口（三路竞速，任一拿到腾讯 TURN 即用）

| 路 | 请求 | 参数 | 返回 | 鉴权 |
|---|---|---|---|---|
| A. wss | `wss://zailishui.cn/ws?room=ice&id=<随机串>`，连上后发 `{"type":"turn-credentials"}`，2.5s（另一处 4s）超时 | 无 | `{iceServers:[...]}`（兼容 `ice_servers`/`servers` 字段名） | **无** |
| B. admin API | `POST https://admin.zailishui.dpdns.org/api/ice`，2.5s 超时 | 体 `{purpose:"room"\|"voice"\|...}` | `{iceServers:[...]}` | `Authorization: Bearer <access_token>` |
| C. Ct actions | `Ct.getIceServers({ownerToken, purpose})` | — | `{iceServers}` | APK 内连不上，**原生版不实现** |

- `iceServers` 元素形态为标准 WebRTC：`{urls, username?, credential?}`（值不在此写）；客户端校验字符串中含 `turn:`/`turns:` + `turn.zailishui.cn` 才接受（防拿到旧/空配置）。
- 缓存：拿到后 8 分钟（480000ms）内复用；通话/进房前预取（prefetch），三路并行先到先得（1s 窗口）。
- 路由规则（用户定版）：语音/视频/房间优先腾讯云中转、直连竞速（1.0.77 all-start racing），下载优先海外链路，两者不混。

**Swift 要点**：WebRTC 需引入 GoogleWebRTC（免费开源，SPM/CocoaPods；体积与版本兼容未核实，引入前验证可构建）；`RTCIceServer` 由返回数组直译；凭据过期时间客户端不解析、靠 8 分钟缓存+失败重取，原生版照抄。**未核实**：TURN 凭据 TTL、username 格式、UDP 3478 在 iOS 蜂窝网下的可用性（安卓侧 UDP 入站也未从外部验证，记忆已注明）。

## 6. 聊天 / 好友 / 资料

### 6.1 私聊 direct_messages

| 操作 | 请求 | 说明 |
|---|---|---|
| 发送 | `POST /rest/v1/direct_messages` 体 `{sender_id, receiver_id, content: JSON.stringify(消息对象)}`，返回整行 | content 内字段同公屏（text/kind/media_url/cipher_text/enc_meta…）；另有 `kind:"room-key"` 的房间钥匙包消息也走此表 |
| 拉取会话 | `GET /rest/v1/direct_messages?select=*&or=(and(sender_id.eq.<me>,receiver_id.eq.<peer>),and(sender_id.eq.<peer>,receiver_id.eq.<me>))&order=created_at.desc&limit=100` 后反转 | |
| 收件箱拉取 | `GET ...?receiver_id=eq.<me>&order=created_at.desc&limit=200`（筛 room-key 等） | |
| 语音已收回执 | 先 GET 单行，改 content：清空 `cipher_text/media_url/enc_meta`、置 `voice_received:true`，再 `PATCH /rest/v1/direct_messages?id=eq.<id>` | 服务端副本删除语义的一部分；7 天未收自动删靠服务端（未核实实现） |
| 实时 | channel `direct-messages-<me>` postgres_changes INSERT（receiver/sender 双 filter）+ `dm-inbox-<me>` broadcast 提醒（§4.1） | 断线退避重连 1.5s→20s |

### 6.2 好友 friend_requests

状态机：`pending → accepted / rejected`；删除好友 = 先 DELETE accepted 行，失败则 UPDATE 为 rejected。

| 操作 | 请求 |
|---|---|
| 查两人关系 | `GET /rest/v1/friend_requests?select=*&or=(and(requester_id.eq.<me>,addressee_id.eq.<peer>),and(requester_id.eq.<peer>,addressee_id.eq.<me>))&order=created_at.desc&limit=5` |
| 发申请 | `POST /rest/v1/friend_requests` 体 `{requester_id, addressee_id, status:"pending", message?}`（验证消息 ≤100 字；`message` 列不存在时去掉重试——兼容旧表） |
| 改验证消息/重发 | `PATCH ...?id=eq.<id>` 体 `{message?, status:"pending", updated_at}` |
| 同意/拒绝 | `PATCH ...?id=eq.<id>&addressee_id=eq.<me>&status=eq.pending` 体 `{status:"accepted"\|"rejected", updated_at}`，`Prefer: return=representation`，返回空=已被处理 |
| 我的申请列表 | `GET ...?or=(requester_id.eq.<me>,addressee_id.eq.<me>)&order=created_at.desc&limit=200`，再批量查 profiles 补昵称头像 |
| 实时 | channel `friend-requests-<me>-<随机>` postgres_changes `*`（addressee/requester 双 filter）；另有 8s 轮询兜底弹横幅（服务端 publication 未确认时） |

### 6.3 资料 profiles / 头像 / 搜索 / 在线状态

| 操作 | 请求 | 字段 |
|---|---|---|
| 读资料 | `GET /rest/v1/profiles?select=*&id=eq.<id>`（maybeSingle） | `id, nickname, display_name, avatar_url, bio, gender, birthday, short_id, pub_key, username, is_online, last_seen_at, created_at` |
| 写资料 | `POST /rest/v1/profiles` upsert（`Prefer: resolution=merge-duplicates`，onConflict=id） | `{id, nickname, display_name(=nickname), avatar_url, bio, gender, birthday, short_id(客户端派生 Vv(id)), pub_key, username(手机号派生), updated_at}`；列不存在时逐个删列重试（gender/birthday/short_id/pub_key） |
| 在线心跳 | `PATCH /rest/v1/profiles?id=eq.<me>` 体 `{is_online:true, last_seen_at}` | |
| 头像上传 | Supabase Storage：`POST {supabaseUrl}/storage/v1/object/avatars/<userId>/avatar.webp`（upsert，`Content-Type: image/webp`，cacheControl 86400），公开 URL `{supabaseUrl}/storage/v1/object/public/avatars/<userId>/avatar.webp` | 需登录 |
| 搜人 | 手机号：先派生 `username` 再 `GET profiles?select=id,nickname,display_name,avatar_url,bio&username=eq.<派生值>&limit=5`；8 位短 ID：`short_id=ilike.<输入>`，不中再拉最近 1000 人本地比对；昵称：`or=(nickname.ilike.%<词>%,display_name.ilike.%<词>%)&limit=20` | 短 ID 派生 `Vv(id)` 与 username 派生 `t$(phone)` **均未完整核实**，实现搜索/资料前必须从安卓代码抄准 |

### 6.4 媒体上传（R2 presign）与删除

| 步骤 | 请求 |
|---|---|
| 1. 要预签名 | `POST https://upload.zailishui.dpdns.org/presign`，`Authorization: Bearer <access_token>`，体 `{filename, contentType, size, folder}`（folder 已见 `chat/rooms/posts/files/voice/feedback` 等）；15s 超时，401 时 refresh 后重试一次；413=超 50MB |
| 2. 直传 | `PUT <返回 uploadUrl>`，头 `Content-Type`，体为文件字节；超时 `min(120s, 30s+sizeKB*60ms)` |
| 返回 | `{uploadUrl, key, publicUrl?}`；公开地址缺省 `cdnBase + "/" + key`，备用地址把 cdn 主域名换成备域名 |
| 删除 | `POST https://upload.zailishui.dpdns.org/delete`（由 presign URL 替换后缀），Bearer 鉴权，体 `{key}`；仅删 `chat/rooms/posts/files/voice/` 前缀 |

**Swift 要点**：`URLSession.upload` 分片/进度回调；图片先压缩（安卓头像转 webp，原生可用 JPEG 但注意与安卓显示兼容）；HEIC 需转码再传（对照表待真机抽测项）。

### 6.5 其他表（顺带核清）

| 表 | 用法 |
|---|---|
| `posts` | 动态：`GET ?select=*&order=created_at.desc&limit=100`（客户端过滤 hidden/private）；`POST` 体 `{user_id,nickname,title,body,tags,location,visibility,image_urls[],video_url}`；`DELETE ?id=eq.` |
| `settings` + `announcements` | 启动拉取：`GET settings?select=*`（key/value，`feature_voice/publish/food/messages/activities/listings` 开关、`announcement` 文案）+ `GET announcements?select=*&order=created_at.desc&limit=1`（`content, enabled`） |

**未核实（聊天）**：端到端加密的密钥交换与 `cipher_text/enc_meta/pub_key` 具体算法（安卓有本地加密与 room-key 分发，须单独审计加密层才能与安卓互通加密消息）；敏感词过滤在客户端还是服务端；离线 7 天删除与"收到删服务端副本"对图片/视频是否已实现（记忆：仅语音有回执，其余未确认）。

## 7. AI 接口（聊天 + TTS）

### 7.1 AI 聊天

| 项 | 内容 |
|---|---|
| 请求 | `POST https://admin.zailishui.dpdns.org/api/ai/chat`，`Authorization: Bearer <access_token>`，30s 超时可取消 |
| 请求体 | `{messages:[{role:"user"\|"assistant", content}, ...]}`：最近 12 条原文 + 本地记忆备注拼成的首条 user 消息（服务端只收 user/assistant、滤 system）；一次发送扣一次积分 |
| 成功返回 | `{ok:true, reply, points:{charged:boolean, balance, free_left}}` |
| 失败 | 非 2xx 或 `ok:false` → `{message}`；客户端提示"不扣积分" |
| 本地记忆 | 只存本机：历史 `zlsAiChatV1`（200 条/单条 2000 字）、记忆 `zlsAiMemoryV1`（名字/偏好/备注各 ≤20）、摘要 `zlsAiSummaryV1`（≤600 字）；原生版用文件/UserDefaults 同语义，清空只清本机 |

### 7.2 TTS 播报

| 项 | 内容 |
|---|---|
| 请求 | `GET https://zai-lishui-api.go.altare.global/api/tts?voice=<音色ID>&text=<URL编码文本>`，无鉴权，返回音频流直接播放 |
| 音色 ID | `zh-CN-XiaoxiaoNeural`（默认晓晓）等 12 个 Neural 音色，清单在安卓注入脚本 `VOICES` 数组，照抄 |
| 分句 | 客户端按标点切句、单句截断 180 字逐句请求播放；失败退系统 TTS（原生用 `AVSpeechSynthesizer` zh-CN） |

**Swift 要点**：AI 听话用系统 `SFSpeechRecognizer`（zh-CN）或复刻离线模型——对照表已定默认关、真机验抢麦后再开；播报用 `AVPlayer` 流式播 TTS URL，句间衔接与打断（barge-in）逻辑照安卓状态机。**未核实**：Altare 网关可用性（记忆：单点 Gemini、admin 登录曾被拒、AI"服务未配置"未确认修复），iOS 版 AI 能否通取决于服务端，非客户端问题，须先在线上验证再承诺。

## 8. 积分 / 邀请 / 反馈

基址 `https://admin.zailishui.dpdns.org`，统一封装 `api(path, body?)`：有 body=POST、无=GET，头 `Authorization: Bearer <access_token>` + JSON；`!ok || ok===false` 抛 `{message}`。

| 接口 | 方法/路径 | 参数 | 返回（客户端消费） |
|---|---|---|---|
| 我的积分 | `GET /api/points/me` | 无 | `{ok, balance, invitedCount, freeLeft}`（AI 页兼容 `free_left` 命名，两处都读——原生版两个都解） |
| 领邀请礼包 | `POST /api/points/claim-invite` | `{code}` | `{ok?, message}`；成功提示邀请人到账 100 积分 |
| 提交反馈 | `POST /api/feedback` | `{kind:"bug"\|"suggest", content（可拼"\n联系方式：..."）, mediaUrls:[≤6个], appVersion}` | `{message}`；附件先走 §6.4 presign（folder=feedback） |

邀请码与链接：邀请码形态 `LS` + 6 位（优先服务端 `code`，兜底本地随机存 `gongyou-invite-code`）；分享链接 `https://zailishui.cn/?invite=<code>`（干净域名无尾巴）。规则：邀请 1 人 +100 积分、AI 每日免费 20 次、超出 1 次扣 1 积分（客户端文案口径，服务端为准）。

**未核实**：邀请码服务端生成/校验细节（安卓另有 `Ct.claimInvite` 旧路，APK 内连不上，已被 claim-invite 替代领礼包，但邀请信息查询 `invite-info` 仍可能走 Ct——原生版须确认邀请页数据来源，必要时只用 points/me + 本地码）；反馈 10 秒自动回复/客服账号是服务端行为，客户端只有提交接口，反馈会话列表接口**未在安卓客户端发现**（用户看不到回复线程？须与产品确认）；积分变动通知靠客户端 toast（扣分/到账），无推送。

## 9. 版本接口

| 项 | 内容 |
|---|---|
| 请求 | `GET https://admin.zailishui.dpdns.org/api/version?t=<毫秒时间戳>`，无鉴权，`cache:no-store`，8s 超时 |
| 返回 | `{version, url, urls[], notes, size, sha256, nativeUrls[], forceUpdate\|force}`；客户端过滤掉 `cdn.zailishui.us.ci` 的重复链路，`url` 并入 `urls` 首位 |
| 安卓行为 | 与本机版本（原生桥 `getAppVersion()`，兜底写死 "1.0.77"）逐段数字比较；新版弹更新（详细 notes），三链路下载 APK 校验 sha256 后安装 |

**Swift 要点**：iOS **绝不能下 APK**（对照表已拦截）；原生版只用此接口做"有新版"提示，跳转 TestFlight/App Store（链接未开通前占位/不弹）；`notes` 可复用展示。**未核实**：服务端是否有 iOS 专用字段（客户端未见），大概率没有，需要时服务端加字段（免费改 Worker，但本地 admin 源码过期、须 patch 线上）。

## 10. 其他外呼（非核心，列明防漏）

| 服务 | 用途 | 备注 |
|---|---|---|
| `api.open-meteo.com/v1/forecast`、`air-quality-api.open-meteo.com/v1/air-quality` | 首页天气/空气 | 无 key，参数 lat/lon 等；原生照抄 URL 模板 |
| `apis.map.qq.com/ws/geocoder/v1/`、`/ws/place/v1/search`、`/ws/place/v1/suggestion`、`map.qq.com/api/gljs?key=...` | 发位置/地点搜索/地图 | 腾讯地图 key 在安卓代码内（不在此写值）；原生版发位置应改 MapKit + 上述 WebService 搜索，或评估腾讯地图 iOS SDK（免费额度/合规未核实） |
| `api.bigdatacloud.net/data/reverse-geocode-client`、`whois.pconline.com.cn/ipJson.jsp` | 反查地名/IP 定位兜底 | 无 key |
| `kuaidi100.com` | 快递查询（常用工具） | 跳转/嵌入形态未细审 |
| Ct actions（`getServiceConfig/getIceServers/claimInvite` 等） | 原 ts-spaces 后端 | APK 内连不上；外卖/拼单下单付款走 Ct（对照表：安卓 1.0.77 本身大概率断，须改 Supabase 直写）——**原生版不要依赖 Ct**， commerce 接口须另行设计/审计 |

## 11. Swift 原生落地要点汇总

1. **网络层**：单 `APIClient`（URLSession async/await）+ 三个基址常量（Supabase / admin / upload）+ TTS 基址；统一错误模型 `{message, error, retryAfter, code}`；401→refresh→重试一次。
2. **Supabase 接入二选一**：(a) 官方 supabase-swift（免费开源）覆盖 Auth/PostgREST/Realtime/Storage，省 Phoenix 协议实现；(b) 全手写 REST + 自实现 Realtime websocket。推荐先验证 (a) 能否免费构建（SPM 拉取需网络、版本 API 以其文档为准，本审计未核实），不行再手写。无论哪种，接口语义以本报告为准。
3. **存储**：refresh/access token → Keychain；deviceId、短信限频、AI 本地记忆、邀请码 → UserDefaults/文件；聊天媒体缓存 → App 沙盒（设置里一键清理，微信式）。
4. **实时**：Realtime 频道清单见 §3/§4/§6，逐个订阅、断线退避重连（参数照抄）；postgres_changes 依赖服务端 publication 配置（friend_requests/rooms 是否已加入未核实，安卓有探测+轮询兜底，原生版保留轮询兜底）。
5. **WebRTC**：GoogleWebRTC + §5 三路 ICE + §4 信令合并去重；先接通后加密的顺序（用户定版：call/room first、密钥后台建、 seamless 切换）；不要引入激进 ICE restart 定时器（1.0.57/58 回归教训）。
6. **平台降级如实**：无开发者账号（688 元/年）则无 CallKit/APNs/Universal Links/TestFlight——免费阶段只能真机直装/侧载类方案（具体分发方式不在本审计范围），后台来电/推送做不到就明说，不假装。
7. **字段宽容**：所有服务端行 Codable 字段可选 + 默认值；`description/content` 二次 JSON 解析失败时降级纯文本（照安卓 `xg()` 映射）。

## 12. 未核实项清单（开发前/联调时逐项销账）

1. 线上 Supabase 实际 schema/RLS/publication 与部署 SQL 是否一致（join/claim RPC、friend_requests.message 列、profiles 各列、posts 表）。
2. 短信 `verify` 的 `tokenHash` 分支参数；`username`/`short_id` 派生函数（`t$()`/`Vv()`）确切算法。
3. 端到端加密算法与密钥分发（pub_key/room-key/cipher_text/enc_meta），不核清则加密消息与安卓不互通。
4. 信令 `type` 完整枚举与通话状态机细节（offer/answer/ice/hangup/reject 之外）。
5. TURN 凭据 TTL、wss `/ws` 服务端实现与 ping 周期、UDP 中转在真实网络可用性。
6. admin 线上 Worker 实际路由与返回（本地源码过期）：AI 网关配置、points 字段命名（freeLeft vs free_left）、feedback 回复线程、version 的 iOS 字段。
7. 邀请信息查询是否仍依赖 Ct；外卖/拼单交易接口（安卓本身断）如何重做。
8. 离线缓存 7 天删除、收到删服务端副本（图片/视频/文件）服务端实现情况。
9. supabase-swift / GoogleWebRTC 免费引入与构建验证（版本、体积、最低 iOS 版本）。
10. 1.0.77 安卓真机未确认项（房间/通话/AI/字幕）——iOS 联调基准应以服务端实测为准，不要把安卓未证行为当真理。
