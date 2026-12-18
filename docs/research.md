# 技术调研记录

调研日期：2026-12-18

## 1. Bilibili API 调研

### 1.1 资料来源说明

原参考仓库 [SocialSisterYi/bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect) 已于 2026-01-28 停止维护并清空，默认分支仅保留 `deprecated` 停更声明。本次调研使用清理前的 fork 快照 [rinnein/bilibili-API-collect](https://github.com/rinnein/bilibili-API-collect)（最后提交 2026-01-22），内容与清理前一致。

**线上接口可能随时调整，阶段 2 实现时需以实测结果为准，并为不可用接口提供明确的错误提示与兼容降级。**

### 1.2 统一约定

- 响应结构：`{ "code": num, "message": str, "ttl": num, "data": ... }`，`code == 0` 表示成功。
- 请求头：统一使用正常浏览器 `User-Agent`，带 `Referer: https://www.bilibili.com/`；避免 UA 包含 `python` 等敏感串。
- 认证：登录态依赖 Cookie（`SESSDATA`、`bili_jct`、`DedeUserID`、`DedeUserID__ckMd5` 等）；需要 CSRF 的写接口传 `csrf = bili_jct`。
- 音频流 CDN 防盗链：请求音频流必须带 `.bilibili.com` 域下的 `Referer` 与非空 `User-Agent`，否则返回 403。

### 1.3 二维码登录

| 步骤 | 方法与地址 | 关键参数 / 返回 |
| --- | --- | --- |
| 申请二维码 | `GET https://passport.bilibili.com/x/passport-login/web/qrcode/generate` | 返回 `data.url`（二维码内容）与 `data.qrcode_key`，有效期 180 秒 |
| 轮询状态 | `GET https://passport.bilibili.com/x/passport-login/web/qrcode/poll?qrcode_key=...` | 返回 `data.code`、`data.url`、`data.refresh_token`、`data.timestamp` |

`data.code`：`0` 登录成功，`86038` 二维码失效，`86090` 已扫码未确认，`86101` 未扫码。文档未规定轮询间隔，工程上采用约 2 秒间隔并做退避。

登录成功后需保存响应头 `Set-Cookie`（`SESSDATA`、`bili_jct`、`DedeUserID`、`DedeUserID__ckMd5`、`sid` 等）与 `refresh_token`。Cookie 过期时间以 `Set-Cookie` 的 `Expires` / `Max-Age` 为准；`SESSDATA` 为 `HttpOnly; Secure`，客户端需通过 HTTP 客户端 Cookie 管理或解析响应头保存，不能依赖 JS。

补充：`GET https://passport.bilibili.com/x/passport-login/web/cookie/info` 可检查是否需要刷新 Cookie；完整刷新流程涉及 `CorrespondPath`（RSA-OAEP）与多个接口，阶段 2 先实现登录态检测与重新登录，Cookie 自动刷新作为可选增强。

### 1.4 WBI 签名

- 从 `GET https://api.bilibili.com/x/web-interface/nav` 的 `data.wbi_img.img_url` / `sub_url` 截取文件名（去扩展名）得到 `img_key`、`sub_key`（未登录时也存在）。按日更新，应缓存。
- `raw = img_key + sub_key`，按 `MIXIN_KEY_ENC_TAB` 重排后取前 32 位得到 `mixin_key`。
- 请求参数加 `wts`（Unix 秒），过滤值中的 `!'()*`，按 key 升序排序，URL 编码（大写十六进制、空格为 `%20`），拼接 `mixin_key` 后取 MD5 小写得到 `w_rid`，将 `w_rid` 与 `wts` 加入原参数。
- 文档验证向量：`img_key=7cd084941338484aae1ad9425b84077c`、`sub_key=4932caff0ff746eab6f01bf08b70ac45` → `mixin_key=ea1db124af3c7062474693fa704f4ff8`。实现时用该向量做单元测试。

### 1.5 核心接口清单

| 功能 | 接口 | WBI | 登录 |
| --- | --- | --- | --- |
| 用户信息 / 登录态 | `GET https://api.bilibili.com/x/web-interface/nav` | 否 | 可选（未登录 `code=-101`） |
| 视频信息 | `GET https://api.bilibili.com/x/web-interface/wbi/view`（或 `/x/web-interface/view`） | 路径含 wbi，需实测 | 部分视频需要 |
| 视频搜索 | `GET https://api.bilibili.com/x/web-interface/wbi/search/type`（`search_type=video&keyword=...`） | 是 | 需要 `buvid3` Cookie |
| 收藏夹列表 | `GET https://api.bilibili.com/x/v3/fav/folder/created/list-all?up_mid=...` | 文档未标注 | 是 |
| 收藏夹内容 | `GET https://api.bilibili.com/x/v3/fav/resource/list?media_id=...&ps=20&pn=1` | 文档未标注 | 是（私密/查询权限） |
| 稍后再看 | `GET https://api.bilibili.com/x/v2/history/toview` | 文档未标注 | 是 |
| 历史记录 | `GET https://api.bilibili.com/x/web-interface/history/cursor` | 文档未标注 | 是 |
| 用户空间投稿 | `GET https://api.bilibili.com/x/space/wbi/arc/search?mid=...` | 是 | 可选 |
| 音频流（视频伴音） | `GET https://api.bilibili.com/x/player/wbi/playurl?bvid=...&cid=...&fnval=16&platform=pc` | 是 | 可选（高音质/会员内容需登录或大会员） |

### 1.6 音频流获取方案

采用 `/x/player/wbi/playurl` + `fnval` 位掩码获取 DASH：

- `fnval=16` 仅 DASH；`fnval=16|256=272` 同时请求杜比音频；`fnval=4048` 请求全部可用 DASH 流。阶段 2 以 `fnval=16` 为基础，并按需请求杜比 / 无损（`dash.dolby.audio`、`dash.flac.audio`）。
- `platform=pc` 返回 DASH 流，需要携带 `Referer` / `User-Agent`；`platform=html5` 免 Referer 但仅返回音视频混合 MP4，不用于纯音频播放。
- 音频流对象字段：`id`、`baseUrl` / `base_url`、`backupUrl` / `backup_url`、`bandwidth`、`mimeType`、`codecs`。注意解码 `\u0026` 转义。
- 音频音质代码：`30216` 64K、`30232` 132K、`30280` 192K、`30250` 杜比全景声（`dash.dolby.audio`）、`30251` Hi-Res 无损（`dash.flac.audio`）。
- 选择策略：在接口实际返回的流中按可用最高音质选择（优先 `30251` → `30250` → `30280` → `30232` → `30216`），不假设所有视频都有无损；多个流同 id 时取 `bandwidth` 较高者；播放失败时依次尝试 `backupUrl`。
- URL 有效期约 120 分钟，过期需重新解析；多 P 视频切换分 P 需更换 `cid` 重新请求。
- 音频区（au/sid）有独立接口，Musplay 当前聚焦视频伴音，音频区接口作为后续可选扩展。

### 1.7 错误码与风控

| code | 含义 | 处理 |
| --- | --- | --- |
| 0 | 成功 | — |
| -101 | 账号未登录 | 标记登录过期，提示重新登录 |
| -111 | csrf 校验失败 | 检查 `bili_jct` 与 `csrf` 参数 |
| -352 | 风控校验失败 | 检查 WBI 签名、UA、Referer，退避重试 |
| -400 | 请求错误 | 展示接口 message |
| -403 | 权限不足 | 提示需要登录或相应权限，不绕过 |
| -404 | 无视频 / 不存在 | 提示资源不存在 |
| -412 | 请求被拦截（IP 风控） | 停止高频重试，指数退避并提示稍后再试 |
| -799 | 请求过于频繁 | 限速与退避 |
| 86038 / 86090 / 86101 | 二维码失效 / 已扫码未确认 / 未扫码 | 登录流程状态提示 |
| 11010 | 收藏夹内容不存在 | 提示 |
| 62002 / 62004 / 62012 | 稿件不可见 / 审核中 / 仅 UP 主可见 | 提示 |
| 90001 / 90003 | 稍后再看已满 / 稿件已删除 | 提示 |

- 搜索要求 Cookie 包含 `buvid3`；可通过 `GET https://api.bilibili.com/x/frontend/finger/spi` 获取 `data.b_3` / `data.b_4`。
- 文档未给出官方安全 QPS；实现上请求串行化、缓存 nav/WBI key/视频信息/播放地址（120 分钟内复用）、失败指数退避。

### 1.8 来源索引

- 二维码登录：`docs/login/login_action/QR.md`
- 登录信息：`docs/login/login_info.md`
- Cookie 刷新：`docs/login/cookie_refresh.md`
- WBI 签名：`docs/misc/sign/wbi.md`
- 错误码：`docs/misc/errcode.md`
- 视频信息：`docs/video/info.md`
- 视频流：`docs/video/videostream_url.md`
- 搜索：`docs/search/search_request.md`、`docs/search/search_response.md`
- 收藏夹：`docs/fav/info.md`、`docs/fav/list.md`
- 稍后再看 / 历史：`docs/historytoview/toview.md`、`docs/historytoview/history.md`
- 用户空间：`docs/user/space.md`
- 音频区：`docs/audio/musicstream_url.md`
- buvid3/4：`docs/misc/buvid3_4.md`

以上路径均位于快照仓库 `https://github.com/rinnein/bilibili-API-collect` 的 `master` 分支。

## 2. 音频引擎方案评估（阶段 3 决策输入）

| 方案 | Windows | Linux (Wayland/X11) | Android | 备注 |
| --- | --- | --- | --- | --- |
| `just_audio` | 需 `just_audio_windows` 等实现 | 依赖 `just_audio_media_kit` 或 GStreamer 实现 | 官方支持（ExoPlayer） | Android 生态成熟；桌面端支持依赖第三方实现 |
| `media_kit`（libmpv） | 支持 | 支持（不依赖 X11，Wayland 可用） | 支持 | 支持 FLAC / AAC 等格式、HTTP 头与缓冲控制；需评估 libmpv 打包体积与许可证（LGPL/GPL 依构建而定） |
| Android `audio_service` + `just_audio` | — | — | 后台播放、MediaSession、音频焦点 | 与 `media_kit` 亦可组合 |

初步结论（待阶段 3 实测确认）：

- 统一抽象 `AudioPlayerEngine` 接口；Android 优先 `just_audio` + `audio_service`，桌面端优先评估 `media_kit`（libmpv）。
- 引入任何音频依赖前检查其许可证与桌面打包可行性（libmpv 动态链接与 LGPL 合规）。
- Linux 媒体控制使用 MPRIS 2.0（D-Bus），不依赖 X11 专用方案。

## 3. 依赖许可证检查

见 [docs/licenses.md](licenses.md)。
