# AGENTS.md

Musplay：基于 Flutter + Dart 的跨平台 Bilibili 音频播放器。纯客户端，不引入自建后端，不绕过 Bilibili 登录 / 会员 / 访问限制。目标平台：Windows 10/11（amd64 / arm64）、Linux（amd64 / arm64，Wayland 优先，兼容 X11）、Android。

## 开发命令

```bash
make pub-get             # flutter pub get
make check               # flutter analyze + flutter test（必须全部通过）
make fmt                 # dart format lib test
make run-linux           # 或 make run / make run-android / make run-windows
make build-apk           # Android release APK（Makefile 已设置官方存储镜像）
make help                # 查看全部 Makefile 目标

flutter test test/core/network/wbi_signer_test.dart  # 单个测试文件
```

- 工具链由 `mise.toml` 管理：`flutter = stable`（实测 3.50.3 / Dart 3.14.3）、`java = 21`。镜像走 `pub.flutter-io.cn` / `storage.flutter-io.cn`。
- Android 构建若提示找不到 `flutter_embedding_debug` 引擎产物，覆盖镜像：`FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com flutter build apk --debug`。
- Windows 构建必须在 Windows 主机执行；`make run-android` 需已授权设备，可用 `ANDROID_DEVICE=<id>` 指定。
- 改完代码先 `flutter analyze` 再 `flutter test`，两者都过才算完成验证。

## 系统依赖（Linux 构建 / 运行）

- `libsecret` 开发包：Fedora `libsecret-devel`，Debian/Ubuntu `libsecret-1-dev`（`flutter_secure_storage` 编译需要）；缺失只导致 `flutter build linux` 失败，不影响 `flutter test`。运行时需可用密钥环（KWallet / GNOME Keyring），不可用时降级为内存 Cookie，不崩溃。
- 桌面托盘 / 窗口管理还需要 GTK 3、X11、Xi 开发包（`libgtk-3-dev libx11-dev libxi-dev`）。
- `libmpv`：Linux `linux/libmpv.cmake` 构建时下载校验 LGPL `libmpv-r29`（缓存 `~/.cache/musplay/libmpv`）并随 bundle 分发 `libmpv.so.2`；Windows `windows/libmpv.cmake` 下载 amd64 / arm64 `libmpv-2.dll` 替换 `media_kit_libs_windows_audio` 的旧库并打包。运行时都不依赖系统 mpv / libmpv；可用 `-DLIBMPV_LOCAL_PATH=...` 指定本地库。
- Linux arm64 需在 arm64 主机用从 Flutter 源码拉取的原生 arm64 Dart SDK；Windows arm64 用原生 arm64 Flutter 工具链（`FLUTTER_HOST_ARCH=arm64`）。

## 架构

分层（`docs/architecture.md` 为权威）：

```
features (UI + 页面状态) → data/repositories → data/services → core + platform
```

- `lib/app/`：入口 `app.dart`、路由 `router.dart`（GoRouter `StatefulShellRoute.indexedStack`）、外壳布局、主题、导航（`AppDestination` 单一来源）。
- `lib/core/`：`network`（Dio + Bilibili API 客户端、Cookie、WBI 签名、App 签名）、`storage`、`constants`、`utils`、`widgets`。
- `lib/data/`：`models`、`services`（Bilibili API 按领域拆分）、`repositories`（组合 service + 存储）、`data_providers.dart`（Riverpod DI）。
- `lib/features/<name>/`：`application`（Provider / Notifier）、`domain`（按需）、`infrastructure`（按需）、`presentation`（页面 / 组件）。现有模块：auth、search、library、playlist、favorites、history、player、cache、settings、space。
- `lib/platform/`：平台适配器，业务层不直接 import 平台插件。

### 关键约定

- **Widget 库是 `package:material_ui/material_ui.dart`，不要 import `package:flutter/material.dart`**（项目依赖官方 `material_ui` 包替代 Flutter 自带 Material）。
- **状态管理**：`flutter_riverpod` 3.x，优先 `NotifierProvider` / `AsyncNotifierProvider`。页面状态放 `features/<name>/application`，全局服务通过 Provider 注入。Widget 不写业务逻辑，只监听状态并发送意图；副作用由 Notifier / Repository / `LibraryActions` 发起。**Provider 错误重试必须使用 `appProviderRetry`（`core/network/provider_retry.dart`）**：Riverpod 3 默认 `defaultRetry` 对网络异常重试 10 次（期间一直是 loading 不显示失败页），`appProviderRetry` 对网络异常直接返回 null 立即进入 `AsyncError`。`LibraryActions` 返回失败 `ActionResult` 会自动弹提示。
- **导航**：启动默认进入搜索页；桌面侧边栏与移动端底部导航只有 4 个目标（搜索、收藏夹、历史、设置），没有首页 Tab。断点为 840px（`core/utils/breakpoints.dart`）。
- **网络层不依赖 Riverpod**：`BilibiliApiClient` 是纯 Dart，签名 / Cookie / 错误映射独立可单测；`createBilibiliDio` 与 `BilibiliApiClient` 统一 10 秒超时（`kHttpRequestTimeout`），断网/超时映射为 `BilibiliOfflineException`（`BilibiliNetworkException` 子类），经 `reportNetworkOffline`（`core/utils/network_toast.dart` 的 `NetworkFailureNotifier`，3 秒节流）通过全局 `rootScaffoldMessengerKey` 弹 SnackBar；`-101`/`-658` → 登录过期，`-352` 刷新 WBI 密钥重试一次，`-412/-799/-509` 风控，`-403/-689` 权限。写接口用 `postFormRawJson` 自动附带 Cookie 与 `bili_jct` CSRF。
- **登录**：仅支持扫码登录（桌面弹窗、移动端 `/login` 页）；`AuthRepository` 的成功登录态会本地缓存，断网回退本地登录态。
- **播放器**：`PlaybackCoordinator`（`features/player/application`）是纯 Dart 协调器，队列 / 循环 / 随机 / 失败重试全部由它控制；默认使用接口返回的最佳音质（不提供音质切换）。`JustAudioEngine` 实现统一 `AudioEngine` 接口。每次只加载单个 `AudioSource.uri`（带 `Referer`/`User-Agent`），不使用 `StreamAudioSource`（media_kit 不支持）或引擎层播放列表。桌面 libmpv 初始化与 `AudioService.init` 在 `main()` 中，全部运行在主 isolate（`audio_service_mpris` 要求）。
- **桌面与平台适配**：`main()` 仅在 Linux / Windows 初始化 `DesktopIntegration`（窗口尺寸 / 位置记忆、系统托盘、关闭到托盘），并注册桌面全局快捷键（初始为空）；Android 通过 `audio_service` 前台服务与 `audio_session` 处理后台播放、媒体按键与音频焦点。
- **发版**：`.github/workflows/release.yml` 在 `v*` 标签或手动触发时跑 analyze + test，构建 Windows、Linux（DEB/RPM/AppImage 与签名）、Android APK，生成 `SHA256SUMS` 并发布 GitHub Release。仅需 Secret `GPG_PRIVATE_KEY`，Android 签名密钥由 `scripts/derive-android-keystore.sh` 从同一私钥确定性派生；打包脚本在 `packaging/`。

### 数据存储

- SharedPreferences：主题（`settings.theme_mode`）、设置、全局快捷键、缓存任务元数据、播放队列 / 断点进度（`core/storage/preferences.dart`、`core/storage/library_store.dart`）。历史页只展示 Bilibili 历史，不保存本地播放历史。
- 收藏夹缓存：统一应用数据目录（`core/storage/app_paths.dart`）下的 `favorites.json` + `favorites/<收藏夹ID>/`（`cover_*` / `thumb_*` / `audio_*`），由 `FavoritesCacheRepository` 与 `CacheController` 维护；只存相对路径引用。设置页「清理所有缓存」删除音频、任务记录、`favorites.json` 收藏夹列表快照与缩略图。
- Bilibili Cookie / `refresh_token`：`SecureKeyValueStore`（`flutter_secure_storage`），测试与降级用 `MemoryKeyValueStore`（`core/storage/secure_store.dart`）。

## 测试

- `sharedPreferencesProvider` 没有默认值，未覆盖会抛异常；`playbackCoordinatorProvider` 默认使用真实引擎。Widget 测试必须用 `SharedPreferences.setMockInitialValues()` + `ProviderScope.overrides` 覆盖 `sharedPreferencesProvider`、`secureKeyValueStoreProvider`（`MemoryKeyValueStore`）、`playbackCoordinatorProvider`（参考 `test/widget_test.dart`）。
- 播放器测试用 `FakeAudioEngine`（`test/helpers/fake_audio_engine.dart`）与 `createTestPlaybackCoordinator`（`test/helpers/test_playback.dart`）；全局快捷键测试用 `FakeGlobalHotkeyRegistrar`（`test/helpers/fake_global_hotkey_registrar.dart`）。
- 桌面 / 移动响应式测试通过 `tester.view.physicalSize` 改窗口尺寸（断点 840px）。
- 平台插件（真实音频、MPRIS、SMTC、Android 前台服务、系统托盘 / 窗口管理器）不在单测覆盖，需真机 / 桌面环境验证。
- 缓存测试通过 Fake Dio 适配器与临时目录覆盖断点续传与文件写入；收藏夹测试使用 `SharedPreferences.setMockInitialValues` 或临时目录。

## 设计系统

`docs/design.md` 与 `lib/app/theme/` 必须保持同步。修改任一方需同步另一方。

- tokens：`app_tokens.dart`（间距 / 圆角 / 尺寸 / 动效）、`app_colors.dart`（`ThemeExtension<AppColors>` 语义色）。
- 页面代码优先 `Theme.of(context).colorScheme`，语义色用 `context.appColors`。不在页面内重复设置 `fontWeight`（主题已提供）。
- 强调色紫罗兰 `#6E56CF`，一屏一个强调点；卡片靠 1px 描边区分层级，不用阴影；不堆渐变。
- 新增依赖必须审计许可证并更新 `docs/licenses.md`（保持与 MIT 兼容，不引入 GPL / 非商业许可代码）。

## 项目状态

阶段 1-6 均已完成（基础 / Bilibili API / 播放器 / 音乐管理 / 平台适配 / 打包发布），验证记录见 `docs/progress.md`。当前无占位模块，不放无效按钮。
