# 开发进度

> 本文按时间记录各阶段实施过程；早期阶段的页面、导航与功能可能已在后续更新中调整，当前实现以 `README.md`、`docs/architecture.md` 与 `docs/design.md` 为准。

### v1.0.4（2026-12-20）

- 版本号更新为 `1.0.4+10`，`AppConstants.appVersion` 为 `1.0.4`，Windows 安装脚本、Runner 回退版本、设计文档与 README 示例同步；发布标签 `v1.0.4`。
- 视频评论区滚动接近底部时自动加载下一页评论，首屏内容不足时同样自动续载；页脚改为自动加载提示，失败时保留重试入口。
- 评论区滚动超过阈值后显示“回到第一条”悬浮按钮，一键平滑回到第一条评论。
- 修复断网环境下音频播放问题，收藏夹列表支持自动加载更多内容。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（140 个测试）。

### v1.0.3（2026-12-20）

- 版本号更新为 `1.0.3+9`，`AppConstants.appVersion` 为 `1.0.3`，Windows 安装脚本、Runner 回退版本、设计文档与 README 示例同步；发布标签 `v1.0.3`。
- 收藏夹缩略图本地缓存接入在线加载流程：获取收藏夹与歌曲列表时优先回填本地缓存路径，后台缩略图下载完成后自动刷新页面状态，并使用目标尺寸解码降低图片内存占用。
- 收藏夹列表新增批量操作模式：支持多选 / 全选 / 取消全选、批量移出收藏夹；移出单曲或批量移出时自动清除对应本地音频、缩略图、缓存任务与 `favorites.json` 引用，并处理仍在进行的缓存与封面下载任务。
- 移除收藏夹操作区多余的说明文案，保留“播放全部”与“批量操作”入口。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（136 个测试）。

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
  - 队列项只保存视频引用与音质偏好，播放时解析音频流；候选地址逐个尝试 → 强制刷新 playurl 重试 → 退避等待自动重试（默认最多 3 次）→ 连续失败自动跳过（最多 3 次）→ 错误态提示。
  - 运行时错误自动刷新音频流并从原位置恢复（默认最多 3 次，带退避等待）；加载超时与错误流可中断挂起的底层加载；加载代数防止自动切歌竞态。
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

## 阶段 4：音乐管理（已完成）

完成日期：2026-12-18

### 已完成内容

- 用户内容 API：收藏夹列表 / 分页内容、加入收藏夹、Bilibili 观看历史游标分页、UP 主空间投稿（WBI 签名，`UserContentApi` / `UserContentRepository`）；`BilibiliApiClient` 新增表单 POST 支持并自动附带 Cookie 与 `bili_jct` CSRF。
- 本地曲库：`StoredTrack` / `LocalPlaylist` / `RecentPlay` 模型、`LibraryStore`（SharedPreferences JSON，测试未注入时回退内存）、`LocalLibraryRepository`、`LocalLibraryController`（歌单 CRUD、曲目增删、本地收藏、最近播放记录去重与清空、本地音乐管理）。
- 下载管理：`DownloadTask` 模型、`DownloadController`（任务队列、Dio 流式下载、`Range` 断点续传、进度节流更新、暂停 / 继续 / 重试 / 删除、完成后登记本地音乐）；下载目录使用 `path_provider` 的应用支持目录。
- 本地音频播放：`PlaybackItem` 支持 `localPath` / JSON 快照转换，`resolvePlaybackStream` 对本地文件直接返回 `AudioStream.local`；播放协调器通过 `onTrackStarted` 记录最近播放。
- 本地导入：`file_selector` 选择音频文件并复制到应用私有目录，加入本地音乐。
- 页面：收藏夹页（Bilibili 收藏夹，只展示设置中开启的收藏夹，支持一键用整个收藏夹覆盖播放队列）、历史页（本地最近播放 + Bilibili 历史）、下载页（任务管理 + 本地音乐 + 导入）、UP 主空间投稿页（视频详情点击 UP 主进入）；视频详情页新增加入收藏夹 / 下载所选音频流；统一 `LibraryActions` 处理播放、入队与解析。
- 主题与首页：更新阶段进度与首页说明；设置页新增桌面设置分组。
- 文档：更新 `README.md`、`AGENTS.md`、`docs/architecture.md`、`docs/licenses.md`、`docs/progress.md`。

### 验证记录

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test` | 全部通过（新增收藏 / 收藏夹 / 历史 API 解析与请求参数、本地曲库持久化、下载命名、下载任务文件写入与本地登记、本地歌单 / 收藏夹 / 下载页面测试） |
| 新增测试文件 | `test/data/services/user_content_api_test.dart`、`test/features/playlist/local_library_controller_test.dart`、`test/features/download/download_naming_test.dart`、`test/features/download/download_controller_test.dart`、`test/features/library/library_pages_test.dart` |

## 阶段 5：平台适配（已完成）

完成日期：2026-12-18

### 已完成内容

- 桌面集成：`platform/desktop/desktop_integration.dart`（窗口尺寸 / 位置记忆、系统托盘菜单、关闭到托盘）；仅在 Linux / Windows `main()` 中初始化，测试与移动端不触发。
- 快捷键：`CallbackShortcuts` 绑定 `Ctrl+Space`、`Ctrl+←/→`。
- 设置项：关闭到托盘开关，持久化到 SharedPreferences。
- 品牌资源：`assets/icons/app_icon.png`、`app_icon_512.png`、`tray_icon.png`，更新 Windows `app_icon.ico` 与 Android 启动图标；新增 Android 通知图标矢量 `drawable/ic_stat_music.xml`。
- Android 适配：Manifest 增加 `POST_NOTIFICATIONS`、`allowBackup=false`、`enableOnBackInvokedCallback=true`；`MainActivity` 请求通知权限；`android/app/build.gradle.kts` 支持 `android/key.properties` release 签名配置（缺省回退 debug 签名）；`AudioServiceConfig` 指定通知图标。
- 依赖审计：新增 `path_provider`、`file_selector`、`window_manager`、`tray_manager`（均与 MIT 兼容，详见 `docs/licenses.md`）。

### 验证记录

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test` | 全部通过 |
| `flutter build linux --debug` | 成功：`build/linux/x64/debug/bundle/musplay`，bundle 含 `lib/libmpv.so.2` 与 `lib/libcnativeapi.so` |
| `FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com flutter build apk --debug` | 成功：`build/app/outputs/flutter-apk/app-debug.apk`（含 Android 适配与 release 签名配置） |

未在本机验证：Windows 构建（需 Windows 主机）、真机托盘的桌面环境交互、Android 真机通知权限与后台播放。

## 阶段 6：打包与发布（已完成）

完成日期：2026-12-18

### 已完成内容

- Linux 打包：
  - `packaging/linux/nfpm.yaml`：DEB / RPM 共用配置（`/opt/musplay`、`/usr/bin/musplay` 启动脚本、desktop 文件、512px 图标、MIT 与 libmpv 许可证）。
  - `packaging/linux/build_appimage.sh`：按架构下载 appimagetool 1.9.1 并生成 AppImage，`AppRun` 设置库路径。
- Windows 打包：`windows/libmpv.cmake` 按架构下载并校验 LGPL `libmpv-r29`（x86_64 / arm64），替换旧版 x64 DLL；`packaging/windows/musplay.iss` Inno Setup 安装包脚本，支持 amd64 / arm64；CI 同时生成便携 zip。
- Android 打包：CI 从 `GPG_PRIVATE_KEY` 确定性派生 `android/release.p12` 与 `android/key.properties`，`flutter build apk --release` 生成签名 APK。
- 签名与校验（只配置一个 Secret `GPG_PRIVATE_KEY`）：
  - DEB：`debsigs` 签名，`scripts/verify-deb-signature.sh` 按 `_gpgorigin` 校验。
  - RPM：`rpmsign` 签名，`scripts/verify-signatures.sh` 导入发布公钥校验。
  - Android APK：`scripts/derive-android-keystore.sh` 从同一 GPG 私钥确定性派生 RSA PKCS#12 签名密钥（复用 GPG RSA 私钥并固定自签证书；`android/key.properties` + `release.p12`），无需额外 Keystore Secrets。
  - `scripts/gen-signing-key.sh` 生成无口令发布密钥；CI 从私钥自动推导 key ID。
  - Release 作业汇总全部产物生成 `SHA256SUMS`（含 `musplay-signing-key.asc`），并生成 GPG 分离签名 `SHA256SUMS.asc`。
- GitHub Actions：`.github/workflows/release.yml` 支持 `v*` 标签触发与 `workflow_dispatch` 手动触发；矩阵覆盖 Linux amd64（`ubuntu-latest`）/ arm64（`ubuntu-24.04-arm`）、Windows amd64（`windows-latest`）/ arm64（`windows-11-arm`）、Android APK；验证、打包、签名后发布 GitHub Release。
- 版本号更新为 `0.6.0+6`，`AppConstants.appVersion` 为 `0.6.0`；更新 `README.md` 发版说明与 Secrets 列表。

### 验证记录

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test` | 全部通过（61 个测试） |
| `flutter build linux --release` | 成功：`build/linux/x64/release/bundle/musplay`（含 `lib/libmpv.so.2`） |
| `FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com flutter build apk --release` | 成功：`build/app/outputs/flutter-apk/app-release.apk` |
| `nfpm package --packager deb/rpm`（本地替换配置测试） | 成功生成测试 DEB / RPM 包 |
| `packaging/linux/build_appimage.sh`（本地测试） | 成功生成 `musplay-0.6.0-linux-amd64.AppImage` |
| `.github/workflows/release.yml` YAML 解析 | 通过（`yaml.safe_load`） |

未在本机验证：GitHub Actions 远端执行（Linux arm64 / Windows amd64·arm64 构建环境、Inno Setup 安装、GPG 签名与 Release 发布需在推送到 GitHub 后确认）；本地 Fedora 环境缺少 `rpmsign`，deb/rpm 签名与校验步骤需在 CI 的 Ubuntu 环境验证；本地已验证 GPG 私钥派生 Android 签名密钥后可成功构建并签名 release APK（apksigner 校验通过）。


## 后续更新：收藏夹离线缓存与下载功能移除（2026-12-19）

- 移除下载入口与下载页：删除 `AppDestination.downloads`、`DownloadsPage`、视频详情页下载按钮及 `file_selector` 本地导入依赖。
- 收藏夹离线缓存：新增 `CacheTask` / `CacheController`（`features/cache`）与缓存目录 `audio_cache`；收藏夹歌曲右侧提供缓存按钮，支持进度、暂停 / 继续、失败重试与已缓存离线播放；设置页新增「清理所有缓存」按钮（二次确认）。
- 收藏夹离线列表：`FavoritesCacheRepository` 持久化收藏夹与各收藏夹已加载歌曲快照；`FavoritesController` 联网成功后写入快照，断网时回退展示并标记离线提示；`AuthRepository` 缓存用户资料，断网时恢复本地登录态；`LibraryActions` 播放 / 入队时优先使用已缓存本地文件。
- 登录页在该次调整中未改动；后续版本已将界面收敛为仅支持扫码登录（数据层保留密码 / 短信接口）。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（新增缓存控制器 / 命名、收藏夹离线快照与离线播放、设置页清理缓存、认证离线回退测试）。

### 收藏夹 JSON 存储与自动缓存调整（2026-12-19）

- 移除 SQLite 方案，收藏夹元数据改为统一数据目录下的 `favorites.json`，JSON 只记录缩略图与音频文件的相对路径引用。
- 每个收藏夹使用独立文件夹 `favorites/<收藏夹ID>/` 存放 `cover_*`、`thumb_*` 与 `audio_*` 文件；非收藏夹播放缓存使用 `favorites/_played/`。
- 播放曲目开始时（`onTrackStarted` → `CacheController.autoCachePlayed`）自动下载音频到所属收藏夹目录，播完前落盘，并将 `audio_file` / `audio_refs` 写回 JSON；手动缓存按钮继续保留。
- 设置页「清理所有缓存」只清除 `audio_*` 离线音频与任务记录，保留 `favorites.json` 与缩略图；README 增加统一应用数据目录与文件夹说明。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（91 个测试）。

### 桌面端全局快捷键（2026-12-19）

- 新增依赖 `hotkey_manager ^0.4.1`（MIT，基于已存在的 `nativeapi` 0.6.3）：Windows `RegisterHotKey`；Linux X11 `XGrabKey`；Linux Wayland 通过 `org.freedesktop.portal.GlobalShortcuts`（KDE Plasma / GNOME 48+ / Hyprland 等支持，Portal 不可用时给出明确中文提示）。
- 动作限定为播放 / 暂停、上一首、下一首三项，初始均未设置；设置页「桌面」分组新增「全局快捷键」卡片与录制弹窗，支持分别设置 / 更改 / 清除、记录物理键 + Ctrl/Alt/Shift/Super、拒绝无修饰键普通键与重复组合键、注册失败保留原绑定并展示原因；F1–F24 与媒体键可单独绑定。
- 新增 `lib/platform/desktop/global_hotkey.dart`（动作与组合键模型）、`global_hotkey_registrar.dart`（注册与错误映射）、`lib/features/settings/application/global_hotkeys_controller.dart`（状态 / 持久化 / 启动注册）、`lib/features/settings/presentation/global_hotkey_section.dart`（设置卡片与录制弹窗）；`SettingsStore` 新增 `settings.global_hotkeys` JSON 读写；`main()` 在 Linux / Windows 启动时注册已保存配置。
- Linux 打包：DEB / RPM 新增隐藏别名 `/usr/share/applications/com.zhuyuqinlan.musplay.desktop`（`NoDisplay=true`）以满足 xdg-desktop-portal 1.21+ 的应用身份校验；AppImage 内桌面入口使用同名反向域文件名。
- Linux 兼容性：X11 会话覆盖所有桌面；Wayland 会话依赖桌面提供 GlobalShortcuts Portal。构建与真机验证：在 KDE Plasma Wayland（xdg-desktop-portal 1.22.2 / xdg-desktop-portal-kde 6.8.4）上，
  - 未安装应用身份 desktop 文件时，实际返回 `Could not register app ID: App info not found for 'com.zhuyuqinlan.musplay'`，映射为中文身份缺失提示；
  - 安装 `com.zhuyuqinlan.musplay.desktop` 后，注册请求进入 KDE 桌面确认对话框并在进程退出时自动清理（未自动点击系统对话框完成最终按键确认）；
  - 显式 `GDK_BACKEND=x11` 下 X11 `XGrabKey` 注册与注销成功。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（103 个测试，新增全局快捷键模型 / 注册器错误映射、控制器持久化与启动注册、设置页录制 / 清除 / 非法按键 / 注册失败 / 重复组合键 widget 测试）；`flutter build linux --debug` 成功。未在本机验证：Windows `RegisterHotKey` 实际触发（需 Windows 主机）、KDE / GNOME 桌面确认对话框点击确认后的真实按键触发（需本机交互点击一次）。

### 导航与搜索候选词调整（2026-12-19）

- 移除首页 Tab 与 `HomePage`：`AppDestination` 仅保留搜索 / 收藏夹 / 历史 / 设置（`history` 改为 `primary`，移动端底栏保持 4 个入口）；路由初始位置改为 `/search`，桌面侧边栏默认选中搜索；登录页 / UP 主空间页无栈回退统一回 `/search`。
- 搜索候选词：新增 `SearchSuggestion` 模型（解析官网 `result.tag[].name` 高亮片段）、`VideoApi.fetchSearchSuggestions` / `VideoRepository.searchSuggestions`（`https://s.search.bilibili.com/main/suggest`，`main_ver=v1`）、`SearchSuggestionController`（250ms 防抖、丢弃过期响应、失败静默隐藏）。
- 搜索页新增官网同款候选词浮层：匹配片段 `primary` 高亮、`surfaceContainerLowest` 1px 描边无阴影、点击候选词直接搜索、↑/↓ 键盘选择 + Enter 搜索、Esc / 失焦 / 提交 / 清空收起；搜索提交与候选词请求互不阻塞。
- 同步更新 `docs/architecture.md`、`docs/design.md`、`README.md` 与 `test/widget_test.dart`。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（109 个测试，新增候选词模型 / 接口 / 交互测试）。

### 评论区表情渲染与样式美化（2026-12-19）

- `data/models/video_comment.dart`：新增 `CommentEmote`，解析 `/x/v2/reply` 返回的 `content.emote` 映射（含楼中楼），规范化表情 URL 为 HTTPS。
- 新增 `features/player/domain/comment_message.dart`：`parseCommentMessage` 按可用表情代码切分正文（较长代码优先），未知 `[xxx]` 保持文本，Unicode Emoji 原样保留。
- 新增 `widgets/comment_message_text.dart`：`CommentMessageText` 将 B 站自定义表情渲染为行内 20px 图片（带加载占位、失败回退 `[表情名]` 与无障碍标签），正文使用 Emoji 字体回退列表（Noto Color Emoji / Segoe UI Emoji / Apple Color Emoji）。
- 评论面板按 B 站样式重做：标题「评论」+「共 N 条」+「仅浏览」胶囊；40px 圆形头像、主色昵称、相对时间、右侧点赞 / 回复数；楼中楼预览使用 `surfaceContainerHigh` 圆角卡片与 22px 小头像；评论间缩进分割线；底部 `TextButton.icon` 加载更多 / 重试。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（新增表情解析 / 正文切分 / 表情图片渲染测试）。

### 修复 KDE 全局快捷键条目与托盘恢复黑屏（2026-12-19）

- 全局快捷键注册改为直接使用 `nativeapi`（移除 `hotkey_manager`，新增直接依赖 `nativeapi ^0.6.3`、`uni_platform ^0.1.3`、`dbus ^0.7.15`）：以动作 ID（`musplay.global_hotkey.<action>`）作为 Portal 稳定注册键、中文动作名称（播放 / 暂停、上一首、下一首）作为描述。原 `hotkey_manager` 用组合键充当注册键并把描述硬编码为 `Hotkey ⌃+⌥+←`，导致 KDE 系统快捷键设置显示临时名称，且每次更换组合键都会累积一条失效条目；现在修改组合键复用同一动作并刷新绑定，新组合键失败时回滚旧组合键。
- 启动时在所有已保存快捷键重新注册完成后，调用 KDE `org.kde.kglobalaccel.Component.cleanUp` 清理不再激活的历史动作（包括旧版本遗留的 `hotkey_manager:*` 条目），保留当前生效动作。
- Linux runner 增加 GTK 顶层窗口 `map-event` 处理：窗口从托盘隐藏后重新显示时，强制 Flutter 视图叶子控件重新分配尺寸，使 `FlViewRendererSubsurface` 在新 `wl_surface` 上重建子表面，修复 Flutter 3.50 Wayland 下隐藏 / 重新显示后画面全黑、必须手动调整窗口大小才恢复的问题（参考 flutter/flutter#197519）。
- 新增 `test/platform/desktop/global_hotkey_registrar_test.dart` 覆盖稳定注册键、动作描述、原生键码加速器与错误映射。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（122 个测试）；`flutter build linux --debug` 成功。

### v1.0.0 正式版（2026-12-19）

- 版本号更新为 `1.0.0+7`，`AppConstants.appVersion` 为 `1.0.0`；打包脚本与 README 示例版本同步；发布标签 `v1.0.0`。
- 界面收敛为仅扫码登录（桌面弹窗 / 移动端 `/login` 页）。
- 收藏夹离线缓存改为统一应用数据目录下的 `favorites.json` 与按收藏夹分目录的缩略图 / 音频文件；播放收藏夹歌曲自动缓存，设置页可清理全部离线音频与任务记录。
- 新增播放队列本地持久化（`SharedPreferencesPlaybackQueueStore`，重启恢复队列、当前曲目与随机 / 循环模式且不自动播放）；搜索候选词支持 Tab / Shift+Tab 切换；视频评论区支持内联自定义表情渲染。
- 桌面全局快捷键改为直接使用 `nativeapi`，以动作 ID 作为稳定注册键并清理 KDE 历史动作；修复 Linux Wayland 下从托盘恢复窗口黑屏。

### v1.0.1（2026-12-19）

- 版本号更新为 `1.0.1+8`，`AppConstants.appVersion` 为 `1.0.1`，Windows 安装脚本与 README 示例同步；发布标签 `v1.0.1`。
- 播放器统一使用接口返回的最佳音质（移除音质选择器与 `setPreferredStream`）；协调器重构失败处理（首次失败立即刷新一次，随后退避重试，连续失败 3 次或单曲队列直接进入错误态）；修复随机模式下 `addToQueue(playNext: true)` / `removeAt` 的队列顺序维护。
- `LibraryActions` 支持总览详情 bundle 直接播放 / 入队 / 下一首播放与本地缓存优先；收藏夹页点击歌曲即以当前已加载列表为队列从该曲目播放，「播放全部」从第一首播放整个收藏夹；历史页最近播放支持「播放全部」「清空记录」与下一首播放。
- 视频详情页改为默认最佳音质直接播放，底部展示只读评论区；详情页 / 空间页 / 登录页以根路由全屏展示。
- `MusplayAudioHandler` 仅在媒体项、队列或播放状态实质变化时发布更新，系统控件精简为上一首 / 播放暂停 / 下一首；封面优先使用本地缓存并附带请求头，Android 通知使用 `#6E56CF`、封面下采样 512px、暂停时保持前台服务与媒体通知。
- `android/app/build.gradle.kts` 在配置 release 签名时让 debug 构建复用同一签名；移除已废弃的音质选择测试。
- 验证：`flutter analyze` 无问题；`flutter test` 全部通过（127 个测试）。
