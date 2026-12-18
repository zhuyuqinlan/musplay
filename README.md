# Musplay

Musplay 是一款基于 Flutter + Dart 的跨平台 Bilibili 音频播放器，目标平台为 Windows 10 / 11、Linux（优先 KDE Plasma + Wayland，兼容 X11）与 Android。

项目采用纯客户端架构，不引入自建后端服务，不绕过 Bilibili 的登录、会员权限或其他访问限制。

## 当前进度

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| 阶段 1 | 项目基础：工程初始化、依赖、目录结构、主题、响应式布局、导航 | 已完成 |
| 阶段 2 | Bilibili API：网络层、扫码登录、用户信息、搜索、视频信息、音频流 | 已完成 |
| 阶段 3 | 播放器：统一播放接口、队列、进度控制、后台播放、系统媒体控制 | 已完成 |
| 阶段 4 | 音乐管理：收藏夹、播放列表、历史记录、稍后再看、本地音乐、下载 | 未开始 |
| 阶段 5 | 平台适配：Windows 系统托盘、Linux Wayland / MPRIS、Android 后台播放、Mini Player | 未开始 |
| 阶段 6 | 打包与发布：Windows 安装包、Linux AppImage / DEB、Android APK | 未开始 |

详细进度与验证记录见 [docs/progress.md](docs/progress.md)。

## 功能规划

- **Bilibili 账号**：二维码登录、退出登录、登录态持久化、Cookie 安全存储、用户信息、登录过期检测。
- **音乐内容**：收藏夹、稍后再看、历史记录、个人空间视频、视频搜索、BV / AV 号解析。
- **音频播放**：Bilibili 音频流解析（按接口实际返回选择编码与码率，支持 FLAC / AAC 等）、播放控制、进度拖动、音量、倍速、循环、随机、播放队列、后台播放、错误重试、系统媒体按键。
- **播放列表**：创建 / 删除歌单、歌曲增删、收藏、最近播放、队列管理、批量添加。
- **下载**：合法可访问音频资源的下载任务管理、进度展示、暂停与继续、本地音频播放。
- **桌面端**：系统托盘、最小化到托盘、关闭后后台播放、全局媒体按键、系统媒体信息、桌面通知、窗口尺寸记忆、Mini Player、快捷键；Linux 优先适配 Wayland 并评估 MPRIS 2.0。
- **Android**：后台播放、锁屏媒体控制、通知栏控制、耳机按键、音频焦点、来电中断处理、后台播放服务。

## 技术栈

当前阶段已引入：

- Flutter / Dart（Flutter 3.50.3，Dart 3.14.3）
- [material_ui](https://pub.dev/packages/material_ui)（Flutter 官方 Material UI 库）
- [flutter_riverpod](https://pub.dev/packages/flutter_riverpod)（状态管理）
- [go_router](https://pub.dev/packages/go_router)（页面路由）
- [dio](https://pub.dev/packages/dio)（HTTP 请求）
- [shared_preferences](https://pub.dev/packages/shared_preferences)（主题等轻量设置持久化）
- [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage)（Bilibili Cookie 与 refresh_token 安全存储）
- [qr_flutter](https://pub.dev/packages/qr_flutter)（登录二维码渲染）
- [crypto](https://pub.dev/packages/crypto)（WBI 签名 MD5）
- [http_parser](https://pub.dev/packages/http_parser)（HTTP 解析相关）
- [just_audio](https://pub.dev/packages/just_audio)（音频播放；Android 使用 ExoPlayer）
- [just_audio_media_kit](https://pub.dev/packages/just_audio_media_kit) + [media_kit](https://pub.dev/packages/media_kit) / libmpv（Linux / Windows 桌面播放后端）
- [audio_service](https://pub.dev/packages/audio_service)（后台播放与系统媒体控制）
- [audio_service_mpris](https://pub.dev/packages/audio_service_mpris)（Linux MPRIS 2.0）
- [audio_service_win](https://pub.dev/packages/audio_service_win)（Windows SMTC）
- [audio_session](https://pub.dev/packages/audio_session)（音频会话与中断处理）

后续阶段按需引入并在引入前审计许可证：

- 本地数据：Hive 或 SQLite
- 平台适配：系统托盘、窗口管理、全局媒体按键等

依赖许可证审计记录见 [docs/licenses.md](docs/licenses.md)。

## 目录结构

```text
lib/
├── app/                  # 应用入口、路由、主题、外壳布局、导航定义
│   ├── app.dart
│   ├── router.dart
│   ├── layout/
│   ├── navigation/
│   └── theme/
├── core/                 # 通用基础设施
│   ├── constants/
│   ├── network/          # 阶段 2：Dio 客户端与统一错误处理
│   ├── storage/          # 本地存储封装
│   ├── utils/
│   └── widgets/
├── data/                 # 模型、仓库与服务（阶段 2 起逐步填充）
│   ├── models/
│   ├── repositories/
│   └── services/
├── features/             # 按功能划分的界面与状态
│   ├── auth/
│   ├── home/
│   ├── search/
│   ├── playlist/
│   ├── favorites/
│   ├── history/
│   ├── player/
│   ├── download/
│   └── settings/
├── platform/             # 平台适配器（阶段 5）
│   ├── windows/
│   ├── linux/
│   └── android/
└── main.dart
```

架构设计见 [docs/architecture.md](docs/architecture.md)，视觉与交互规范见 [docs/design.md](docs/design.md)。

## 开发环境

仓库使用 [mise](https://mise.jdx.dev/) 管理 Flutter 与 Java 版本，配置见 `mise.toml`。

Linux 构建 `flutter_secure_storage` 需要系统开发包 `libsecret`（Fedora：`sudo dnf install libsecret-devel`，Debian/Ubuntu：`sudo apt install libsecret-1-dev`）；运行时需要可用的密钥环（KDE KWallet / GNOME Keyring）。密钥环不可用时应用会降级为内存 Cookie，不会崩溃。

Linux 桌面端播放所需 libmpv 由构建脚本自动下载并随应用 `bundle/lib/libmpv.so.2` 分发（LGPL-3.0-or-later，SHA-256 校验，缓存于 `~/.cache/musplay/libmpv`，首次构建需联网），运行时不依赖系统安装的 mpv / libmpv，只需要常规桌面环境与系统音频服务（PipeWire / PulseAudio / ALSA）。系统媒体控制通过 MPRIS 2.0（D-Bus）提供，不依赖 X11。

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d linux      # Linux 桌面
flutter run -d android    # Android 设备或模拟器
flutter run -d windows    # 需在 Windows 主机执行
```

> 若 Android 构建提示找不到 `flutter_embedding_debug` 产物，可临时覆盖引擎镜像：
> `FLUTTER_STORAGE_BASE_URL=https://storage.googleapis.com flutter build apk --debug`。

## 免责声明

Musplay 是独立的非官方第三方应用，与 Bilibili 无关联，也未获得 Bilibili 的认可或背书。应用仅通过公开接口访问用户有权访问的内容，不提供任何绕过登录、会员权限或访问控制的能力。

### Acknowledgements

Musplay is independently implemented using Flutter and Dart.

The project references the feature design and product concepts of:

- [wood3n/biu](https://github.com/wood3n/biu)

Biu is licensed under the PolyForm Noncommercial License 1.0.0.

Musplay does not copy or incorporate Biu's source code or copyrighted assets. The reference is provided for acknowledgment of product and design inspiration only.

Musplay is an independent, unofficial third-party application and is not affiliated with or endorsed by Bilibili.

### License

Musplay is licensed under the MIT License.

This license applies to original code in this repository only. Third-party dependencies and resources remain subject to their respective licenses.
