# AGENTS.md

Musplay：基于 Flutter + Dart 的跨平台 Bilibili 音频播放器。纯客户端，不引入自建后端，不绕过 Bilibili 登录 / 会员 / 访问限制。目标平台：Windows 10/11（amd64 / arm64）、Linux（amd64 / arm64，Wayland 优先，兼容 X11）、Android。

## 开发命令

```bash
make pub-get             # flutter pub get
make check               # flutter analyze + flutter test（必须全部通过）
make run-linux           # 或 make run-android / make run-windows
make build-apk           # Android release APK（自动使用官方存储镜像）
make help                # 查看全部 Makefile 目标

flutter test test/core/network/wbi_signer_test.dart  # 单个文件
```

- 工具链由 `mise.toml` 管理：`flutter = stable`（实测 3.50.3 / Dart 3.14.3）、`java = 21`。镜像走 `pub.flutter-io.cn` / `storage.flutter-io.cn`。
- Android 构建若提示找不到 `flutter_embedding_debug` 引擎产物，覆盖镜像：`FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com flutter build apk --debug`。
- Windows 构建必须在 Windows 主机执行。
- 改完代码先 `flutter analyze` 再 `flutter test`，两者都过才算完成验证。

## 系统依赖（Linux 构建 / 运行）

- `libsecret` 开发包：Fedora `libsecret-devel`，Debian/Ubuntu `libsecret-1-dev`（`flutter_secure_storage` 编译需要）；运行时需可用密钥环（KWallet / GNOME Keyring），不可用时降级为内存 Cookie，不崩溃。
- `libmpv`：Linux 构建时由 `linux/libmpv.cmake` 自动下载 LGPL 预编译库（`libmpv-r29`，SHA-256 校验，缓存于 `~/.cache/musplay/libmpv`）并随应用 `bundle/lib/libmpv.so.2` 分发，运行时不依赖系统 `mpv-libs`；可用 `-DLIBMPV_LOCAL_PATH=...` 指定本地库。Windows 由 `windows/libmpv.cmake` 下载同一 LGPL 版本的 amd64 / arm64 `libmpv-2.dll`，替换 `media_kit_libs_windows_audio` 的旧库并随应用打包。
- `libsecret-devel` 缺失会导致 `flutter build linux` 失败（不会让 `flutter test` 失败）；桌面托盘 / 窗口管理还需要 GTK 3、X11、Xi 开发包（`libgtk-3-dev libx11-dev libxi-dev`）。
- Linux arm64 构建需在 arm64 主机使用从 Flutter 源码拉取的原生 arm64 Dart SDK；Windows arm64 需原生 arm64 Flutter 工具链（`FLUTTER_HOST_ARCH=arm64`）。

## 架构

分层（`docs/architecture.md` 为权威）：

```
features (UI + 页面状态) → data/repositories → data/services → core + platform
```

- `lib/app/`：入口 `app.dart`、路由 `router.dart`（GoRouter `StatefulShellRoute.indexedStack`）、外壳布局、主题、导航（`AppDestination` 单一来源）。
- `lib/core/`：`network`（Dio + Bilibili API 客户端、Cookie、WBI 签名）、`storage`、`constants`、`utils`、`widgets`。
- `lib/data/`：`models`、`services`（Bilibili API 按领域拆分）、`repositories`（组合 service + 存储）、`data_providers.dart`（Riverpod DI）。
- `lib/features/<name>/`：`application`（Provider / Notifier）、`domain`（按需）、`infrastructure`（按需）、`presentation`（页面 / 组件）。
- `lib/platform/`：阶段 5 平台适配器，业务层不直接 import 平台插件。

### 关键约定

- **状态管理**：`flutter_riverpod` 3.x，优先 `NotifierProvider` / `AsyncNotifierProvider`。页面状态放 `features/<name>/application`，全局服务通过 Provider 注入。本地曲库 / 歌单 / 收藏 / 最近播放 / 下载任务元数据通过 `LocalLibraryController` 与 `DownloadController` 统一管理，使用 SharedPreferences JSON 持久化（`core/storage/library_store.dart`）。
- **网络层不依赖 Riverpod**：`BilibiliApiClient` 是纯 Dart，签名 / Cookie / 错误映射独立可单测；`-101` → 登录过期，`-352` 刷新 WBI 密钥重试一次，`-412/-799/-509` 风控，`-403/-689` 权限。
- **播放器**：`PlaybackCoordinator`（`features/player/application`）是纯 Dart 协调器，单测友好；`JustAudioEngine` 实现统一 `AudioEngine` 接口；队列 / 循环 / 随机全由协调器控制，不依赖引擎层。不使用 `StreamAudioSource`（media_kit 不支持），用 `AudioSource.uri` + `Referer`/`User-Agent`。
- **Widget 不写业务逻辑**，只监听状态并发送意图；副作用由 Notifier / Repository / `LibraryActions` 发起。
- **桌面与平台适配**：`main()` 仅在 Linux / Windows 初始化 `DesktopIntegration`（系统托盘、关闭到托盘、窗口记忆、桌面通知、Mini Player），业务层不直接依赖平台插件；Android 通过 `audio_service` 前台服务与 `audio_session` 处理后台播放、媒体按键与音频焦点。
- **发版**：`.github/workflows/release.yml` 构建 Windows amd64/arm64、Linux amd64/arm64（DEB / RPM / AppImage 与 DEB/RPM 签名）、Android APK，生成 `SHA256SUMS` 并发布 GitHub Release；打包脚本在 `packaging/`。

## 测试

- 测试用 `FakeAudioEngine`（`test/helpers/fake_audio_engine.dart`）与 `createTestPlaybackCoordinator`（`test/helpers/test_playback.dart`）注入播放协调器。
- widget 测试用 `SharedPreferences.setMockInitialValues()` + `ProviderScope.overrides` 覆盖 `sharedPreferencesProvider`、`secureKeyValueStoreProvider`（`MemoryKeyValueStore`）、`playbackCoordinatorProvider`。
- 桌面 / 移动响应式测试通过 `tester.view.physicalSize` 改窗口尺寸（断点 840px）。
- 平台插件（真实音频、MPRIS、SMTC、Android 前台服务、系统托盘 / Mini Player）不在单测覆盖，需真机 / 桌面环境验证。
- 下载测试通过 Fake Dio 适配器与临时目录覆盖断点续传 / 文件写入；本地曲库测试使用 `SharedPreferences.setMockInitialValues`。
- 主题键 `settings.theme_mode`（`system` / `light` / `dark`），持久化在 SharedPreferences。

## 设计系统

`docs/design.md` 与 `lib/app/theme/` 必须保持同步。修改任一方需同步另一方。

- tokens：`app_tokens.dart`（间距 / 圆角 / 尺寸 / 动效）、`app_colors.dart`（`ThemeExtension<AppColors>` 语义色）。
- 页面代码优先 `Theme.of(context).colorScheme`，语义色用 `context.appColors`。不在页面内重复设置 `fontWeight`（主题已提供）。
- 强调色紫罗兰 `#6E56CF`，一屏一个强调点；卡片靠 1px 描边区分层级，不用阴影；不堆渐变。
- 新增依赖必须审计许可证并更新 `docs/licenses.md`（保持与 MIT 兼容，不引入 GPL / 非商业许可代码）。

## 项目阶段

`docs/progress.md` 记录各阶段完成情况。阶段 1-3 已完成（基础 / Bilibili API / 播放器），阶段 4-6（音乐管理 / 平台适配 / 打包发布）未开始。未实现的模块用明确阶段说明页，不放无效按钮。
