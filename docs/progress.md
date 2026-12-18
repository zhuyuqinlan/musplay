# 开发进度

## 阶段 1：项目基础（已完成）

完成日期：2026-12-18

### 已完成内容

- 使用 `flutter create` 初始化 Flutter 工程，平台包含 `windows`、`linux`、`android`，包名 `com.zhuyuqinlan.musplay`。
- 引入并审计依赖：`material_ui`、`flutter_riverpod`、`go_router`、`dio`、`intl`、`shared_preferences`（审计见 [licenses.md](licenses.md)）。
- 建立 `lib/` 分层目录：`app/`、`core/`、`data/`、`features/`、`platform/`。
- 实现浅色 / 深色 Material 3 主题（种子色 `#6E56CF`）。
- 实现主题模式设置（跟随系统 / 浅色 / 深色），通过 `SharedPreferences` 持久化。
- 实现响应式外壳：
  - 桌面端（宽度 ≥ 840）：侧边栏 + 内容区 + 底部播放栏。
  - 移动端（宽度 < 840）：内容区 + 底部 `NavigationBar`（首页、搜索、收藏、歌单、设置）。
- 使用 GoRouter `StatefulShellRoute.indexedStack` 建立 7 个导航目标（首页、搜索、收藏夹、历史、歌单、下载、设置），导航定义集中于 `AppDestination`。
- 首页：项目概览、阶段进度、模块入口；设置页：主题切换、版本信息、开源许可页、致谢与声明。
- 其余模块为明确的阶段说明页，不含虚假功能或无效按钮。
- 桌面窗口标题与默认尺寸更新为 `Musplay` / `1280x800`；Android 应用名更新为 `Musplay`。
- 新增 `LICENSE`（MIT，Copyright (c) 2026 zhuyuqinlan）、`README.md`、`docs/architecture.md`、`docs/research.md`、`docs/licenses.md`、`docs/progress.md`。
- 完成 Bilibili API 技术调研（见 [research.md](research.md)），作为阶段 2 实现依据。

### 验证记录

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test` | 4 个测试全部通过（桌面布局、移动端导航、主题切换与持久化、主题恢复） |
| `flutter build linux --debug` | 成功：`build/linux/x64/debug/bundle/musplay` |
| `flutter build apk --debug` | 成功：`build/app/outputs/flutter-apk/app-debug.apk`（本机 TUNA 镜像缺少当前 Flutter revision 的引擎产物，使用 `FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com` 覆盖后构建成功） |

未在本机验证：Windows 构建（需 Windows 主机）。

## 阶段 2：Bilibili API（已完成）

完成日期：2026-12-18

### 已完成内容

- 网络层（`lib/core/network`）：
  - `BilibiliApiClient`：统一 Dio 请求、Cookie 附加与 `Set-Cookie` 写回、WBI 签名、业务 `code` 校验与错误映射；网络层不依赖 Riverpod。
  - `CookieStore`：记录 Cookie 作用域（`domain` / `hostOnly`）与过期时间，按请求 host 匹配；处理 `Max-Age=0` / 过期删除；通过 `SecureKeyValueStore` 持久化；安全存储不可用时降级为内存 Cookie 并暴露 `persistenceAvailable`。
  - `SecureKeyValueStore`：生产使用 `flutter_secure_storage`，测试使用 `MemoryKeyValueStore`。
  - `WbiSigner`：实现 `mixin_key` 与 `w_rid`，使用文档验证向量测试；`BilibiliApiClient` 从 `nav` 的 `data.wbi_img` 获取并缓存密钥（未登录 `-101` 时仍读取 `data`），遇到 `-352` 清空缓存并重签重试一次。
  - 搜索前通过 `x/frontend/finger/spi` 获取 `buvid3` / `buvid4`。
  - `BilibiliException` 体系：登录过期（-101 / -658）、风控（-352 / -412 / -799 / -509）、权限（-403 / -689）、不存在（-404 / 稿件不可见类）、网络异常、解析异常。
- 数据层（`lib/data`）：
  - 模型：`BilibiliUser`、`VideoSummary`、`VideoSearchResult`、`VideoDetail`、`VideoPage`、`AudioStream`、`PlayUrlResult`、`QrCodeInfo`、`QrLoginPollResult`、`AuthState`、`VideoDetailBundle`。
  - 服务：`AuthApi`（二维码生成 / 轮询、nav、buvid）、`VideoApi`（搜索、视频详情，`wbi/view` 失败回退 `/x/web-interface/view`）、`PlayUrlApi`（`player/wbi/playurl`，`fnval=4048`、`platform=pc`）。
  - 仓库：`AuthRepository`（登录态恢复、二维码登录、`refresh_token` 持久化、退出）、`VideoRepository`、`AudioStreamRepository`（按 `(bvid, cid)` 内存缓存 110 分钟，支持强制刷新）。
  - 音频流解析：合并 `dash.audio` / `dash.dolby.audio` / `dash.flac.audio`，按音质优先级排序（30251 → 30250 → 30280 → 30232 → 30216，同 id 取高带宽）；流对象携带 `Referer` / `User-Agent` 与主 / 备用候选地址。
  - BV / AV 号与视频链接解析（`core/utils/video_reference.dart`）。
- 功能层（`lib/features`）：
  - 账号：`AuthController`（`AuthUnknown` / `AuthLoggedOut` / `AuthLoggedIn` / `AuthExpired`）、`QrLoginController`（2 秒轮询、180 秒超时、状态机、页面销毁取消、登录成功后刷新登录态）。
  - 登录页（`/login`）：二维码展示、加载 / 等待 / 已扫码 / 过期 / 失败 / 成功状态、刷新二维码、安全提示。
  - 搜索页：关键词搜索、BV / AV 号与链接解析、分页自动加载、骨架屏、空态 / 错误态、结果列表。
  - 视频详情页（`/video/:routeId`）：视频信息、分 P 切换、可用音频流列表与推荐标记、刷新。
  - 设置页新增账号分组（登录 / 过期 / 已登录信息 / 退出登录 / 密钥环不可用提示）；桌面侧边栏新增账号入口。
- 设计：由 designer 产出 `docs/design.md` 与设计 tokens（`app_tokens.dart`、`app_colors.dart`），更新主题、侧边栏、页面骨架、播放栏与首页视觉；新增页面遵循同一设计语言。
- 架构评估：由 oracle 评估阶段 2 方案，采纳 Cookie 作用域与过期、安全存储降级、`buvid3`、二维码轮询生命周期、音频流 headers 与候选地址、WBI 重试一次、阶段 2 不提前抽象播放引擎等建议（见 [architecture.md](architecture.md)）。
- 随应用分发 libmpv：`linux/libmpv.cmake` 在构建时下载并校验 LGPL-3.0-or-later 的 `libmpv-r29`（x86_64 / aarch64），安装到 `bundle/lib/libmpv.so.2`；`findBundledLibmpv()` 在运行时优先加载随包库；`third_party/libmpv/` 保存许可证与源码说明并注册到 `LicenseRegistry`。Windows 由 `media_kit_libs_windows_audio` 随构建打包 `libmpv-2.dll`。
- 文档：更新 `README.md`、`AGENTS.md`、`docs/architecture.md`、`docs/licenses.md`、`docs/progress.md`。

### 验证记录

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test` | 33 个测试全部通过：WBI 向量、Cookie 作用域 / 过期 / 持久化 / 降级、错误映射、音频流解析与排序、搜索 / 详情模型解析、BV/AV 解析、API 客户端签名与 `-352` 重试、二维码轮询中间态、登录态恢复、搜索 → 视频详情集成流程、扫码登录页展示、二维码轮询状态机、主题与导航 |
| `flutter build linux --debug` | 成功：`build/linux/x64/debug/bundle/musplay`。本机缺少 `libsecret-devel` 头文件，验证时临时从 Fedora RPM 提取头文件到 `/tmp/opencode/libsecret-root` 并通过 `PKG_CONFIG_PATH` 指向；正式开发需执行 `sudo dnf install libsecret-devel` |
| `flutter build apk --debug` | 成功：`build/app/outputs/flutter-apk/app-debug.apk`（使用 `FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com` 覆盖 TUNA 镜像缺失的引擎产物） |

### 待实测确认（真实网络环境）

- `wbi/view` 是否要求 WBI 签名（已实现签名 + 非 WBI 回退）。
- `fnval=4048` 与 `fnval=16` 的实际返回差异。
- 未登录 + `buvid3` 时搜索是否可用。
- 视频 Hi-Res 无损 / 杜比音轨的实际权限与返回结构。

## 阶段 3：播放器（已完成）

完成日期：2026-12-18

### 已完成内容

- 引擎选型与接入：
  - `just_audio`（Android 使用 ExoPlayer）+ `just_audio_media_kit` / `media_kit` / libmpv（Linux、Windows 桌面后端）。
  - `audio_service` 提供 Android 后台播放、通知栏、锁屏与耳机按键；`audio_service_mpris` 提供 Linux MPRIS 2.0；`audio_service_win` 提供 Windows SMTC；`audio_session` 配置音乐会话。
  - `JustAudioEngine` 实现统一 `AudioEngine` 接口，订阅播放事件、位置、时长、缓冲、音量、倍速与错误流。
- 播放协调器（纯 Dart，可单测）：
  - 队列管理：`playItem`、`playQueue`、`addToQueue`（去重 / playNext）、`removeAt`、`clearQueue`、`playAt`、`next`、`previous`。
  - 播放控制：播放 / 暂停 / 停止 / 进度拖动 / 音量 / 倍速 / 循环（off / all / one）/ 随机。
  - 队列项只保存视频引用与音质偏好，播放时解析音频流；候选地址逐个尝试 → 强制刷新 playurl 重试 → 连续失败自动跳过（最多 3 次）→ 错误态提示。
  - 运行时错误自动刷新音频流并从原位置恢复（最多 1 次）；加载代数防止自动切歌竞态。
  - 断点恢复：`SharedPreferencesPlaybackPositionStore` 记录每首曲目进度，重新加载时从断点继续。
- 系统媒体控制：`MusplayAudioHandler` 将协调器状态映射为 `mediaItem` / `queue` / `playbackState`，转发系统回调。
- Android 配置：Manifest 添加 `INTERNET`、`WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK` 权限、`AudioService` 服务与 `MediaButtonReceiver`；`MainActivity` 继承 `AudioServiceActivity`。
- 入口初始化：`main()` 中初始化 `JustAudioMediaKit`、`audio_session`、`ProviderContainer` 与 `AudioService.init`；桌面引擎初始化失败时通过 `engineInitErrorProvider` 提示而不崩溃。
- 视频详情页：音频流单选（RadioGroup）、推荐标记、`立即播放` 与 `加入队列` 按钮、刷新与加载状态。
- 播放器 UI：由 designer 更新 `docs/design.md` 第 8 章与设计 tokens，实现播放栏（桌面底部 / 移动端紧凑条）、全屏播放页、队列面板与播放控件（进度、缓冲、音量、倍速、循环、随机、错误重试）。
- 随应用分发 libmpv：`linux/libmpv.cmake` 在构建时下载并校验 LGPL-3.0-or-later 的 `libmpv-r29`（x86_64 / aarch64），安装到 `bundle/lib/libmpv.so.2`；`findBundledLibmpv()` 在运行时优先加载随包库；`third_party/libmpv/` 保存许可证与源码说明并注册到 `LicenseRegistry`。Windows 由 `media_kit_libs_windows_audio` 随构建打包 `libmpv-2.dll`。
- 文档：更新 `README.md`、`AGENTS.md`、`docs/architecture.md`、`docs/licenses.md`、`docs/progress.md`。

### 验证记录

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test` | 53 个测试全部通过：播放协调器 13 项（候选地址 / 刷新重试 / 运行时错误恢复 / 队列与循环随机 / 音量倍速 / 断点恢复 / 引擎初始化失败）、AudioHandler 映射 1 项、视频详情播放操作 1 项、播放器 UI 3 项（桌面播放栏 / 全屏页 / 队列面板、移动端紧凑条、错误重试）、随包 libmpv 路径查找 2 项，以及阶段 1/2 原有测试 |
| `flutter build linux --debug` | 成功：`build/linux/x64/debug/bundle/musplay`；bundle 内已包含 `lib/libmpv.so.2`（libmpv-r29，SHA-256 校验通过），运行不依赖系统 libmpv（已安装 `libsecret-devel` 用于编译） |
| `flutter build apk --debug` | 成功：`build/app/outputs/flutter-apk/app-debug.apk`（含 audio_service 权限、Service、Receiver 与 `AudioServiceActivity`；使用 `FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com` 覆盖 TUNA 镜像缺失的引擎产物） |

### 待实测确认（真实设备 / 桌面环境）

- Linux：libmpv 已随应用打包（`bundle/lib/libmpv.so.2`，LGPL-3.0-or-later），运行时无需安装 `mpv-libs`；验证在只提供桌面环境的系统上的播放，以及 MPRIS 在 KDE Plasma（Wayland）与 X11 下的播放 / 暂停 / 切歌 / 进度表现（`audio_service_mpris` 已知不支持相对 Seek、Volume、Shuffle）。
- Windows：在 Windows 主机验证构建、`media_kit_libs_windows_audio` 下载 libmpv、`audio_service_win` 的 SMTC 行为。
- Android 真机：后台播放保活、通知栏 / 锁屏控制、耳机按键、来电中断与音频焦点恢复。
- 真实网络环境下的音频流播放、候选地址切换、120 分钟地址过期后的 seek 恢复、Hi-Res / 杜比音轨权限。
