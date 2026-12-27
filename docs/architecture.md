# 架构设计

本文档记录 Musplay 的分层架构与关键技术决策，随各阶段实施持续更新。

## 设计原则

1. UI、业务逻辑与数据访问分离，Widget 中不直接编写业务逻辑。
2. Bilibili API 统一封装在 `data/services` 与 `core/network`，接口模型放在 `data/models`。
3. 音频播放引擎抽象为统一接口，桌面端与 Android 可分别实现。
4. 平台相关能力通过独立 Adapter 暴露，业务层不直接依赖平台插件。
5. 状态使用 Riverpod 管理，按功能就近放置于 `features/<name>/application`。
6. 最小修改、避免过度抽象；仅在出现真实需求时引入抽象层。
7. 不引入后端服务，保持纯客户端架构。
8. 不绕过 Bilibili 的登录、会员权限与访问控制；接口不可用时明确提示原因。

## 分层

```text
features (UI + 页面状态)
        │ 读取/调用
        ▼
data/repositories (业务数据编排，缓存与错误转换)
        │ 调用
        ▼
data/services (Bilibili API、播放引擎、缓存、存储服务)
        │ 依赖
        ▼
core (网络、存储、常量、工具)  +  platform (平台 Adapter)
```

### app/

- `app/app.dart`：应用根组件，注入主题、路由与本地化。
- `app/router.dart`：GoRouter 配置，使用 `StatefulShellRoute.indexedStack` 保留各 Tab 状态。
- `app/navigation/app_destination.dart`：导航目标单一来源（标签、路由、图标、选中图标、摘要与 `primary` 标记）。
- `app/layout/app_shell.dart`：响应式外壳。
  - 宽度 ≥ 840：侧边栏 + 内容区 + 底部播放栏（桌面端）。
  - 宽度 < 840：内容区 + 底部 `NavigationBar`（移动端）。
- `app/theme/app_theme.dart`：浅色 / 深色 Material 3 主题，种子色 `#6E56CF`。

### core/

- `core/constants`：应用常量。
- `core/storage`：本地存储封装。`SettingsStore` 封装 `SharedPreferences` 中主题模式、关闭到托盘、隐藏收藏夹与全局快捷键等设置项；`LibraryStore` 保存缓存任务元数据；主题模式状态由 `features/settings/application/theme_mode_controller.dart` 管理。
- `core/utils`：响应式断点、`video_reference`（BV / AV / 链接解析）、`error_message`、`rsa_public_key`、`bundled_libmpv`。
- `core/widgets`：通用组件（`PageScaffold`、加载 / 空 / 错误状态视图等）。
- `core/network`：阶段 2 引入，封装 Dio 实例、Cookie、WBI 签名、统一响应与错误。

### data/

- `models/`：Bilibili API 响应与业务实体的不可变 Dart 模型（阶段 2 起）。
- `services/`：API Service 按领域拆分：登录、用户、视频、音频流、收藏夹、历史、搜索等。
- `repositories/`：组合 service 与本地存储，向功能层提供稳定接口。

### features/

每个功能模块包含：

```text
features/<feature>/
├── application/    # Riverpod Provider / Notifier
├── domain/         # 必要的领域模型或接口（按需）
└── presentation/   # 页面与组件
```

阶段 1 已建立全部模块目录与路由；应用启动默认进入搜索页，不再提供首页 Tab；各功能页均展示明确的空态、错误态或占位说明，不包含虚假功能或无效按钮。

### platform/

- `platform/desktop/desktop_integration.dart`：窗口尺寸 / 位置记忆、系统托盘、关闭到托盘（仅 Linux / Windows 初始化）。
- `platform/desktop/global_hotkey.dart` / `global_hotkey_registrar.dart`：桌面全局快捷键模型与注册器（`nativeapi` 的 Windows `RegisterHotKey` / Linux X11 `XGrabKey` / Wayland `GlobalShortcuts` Portal，`dbus` 清理 KDE 历史动作）。
- `platform/captcha_browser_solver.dart` / `external_url_launcher.dart`：验证码浏览器求解与外部链接打开的基础设施（数据层接口保留；当前界面仅开放扫码登录）。
- 业务层不直接 import 平台插件；桌面集成在 `main()` 中按平台条件初始化，移动端通过 `audio_service` / `audio_session` 处理后台播放与音频焦点。

## 状态管理约定

- 使用 `flutter_riverpod` 3.x，优先 `NotifierProvider` / `AsyncNotifierProvider`。
- 页面级状态放在对应 `features/<name>/application`。
- 全局服务通过 Provider 注入，测试中可 override（例如 `sharedPreferencesProvider`）。
- 副作用（网络、存储、播放）由 Notifier 或 Repository 发起，Widget 只监听状态并发送意图。

## 路由与导航

- 使用 GoRouter 的 `StatefulShellRoute.indexedStack`，每个导航目标对应一个 branch。
- 导航目标统一定义在 `AppDestination` 枚举中，桌面侧边栏与移动端底部导航共用同一份数据。
- 应用启动默认进入搜索页；桌面侧边栏与移动端底部导航均显示 4 个目标（搜索、收藏夹、历史、设置），不再提供首页 Tab。

## 阶段 2 网络与数据层实现（已落地）

### 网络层（`core/network`）

- `BilibiliApiClient`：统一处理 Cookie 附加、`Set-Cookie` 写回、WBI 签名、业务 `code` 校验与异常映射。网络层不依赖 Riverpod，也不直接修改登录状态。
- `CookieStore`：Cookie 记录 `name / value / domain / hostOnly / expiresAt`，按请求 host 匹配；解析 `Set-Cookie` 的 `Domain`、`Path`、`Max-Age`、`Expires`，处理删除与过期；通过 `SecureKeyValueStore` 持久化。
- `SecureKeyValueStore`：生产实现使用 `flutter_secure_storage`（Android Keystore / Windows 凭据管理器 / Linux libsecret）；读写失败时 `CookieStore` 降级为内存 Cookie 并标记 `persistenceAvailable = false`，不会导致启动崩溃。测试使用 `MemoryKeyValueStore`。
- `WbiSigner`：纯函数实现 `mixin_key` 与 `w_rid` 计算，带文档验证向量单元测试。`BilibiliApiClient` 从 `nav` 的 `data.wbi_img` 获取并缓存密钥（未登录时 `nav` 返回 `-101`，但仍读取 `data`）；遇到 `-352` 清空缓存并重签重试一次。
- 搜索前调用 `x/frontend/finger/spi` 获取 `buvid3` / `buvid4` 写入 Cookie；未登录状态也可使用。
- 错误映射：`-101` → `BilibiliAuthException`；`-352` / `-412` / `-799` / `-509` → 风控异常；`-403` / `-689` → 权限异常；`-404` 及稿件不可见类 → 不存在异常；其余 → 通用 API 异常。`qrcode/poll` 的业务状态位于 `data.code`，由 `AuthApi` 独立解析，不经过通用错误映射。

### 数据层（`data/`）

- `AuthApi` / `AuthRepository`：二维码申请与轮询、`nav` 登录态恢复、`refresh_token` 与 Cookie 安全存储、退出登录；`nav` 的 `-101` 在仓库内部转为 `AuthExpired`，不向外抛出。
- `VideoApi` / `VideoRepository`：搜索（WBI + `buvid3`）、搜索候选词（`s.search.bilibili.com/main/suggest`，`main_ver=v1`，解析 `result.tag[].name` 高亮片段）、视频详情（`wbi/view`，失败时回退 `/x/web-interface/view`）、BV/AV 解析。
- `PlayUrlApi` / `AudioStreamRepository`：`player/wbi/playurl`（`fnval=4048`、`platform=pc`）解析 DASH 音频流，合并 `dash.audio`、`dash.dolby.audio`、`dash.flac.audio`，按音质优先级排序（30251 → 30250 → 30280 → 30232 → 30216，同 id 取高带宽）；流对象携带 `Referer` / `User-Agent` 请求头与候选地址（主地址 + backupUrl）；按 `(bvid, cid)` 内存缓存 110 分钟，支持 `forceRefresh`。
- 阶段 2 不定义播放引擎接口或 `PlaybackController`；`PlayUrlResult` / `AudioStream` 作为阶段 3 播放引擎的纯数据输入。

### 功能层（`features/`）

- `AuthController`（`AsyncNotifier<AuthState>`）：`AuthUnknown` / `AuthLoggedOut` / `AuthLoggedIn` / `AuthExpired` 密封状态。
- `QrLoginController`（`Notifier` + autoDispose）：申请二维码、每 2 秒轮询、180 秒超时、扫码确认中间态、失败/过期/成功状态；页面销毁时取消轮询；登录成功后调用 `AuthController.refresh()`。
- `SearchController`：搜索、分页加载与错误处理，不依赖登录态。
- `SearchSuggestionController`：搜索框输入防抖 250ms 请求官网候选词接口，按输入代次丢弃过期响应，请求失败静默隐藏。
- `videoDetailProvider`：按路由标识与分 P 获取视频详情及音频流。

## 播放器架构（阶段 3 已实现）

### 引擎选型

| 平台 | 播放后端 | 系统媒体控制 |
| --- | --- | --- |
| Android | `just_audio`（ExoPlayer） | `audio_service`（MediaSessionService、通知栏、锁屏、耳机按键）+ `audio_session` |
| Linux | `just_audio` + `just_audio_media_kit`（media_kit / 随应用分发的 LGPL libmpv） | `audio_service` + `audio_service_mpris`（D-Bus MPRIS 2.0，Wayland / X11 通用） |
| Windows | `just_audio` + `just_audio_media_kit`（media_kit / libmpv） | `audio_service` + `audio_service_win`（WinRT SMTC） |

- 不使用 just_audio 的播放列表 / 引擎层 shuffle / gapless；每次只加载单个音频源，队列、循环、随机全部由 `PlaybackCoordinator` 控制，规避桌面后端差异。
- 播放队列通过 `PlaybackQueueStore`（`SharedPreferencesPlaybackQueueStore`）持久化队列项、当前曲目、随机与循环模式，Android 与桌面端重启后自动恢复上次播放列表（保持空闲，不自动加载 / 播放）。
- 不使用 `StreamAudioSource`（media_kit 后端不支持）；使用 `AudioSource.uri` 并传入 `Referer` / `User-Agent`。
- 桌面 libmpv 由应用自带：Linux 由 `linux/libmpv.cmake` 在构建时下载并校验 LGPL `libmpv-r29`，安装到 `bundle/lib/libmpv.so.2`；Windows 由 `windows/libmpv.cmake` 下载并校验对应架构的 `libmpv-2.dll`（替换 `media_kit_libs_windows_audio` 自带的旧库）。运行时 `findBundledLibmpv()` 定位随包库并传给 `JustAudioMediaKit.ensureInitialized(libmpv: ...)`，不依赖系统安装 mpv / libmpv。
- `main()` 中初始化顺序：注册 libmpv 许可证（`LicenseRegistry`）→ `JustAudioMediaKit.ensureInitialized(linux: true, windows: true, libmpv: findBundledLibmpv())` → 创建 `ProviderContainer` → `AudioSessionConfiguration.music()` → 读取协调器并 `AudioService.init(MusplayAudioHandler)` → `runApp` → 桌面端注册全局快捷键并初始化 `DesktopIntegration`；桌面引擎初始化失败时记录错误并通过 `engineInitErrorProvider` 传入协调器，界面显示可读错误而不崩溃。
- Android `AudioServiceConfig` 指定通知颜色 `#6E56CF`、`androidStopForegroundOnPause: false` 与 512px 封面下采样，暂停时保留前台服务与媒体通知。
- 全部组件运行在主 isolate（audio_service 0.18 默认行为，`audio_service_mpris` 纯 Dart D-Bus 实现要求主 isolate）。

### 分层

- `features/player/domain/audio_engine.dart`：统一引擎接口 `AudioEngine`（`load(url, headers)`、`play`、`pause`、`seek`、`setVolume`、`setSpeed`、`stop`、`dispose` + `state` / `stateStream`）与 `AudioEngineState`。
- `features/player/infrastructure/just_audio_engine.dart`：`JustAudioEngine` 基于 just_audio，订阅 `playbackEventStream`、`positionStream`、`durationStream`、`bufferedPositionStream`、`volumeStream`、`speedStream`、`errorStream`，映射为统一状态；错误同时通过状态流与 `load` 异常暴露。
- `features/player/domain/playback_item.dart`：队列项只保存视频引用（`bvid` / `aid` / `cid`、标题、UP 主、封面、时长）、`coverPath`、`localPath` 与 `favoriteFolderId` 等本地缓存信息，不保存会过期的 URL。
- `features/player/application/playback_coordinator.dart`：纯 Dart 播放协调器（可单测），持有队列、当前曲目、循环 / 随机模式、音量 / 倍速与错误状态：
  - 队列操作（遵循主流播放器语义）：列表播放入口用 `playQueue(items, startIndex)` 以整个列表为上下文；`playItem` 委托为单曲队列；`addToQueue(item, playNext: ...)` 追加去重，`playNext` 插入当前曲目之后（已存在则移动，随机模式下同步调整随机序列）；`removeAt` 支持移除当前曲目并自动切到下一首；`clearQueue`、`playAt`、`next`、`previous`（手动上一首始终切到上一首，不因当前播放超过 3 秒而重启当前曲目；手动上一首 / 下一首在队列首尾回绕，随机模式按随机序列首尾回绕，自动续播仍按循环模式在末尾停止或回绕）。
  - 播放控制：`togglePlayPause`、`play`、`pause`、`stop`、`seek`、`setVolume`、`setSpeed`、`setRepeatMode`、`setShuffle`、`retry`。
  - 失败处理顺序：解析当前最佳音质音频流 → 逐个尝试候选地址（主地址 + backupUrl，单次加载带超时保护）→ 首次失败立即强制刷新 playurl 一次 → 退避等待后自动重试（默认最多 3 次）→ 连续失败自动跳过下一首，连续失败 3 次或队列仅 1 首时进入错误态并保留最近一次错误原因。
  - 运行时错误（如长时间播放后地址过期 / 网络波动）：强制刷新音频流，从原位置按退避策略自动重试（默认最多 3 次）；重试期间保持加载态，避免底层加载挂起导致永久加载。
  - 加载使用递增代数计数丢弃过期加载 / 完成 / 错误事件，避免自动切歌竞态。
  - 断点恢复：`PlaybackPositionStore`（`SharedPreferencesPlaybackPositionStore`）记录每首曲目进度；暂停 / 切换时保存，重新加载时在 5 秒以上且距结尾 5 秒以上时从断点继续。
- `features/player/infrastructure/audio_service_handler.dart`：`MusplayAudioHandler` 把协调器状态映射为 audio_service 的 `mediaItem` / `queue` / `playbackState`，并把系统回调（播放、暂停、seek、上一首 / 下一首、循环、随机、倍速、队列选择）转发给协调器。仅在媒体项、队列或播放状态实质变化时发布更新，播放中进度由系统按 `updatePosition` / `speed` / `updateTime` 外推（仅明显跳变或暂停 seek 时同步）；系统控件只暴露上一首 / 播放暂停 / 下一首，不提供停止；媒体项提供标题 / UP 主、时长与封面（收藏夹曲目优先使用本地缓存封面并允许 audio_service 缓存远程封面；搜索 / 历史等非收藏夹曲目由处理器下载到临时文件供通知与系统媒体控件显示当前音频缩略图，随后自动清理，不保留持久缩略图缓存），供 Android 下拉媒体控制卡片与厂商灵动胶囊读取。
- `features/player/application/player_providers.dart`：`playbackCoordinatorProvider`、`playerStateProvider`（StreamProvider 快照桥接，Riverpod 不保存第二份播放状态）、`resolvePlaybackStream`。
- `features/player/application/video_comments_controller.dart`：当前曲目视频评论分页控制器（`videoCommentsProvider(aid)`，只读加载与加载更多，失败重试）；使用 `/x/v2/reply/main` 游标分页（每页 10 条），空页 / 重复游标保护且不清空已有总数；评论区进入视口附近才触发首次请求。
- `features/player/domain/comment_message.dart`：评论正文解析（`parseCommentMessage`），按 `content.emote` 映射切分自定义表情与文本，保留 Unicode Emoji 与未知方括号文本。
- `features/player/presentation/`：播放栏（桌面底部 / 移动端紧凑条，桌面栏含播放顺序按钮与错误重试，不提供音质切换）、全屏播放详情页（移动端竖向滚动布局 / 桌面端多栏工作台布局，点击播放栏封面/标题以根路由 push 打开）、只读评论区（`DeferredVideoCommentsPanel` 懒加载 + `VideoCommentsPanel` + `CommentMessageText`，渲染 B 站自定义表情图片与 Emoji，头像 / 表情按显示尺寸与设备像素比限制解码尺寸）、队列面板、播放控件与进度条；只监听 `playerStateProvider` 并调用协调器，不在 Widget 中实现业务逻辑。点击侧边导航会收起队列覆盖层。

### 测试策略

- `FakeAudioEngine` 模拟加载失败、候选地址失败、运行时错误、播放完成等事件，覆盖队列顺序、循环 / 随机、失败恢复、断点恢复、音量 / 倍速。
- `MusplayAudioHandler` 测试验证媒体信息、队列、播放状态与系统回调映射。
- 平台插件（真实音频输出、MPRIS、SMTC、Android 前台服务）需在对应平台真机 / 桌面环境验证。

## 存储方案

| 数据 | 方案 | 阶段 |
| --- | --- | --- |
| 主题等轻量设置、播放进度记忆、播放队列 | `shared_preferences` | 阶段 1 / 阶段 3 / v1.0.0（已实现） |
| 音频缓存任务元数据 | SharedPreferences JSON（`core/storage/library_store.dart`） | 阶段 4（已实现） |
| 收藏夹、歌曲列表、缩略图与音频引用 | `<应用支持目录>/favorites.json`（`FavoritesCacheRepository`） | 阶段 4（已实现） |
| 收藏夹缩略图与离线音频文件 | `<应用支持目录>/favorites/<收藏夹ID>/`（`cover_*` / `thumb_*` / `audio_*`） | 阶段 4（已实现） |
| Bilibili 登录 Cookie | `flutter_secure_storage` | 阶段 2（已实现） |
| 窗口尺寸 / 位置、关闭到托盘 | `shared_preferences` | 阶段 5（已实现） |

## 网络与错误处理（阶段 2）

- 统一 Dio 实例：超时、User-Agent、Referer、Cookie 拦截器。
- 统一响应模型：校验 Bilibili `code` 字段，映射为领域异常（未登录 `-101`、风控 `-412`、参数 / 权限错误等）。
- WBI 签名独立封装，缓存 `img_key` / `sub_key`。
- 登录过期统一触发重新登录流程，不静默失败。

## 平台适配要点

- **Linux**：Wayland 优先，不使用仅适用于 X11 的窗口管理方案；系统媒体信息通过 MPRIS 2.0（D-Bus）暴露，KDE Plasma 可直接集成。
- **Windows**：系统托盘、最小化到托盘、关闭窗口后后台播放、全局媒体按键、窗口尺寸记忆。
- **Android**：前台服务 + 标准 MediaSession / MediaStyle 媒体通知（`audio_service`），处理音频焦点与来电中断；锁屏、通知栏下拉媒体卡片与 Quick Settings 媒体控件由系统读取标准元数据 / 播放状态 / 封面生成，因此荣耀灵动胶囊等基于原生媒体中心实现的系统灵动岛可直接显示。暂停时保持前台服务与媒体通知（`androidStopForegroundOnPause: false`），通知颜色为品牌强调色 `#6E56CF`，封面下采样至 512px，避免暂停后卡片消失或后台恢复触发前台服务启动限制；ColorOS 流体云、vivo 原子岛等部分厂商通道仍需系统白名单 / 厂商授权，应用不伪造悬浮窗。

## 阶段 4 音乐管理（已实现）

### 数据与仓库

- `data/models/user_content.dart`：`FavoriteFolder` / `FavoriteVideo` / `FavoriteItemsPage`、`BilibiliHistoryItem` / `BilibiliHistoryPage`。
- `data/models/video_comment.dart`：`VideoComment`（含 `emotes` 内联表情映射与楼中楼预览）、`CommentEmote` 与 `VideoCommentsPage`（游标分页结果），供只读 B 站评论区展示。
- `data/services/video_api.dart`：搜索、视频详情与视频评论（`/x/v2/reply/main` 游标分页，`mode=3`，只读）。
- `data/services/user_content_api.dart`：收藏夹列表（可按视频 `rid` 查询各收藏夹 `fav_state` 归属）与分页内容、加入 / 移出收藏夹（`/x/v3/fav/resource/deal`）、观看历史游标分页、UP 主空间投稿（WBI）；写接口通过 `BilibiliApiClient.postFormRawJson` 自动附带 Cookie 与 `bili_jct` CSRF 参数。
- `data/repositories/user_content_repository.dart`：用户内容仓库，供功能层 provider 注入。
- `data/models/local_library.dart`：`StoredTrack`（本地曲目快照）；只保存视频引用，不保存会过期的 URL，缓存文件通过 `localPath` 直接播放。
- `data/models/cache_task.dart`：`CacheTask` 与 `CacheStatus`。
- `core/storage/app_paths.dart`：统一应用数据目录（`AppStoragePaths`），固定 `favorites.json` 与 `favorites/<收藏夹ID>/` 路径，避免文件散落。
- `core/storage/library_store.dart`：基于 SharedPreferences 的缓存任务列表存储；测试未注入 SharedPreferences 时回退为内存存储（并清理旧版遗留的 `library.recent`）。
- `data/repositories/local_library_repository.dart`：缓存任务的编解码与持久化。
- `data/repositories/favorites_cache_repository.dart`：用 `favorites.json` 保存收藏夹与已加载歌曲列表，缩略图 / 音频文件按收藏夹分目录存放，JSON 只记录相对路径引用；缺失缩略图后台并发下载；断网回退展示。
- `features/cache/application/cache_controller.dart`：缓存任务队列与状态机，支持播放收藏夹来源曲目时自动缓存（`onTrackStarted` → `autoCachePlayed`，仅 `favoriteFolderId` 非空时写入所属收藏夹目录，播完前落盘；搜索 / 历史 / 空间等非收藏夹曲目不缓存）、手动缓存、断点续传（`Range` / `206`）、暂停 / 继续、失败重试、删除任务、清理全部音频缓存与按 bvid / aid 查找已缓存本地曲目（`cachedTrackFor` 单曲匹配、`cachedTracksForVideo` 返回按分 P 序号与 cid 排序的全部已缓存分 P）。
- `features/library/application/library_actions.dart` / `library_actions_controller.dart`：将视频条目解析为可播放项 / 本地快照，统一处理播放、下一首播放、加入队列、加入收藏夹、收藏夹列表播放与缓存指定视频；播放时优先使用已缓存本地文件。多 P 收藏夹视频在分 P 数未知（旧缓存无 `pageCount`）或部分缓存时先解析详情展开全部分 P 并从第一个 P（或指定 cid）开始播放（已缓存分 P 走本地文件，避免只播单个缓存分 P 或误命中 `audioPath` 指向的后序分 P）；仅在快照明确 `pageCount == 1` 时走纯本地单曲捷径；断网且全部分 P 已缓存时（`_fullyCachedLocalItems`）离线展开整组分 P 播放。视频详情页、收藏夹、历史、空间与搜索的播放入口均经由 `LibraryActions`。
- 登录态与收藏夹离线：`AuthRepository` 在成功校验后缓存用户资料，断网时回退为本地登录态；`FavoritesController` 联网成功时写入 `favorites.json`，断网时回退展示列表、缩略图引用与已缓存音频。
- 登录仅支持扫码：桌面端弹出扫码登录弹窗，移动端进入扫码登录页（`/login`）；密码 / 短信登录控制器已移除（数据层接口保留）；不实现第三方 SSO 登录。

### 功能页面

- 收藏夹页：Bilibili 收藏夹（需登录、文件夹切换、分页加载，只展示设置中开启的收藏夹）；播放歌曲时自动缓存音频到对应收藏夹文件夹（缩略图同样仅随收藏夹持久缓存；搜索、历史、空间等非收藏夹视频不缓存音频，仅供系统媒体控件显示的当前封面使用临时文件并自动清理），每首歌右侧保留缓存按钮（进度 / 重试 / 已缓存状态），支持点击歌曲以当前列表为队列从该曲目开始播放（多 P 视频展开全部分 P 并从第一个 P 开始）、「播放全部」加载完整收藏夹播放（多 P 逐首展开）、立即播放、下一首播放、加入队列与二次确认后「移出收藏夹」（同步更新列表、收藏夹数量与本地快照）；收藏夹、歌曲列表与文件引用本地持久化到 `favorites.json`，断网时展示离线提示并可直接播放已缓存歌曲。
- 历史页：只展示「Bilibili 历史」（需登录，游标分页），支持播放、加入队列；不在本地记录播放历史。
- UP 主空间页：`/space/:mid` 展示空间投稿，支持立即播放 / 下一首播放 / 加入队列；视频详情页点击 UP 主进入。
- 视频详情页：加入收藏夹（仅列出设置中开启的收藏夹）与立即播放 / 下一首播放 / 加入队列操作；按视频查询收藏夹归属，已加入时按钮显示「已收藏」，弹窗中已包含该视频的收藏夹标记「已收藏」且禁用重复加入，其他收藏夹仍可继续添加；默认使用最佳音质，不提供音质切换、本地收藏；下载入口已移除，离线缓存统一在收藏夹中完成。
- 设置页：登录后列出 Bilibili 收藏夹，可控制哪些收藏夹显示在主界面（`favoriteVisibilityProvider`，持久化隐藏的 media_id）；新增「离线缓存」分组与「清理所有缓存」按钮。
- 播放器协调器通过 `onTrackStarted` 回调触发自动缓存（仅收藏夹来源曲目实际缓存）。

## 阶段 5 平台适配（已实现）

- `platform/desktop/desktop_integration.dart`（仅 Linux / Windows 初始化）：
  - 窗口尺寸 / 位置记忆（`window.width/height/x/y`，防抖保存到 SharedPreferences）。
  - 系统托盘（`tray_manager`）与菜单：显示 / 隐藏窗口、播放 / 暂停、上一首、下一首、退出；关闭窗口默认最小化到托盘（可在设置页关闭），退出时真正关闭。
- 快捷键：`app.dart` 使用 `CallbackShortcuts`（`Ctrl+Space` 播放 / 暂停、`Ctrl+←/→` 上一首 / 下一首）。
- 全局桌面快捷键（Linux / Windows）：
  - `platform/desktop/global_hotkey.dart`：`GlobalHotkeyAction`（播放 / 暂停、上一首、下一首）、`GlobalHotkeyChord`（物理键 + Ctrl/Alt/Shift/Super，校验、可读名称与 JSON 序列化）。
  - `platform/desktop/global_hotkey_registrar.dart`：`GlobalHotkeyRegistrar` 抽象与 `NativeHotkeyRegistrar`（直接使用 `nativeapi`：Windows `RegisterHotKey`、Linux X11 `XGrabKey`、Linux Wayland `org.freedesktop.portal.GlobalShortcuts`）；以动作 ID 作为稳定注册键、中文动作名作为 Portal 描述，修改组合键会更新同一个桌面动作而不是累积失效条目；同动作注册 / 注销串行执行，新组合键失败时回滚旧组合键，中文错误映射（取消、冲突、不支持、应用身份缺失等）。
  - `features/settings/application/global_hotkeys_controller.dart`：`GlobalHotkeysController`（Riverpod `Notifier`）管理三项绑定、运行时状态（未设置 / 未注册 / 注册中 / 已生效 / 失败）、重复组合键校验、更改失败保留原快捷键、SharedPreferences `settings.global_hotkeys` JSON 持久化；`main()` 在桌面端启动时调用 `initialize()` 注册已保存配置（初始为空，不触发任何桌面弹窗）。设置项/启动注册惰性读取 `globalHotkeyRegistrarProvider`，测试覆盖为假注册器。
  - 设置页「桌面」分组新增「全局快捷键」卡片与录制弹窗（`features/settings/presentation/global_hotkey_section.dart`）：每项可选「设置 / 更改」与清除，弹窗内录键（Esc 取消、普通无修饰键拒绝、F1–F24 / 媒体键可单独使用），注册中显示等待桌面确认，失败停留在弹窗显示原因。
  - Linux：DEB / RPM 安装隐藏的 `/usr/share/applications/com.zhuyuqinlan.musplay.desktop`（`NoDisplay=true`）使 GTK application id `com.zhuyuqinlan.musplay` 可被 `org.freedesktop.host.portal.Registry` 识别；AppImage 根目录桌面入口使用 `com.zhuyuqinlan.musplay.desktop` 文件名。Wayland 最终按键由桌面环境管理（首次设置可能弹出桌面确认窗口，之后可在系统快捷键设置中调整），`Sway / Niri` 等缺少 GlobalShortcuts Portal 的合成器返回明确提示。
- Android 适配：
  - AndroidManifest 增加 `POST_NOTIFICATIONS`、`android:allowBackup="false"`、`android:enableOnBackInvokedCallback="true"`；`MainActivity` 在 Android 13+ 请求通知权限。
  - `AudioServiceConfig` 指定通知图标 `drawable/ic_stat_music`；前台媒体服务、媒体按键接收器与 `AudioServiceActivity` 沿用阶段 3。
  - release 构建由 Flutter 默认开启 `shrinkResources`，而 `audio_service` 通过运行时 `getIdentifier()` 按名称查找通知图标；`android/app/src/main/res/raw/keep.xml` 显式保留 `ic_stat_music` 与 `audio_service_*` 按钮图标，避免 release 包通知创建失败导致闪退。
  - `android/app/build.gradle.kts` 支持从 `android/key.properties` 读取 release keystore 签名配置；配置了 release 签名时 debug 构建也复用同一签名，避免同设备切换 debug / release 因签名不一致丢失数据；未配置时本地调试回退 debug 签名。
  - 应用图标与通知图标已替换为 Musplay 品牌图标；Android 本地文件导入使用 SAF，不额外申请存储权限。
- 桌面窗口图标资源位于 `assets/icons/`（`app_icon.png`、`app_icon_512.png`、`tray_icon.png`），Windows `.ico` 位于 `windows/runner/resources/app_icon.ico`。Linux GTK runner 启动时从随包资源设置窗口图标，并将程序名设为 `musplay`，使 Wayland `app_id` 与 `musplay.desktop` / `musplay.png` 匹配，避免 KDE 等桌面回退为默认 Wayland 图标。

## 阶段 6 打包与发布（已实现）

- `windows/libmpv.cmake`：按 `CMAKE_SYSTEM_PROCESSOR` 下载 LGPL `libmpv-r29` 的 `libmpv_windows-x86_64.dll` / `libmpv_windows-arm64.dll`（SHA-256 校验），替换 `media_kit_libs_windows_audio` 自带的旧库。
- `packaging/linux/nfpm.yaml`：DEB / RPM 共用配置（安装到 `/opt/musplay`，/usr/bin/musplay 包装脚本、desktop 入口、512px 图标与许可证文件）；构建前由工作流替换 `${BUNDLE_DIR}` / `${VERSION}` / `${ARCH}`。
- `packaging/linux/build_appimage.sh`：下载 appimagetool 1.9.1 并按架构生成 AppImage。
- `packaging/windows/musplay.iss`：Inno Setup 安装包脚本，支持 `amd64`（x64compatible）与 `arm64`。
- `.github/workflows/release.yml`：标签 `v*` 或手动触发；`test`（analyze + test）→ Linux amd64 / arm64 → Windows amd64 / arm64 → Android APK → 汇总产物生成 `SHA256SUMS` 与 `.asc` 并发布 GitHub Release。
  - 只配置一个 Secret `GPG_PRIVATE_KEY`（仿照 netgw）：Linux 作业导入私钥、自动推导 key ID，使用 `debsigs` 签名 DEB、`rpmsign` 签名 RPM，并在 CI 中验证签名。
  - Android 作业用同一私钥经 `scripts/derive-android-keystore.sh` 确定性派生 RSA PKCS#12 签名密钥（复用 GPG RSA 私钥并固定自签证书），无需额外 Keystore Secret。
  - 签名脚本位于 `scripts/`：`gen-signing-key.sh`、`sign-artifacts.sh`、`verify-signatures.sh`、`verify-deb-signature.sh`、`derive-android-keystore.sh`。
  - Linux arm64 使用 `ubuntu-24.04-arm` 与从 Flutter 源码拉取的原生 arm64 Dart SDK；Windows arm64 使用 `windows-11-arm` 与 `FLUTTER_HOST_ARCH=arm64`。
