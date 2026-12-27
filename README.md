# Musplay

Musplay 是一款基于 Flutter + Dart 的跨平台 Bilibili 音频播放器，目标平台为 Windows 10 / 11（amd64 / arm64）、Linux（amd64 / arm64，优先 KDE Plasma + Wayland，兼容 X11）与 Android。

项目采用纯客户端架构，不引入自建后端服务，不绕过 Bilibili 的登录、会员权限或其他访问限制。

## 当前进度

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| 阶段 1 | 项目基础：工程初始化、依赖、目录结构、主题、响应式布局、导航 | 已完成 |
| 阶段 2 | Bilibili API：网络层、扫码登录、用户信息、搜索、视频信息、音频流 | 已完成 |
| 阶段 3 | 播放器：统一播放接口、队列、进度控制、后台播放、系统媒体控制 | 已完成 |
| 阶段 4 | 音乐管理：收藏夹、历史记录、收藏夹离线缓存 | 已完成 |
| 阶段 5 | 平台适配：系统托盘、关闭到托盘、窗口记忆、快捷键、Android 后台播放 | 已完成 |
| 阶段 6 | 打包与发布：Windows 安装包、Linux DEB / RPM / AppImage、Android APK、GitHub Actions 发版 | 已完成 |

详细进度与验证记录见 [docs/progress.md](docs/progress.md)。

## 功能

- **Bilibili 账号**：仅支持扫码登录（桌面弹窗 / 移动端登录页）、退出登录、登录态持久化、Cookie 安全存储、用户信息、登录过期检测，断网时回退本地登录态。
- **音乐内容**：收藏夹（分页，仅展示设置中开启的收藏夹，支持「播放全部」用整个收藏夹替换播放队列）、收藏、观看历史、视频搜索（含官网风格候选词提示）、BV / AV 号与链接解析、视频详情、只读 B 站评论区（含内联自定义表情渲染）。
- **音频播放**：Bilibili 音频流解析（DASH / 杜比 / Hi-Res 无损，按接口实际返回排序并默认使用最佳音质）、播放控制、进度拖动、音量、倍速、循环、随机、播放队列（本地持久化，重启恢复且不自动播放）、后台播放、错误重试、断点恢复、系统媒体按键；移动端与桌面端均支持点击播放栏封面/标题打开全屏播放详情页（桌面端为多栏工作台布局：封面控制、可搜索分 P 列表、独立评论栏与队列抽屉）。
- **收藏夹离线缓存**：仅收藏夹歌曲在播放时自动把音频与缩略图缓存到对应收藏夹文件夹（播完前落盘），也保留右侧缓存按钮支持进度、暂停 / 继续与失败重试；收藏夹列表、歌曲列表与缩略图引用保存在 `favorites.json`，缩略图和音频文件按收藏夹分目录存放，断网可查看列表与缩略图并直接播放已缓存音频；多 P 视频播放自动展开全部分 P 并从第一个 P 开始（已缓存分 P 优先使用本地文件，全部分 P 已缓存时支持离线整组播放）；搜索、历史、空间等非收藏夹视频不缓存音频，系统媒体控件的当前封面使用临时文件展示后自动清理；设置页「清理所有缓存」一并清除离线音频、收藏夹列表与缩略图缓存。
- **观看历史**：历史页仅展示 Bilibili 云端观看历史，不在本地记录播放历史。
- **桌面端**：系统托盘、最小化 / 关闭到托盘、窗口尺寸与位置记忆、应用内快捷键（`Ctrl+Space` 播放 / 暂停、`Ctrl+←/→` 上一首 / 下一首）、可在设置页配置的全局桌面快捷键（播放 / 暂停、上一首、下一首，初始均未设置；Linux X11 使用 X11 全局抓键、Wayland 使用 XDG GlobalShortcuts Portal，Windows 使用 `RegisterHotKey`）、系统媒体信息（Linux MPRIS 2.0 / Windows SMTC）。
- **Android**：后台播放前台服务、通知栏与锁屏媒体控制、耳机按键、音频焦点、通知权限请求、预测性返回适配；暂停时保持前台服务与媒体通知，通知使用品牌紫强调色并下采样封面。

## 技术栈

- Flutter / Dart（Flutter 3.50.3，Dart 3.14.3）
- [material_ui](https://pub.dev/packages/material_ui)（Flutter 官方 Material UI 库）
- [flutter_riverpod](https://pub.dev/packages/flutter_riverpod)（状态管理）
- [go_router](https://pub.dev/packages/go_router)（页面路由）
- [dio](https://pub.dev/packages/dio)（HTTP 请求 / 音频缓存）
- [shared_preferences](https://pub.dev/packages/shared_preferences)（主题、设置与缓存任务元数据）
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
- [path_provider](https://pub.dev/packages/path_provider)（统一应用数据目录：收藏夹 JSON、缩略图与离线音频文件）
- [window_manager](https://pub.dev/packages/window_manager) + [tray_manager](https://pub.dev/packages/tray_manager)（桌面窗口管理与系统托盘）
- [nativeapi](https://pub.dev/packages/nativeapi) + [uni_platform](https://pub.dev/packages/uni_platform)（桌面全局快捷键：Windows `RegisterHotKey`、Linux X11 `XGrabKey` / Wayland `GlobalShortcuts` Portal）
- [dbus](https://pub.dev/packages/dbus)（Linux KDE `kglobalaccel` 历史全局快捷键条目清理）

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
│   ├── network/          # Dio 客户端、Cookie、WBI 签名、统一错误处理
│   ├── storage/          # SharedPreferences / 安全存储 / 统一应用数据目录
│   ├── utils/
│   └── widgets/
├── data/                 # 模型、仓库与服务
│   ├── models/
│   ├── repositories/
│   └── services/
├── features/             # 按功能划分的界面与状态
│   ├── auth/
│   ├── search/
│   ├── library/
│   ├── playlist/
│   ├── favorites/
│   ├── history/
│   ├── player/
│   ├── cache/
│   ├── settings/
│   └── space/
├── platform/             # 平台适配器
│   ├── desktop/          # 窗口记忆、系统托盘、桌面全局快捷键
│   ├── captcha_browser_solver.dart
│   └── external_url_launcher.dart
└── main.dart

packaging/
├── linux/                # nfpm 配置、desktop 入口、AppRun、AppImage 打包脚本
└── windows/              # Inno Setup 安装包脚本

.github/workflows/release.yml   # 多平台构建、签名与 GitHub Release 发版
```

架构设计见 [docs/architecture.md](docs/architecture.md)，视觉与交互规范见 [docs/design.md](docs/design.md)。

## 应用数据目录

运行时由 Musplay 写入的文件统一放在系统应用支持目录下，不散落在其他位置：

| 平台 | 统一数据目录 |
| --- | --- |
| Linux | `~/.local/share/com.zhuyuqinlan.musplay/` |
| Windows | `%APPDATA%\zhuyuqinlan\Musplay\` |
| Android | 应用私有 `files` 目录（`/data/user/0/com.zhuyuqinlan.musplay/files/`） |

目录结构：

```text
<应用数据目录>/
├── favorites.json                    # 收藏夹、歌曲列表及缩略图 / 音频文件相对路径引用
└── favorites/
    ├── <收藏夹 ID>/                  # 每个 Bilibili 收藏夹单独一个文件夹
    │   ├── cover_<hash>.<ext>        # 收藏夹封面缩略图
    │   ├── thumb_<hash>.<ext>        # 收藏夹歌曲缩略图
    │   └── audio_<曲目ID>_<音质ID>.<ext>  # 播放收藏夹歌曲时自动缓存的离线音频
```

- `favorites.json` 只保存元数据与相对路径引用，不内嵌图片 / 音频内容；缩略图与音频文件都在各自收藏夹文件夹内。
- 仅收藏夹歌曲（或点击收藏夹缓存的条目）会由 `CacheController` 把音频写入对应收藏夹目录，并在完成后把 `audio_file` 引用写回 `favorites.json`；搜索、历史、空间等非收藏夹视频不缓存音频与缩略图到本地。
- 设置页「清理所有缓存」会删除全部离线音频与任务记录，并一并清除 `favorites.json` 收藏夹列表快照与缩略图（不影响登录态与设置）。
- 主题、设置、缓存任务元数据仍由系统 `SharedPreferences` 管理；Bilibili Cookie / `refresh_token` 由系统安全存储（密钥环 / 凭据管理器 / Android Keystore）管理，这两类数据不在应用数据目录中。
- 构建期缓存的 libmpv 在 `~/.cache/musplay/libmpv`（仅构建时使用，不是运行时应用数据）。

## 开发环境

仓库使用 [mise](https://mise.jdx.dev/) 管理 Flutter 与 Java 版本，配置见 `mise.toml`。

Linux 构建 `flutter_secure_storage` 需要系统开发包 `libsecret`（Fedora：`sudo dnf install libsecret-devel`，Debian/Ubuntu：`sudo apt install libsecret-1-dev`）；桌面托盘与窗口管理需要 GTK 3、X11、Xi 开发包（Debian/Ubuntu：`libgtk-3-dev libx11-dev libxi-dev`）。运行时需要可用的密钥环（KDE KWallet / GNOME Keyring）；密钥环不可用时应用会降级为内存 Cookie，不会崩溃。

Linux 桌面端播放所需 libmpv 由 `linux/libmpv.cmake` 在构建时下载并随应用 `bundle/lib/libmpv.so.2` 分发（LGPL-3.0-or-later，SHA-256 校验，缓存于 `~/.cache/musplay/libmpv`，首次构建需联网），运行时不依赖系统安装的 mpv / libmpv，只需要常规桌面环境与系统音频服务（PipeWire / PulseAudio / ALSA）。Windows 由 `windows/libmpv.cmake` 下载 x86_64 / arm64 的 LGPL libmpv-r29 并随应用打包 `libmpv-2.dll`。系统媒体控制通过 MPRIS 2.0（D-Bus）与 WinRT SMTC 提供。

Linux 全局快捷键：X11 会话使用 X11 全局抓键（所有 X11 桌面可用）；Wayland 会话通过 `org.freedesktop.portal.GlobalShortcuts` 注册（KDE Plasma 5.27+、GNOME 48+、Hyprland 等支持，首次绑定由桌面弹出确认并可在系统快捷键设置中修改；不提供该 Portal 的合成器会提示不支持，可改用 X11 会话或桌面自带配置）。非沙箱应用身份为 `com.zhuyuqinlan.musplay`，DEB / RPM 会安装隐藏别名 `com.zhuyuqinlan.musplay.desktop`（与 `musplay.desktop` 并存），AppImage 桌面入口使用同名反向域文件名，供 xdg-desktop-portal 1.21+ 校验应用身份。

```bash
make pub-get          # flutter pub get
make check            # flutter analyze + flutter test
make run-linux        # 或 make run / make run-android / make run-windows
make build-linux      # Linux release
make build-apk        # Android release APK
make linux-packages   # 当前架构 DEB + RPM + AppImage（需 nfpm）
make signing-key      # 生成发布用 GPG 密钥
make help             # 查看全部目标
```

等价的原生命令：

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

## 发版（GitHub Actions）

`.github/workflows/release.yml` 在推送 `v*` 标签或手动触发（`workflow_dispatch`，可填写版本号）时执行：

1. `flutter analyze` 与 `flutter test`。
2. Linux（amd64 / arm64）：构建 release bundle，打包并**签名** `.deb`、`.rpm`，生成 AppImage。
3. Windows（amd64 / arm64）：构建 release，生成 Inno Setup 安装包与便携 zip。
4. Android：使用 release keystore 签名并生成 APK。
5. 汇总所有产物，生成 `SHA256SUMS` 及其 GPG 分离签名 `SHA256SUMS.asc`，发布到 GitHub Release。

发布前只需在仓库 Secrets 中配置 **一个** 私钥：

| Secret | 说明 |
| --- | --- |
| `GPG_PRIVATE_KEY` | ASCII armored 的 GPG 私钥（或 Base64），同时用于签名 DEB / RPM / `SHA256SUMS`，并确定性派生 Android APK 签名密钥（必需） |

生成无口令发布密钥（与 `~/dev/netgw` 的方式一致）：

```bash
./scripts/gen-signing-key.sh
# 把输出的 private.asc 完整内容保存为 GitHub Actions secret: GPG_PRIVATE_KEY
```

同一把 GPG 私钥保持稳定时，DEB / RPM 签名密钥与派生出的 Android 签名证书都保持稳定，APK 可覆盖安装；轮换 `GPG_PRIVATE_KEY` 会同时改变两者。Android 密钥在 CI 中通过 `scripts/derive-android-keystore.sh` 从私钥确定性派生，无需额外 Keystore secret。

验证签名示例：

```bash
# 导入发布公钥（Release 附带）
gpg --import musplay-signing-key.asc
# DEB
./musplay-verify-deb-signature.sh musplay-1.1.7-linux-amd64.deb
# RPM
rpm --checksig musplay-1.1.7-linux-amd64.rpm
# 全部产物
sha256sum -c SHA256SUMS
gpg --verify SHA256SUMS.asc SHA256SUMS
```

Linux arm64 构建使用原生 `ubuntu-24.04-arm` 运行器与从 Flutter 源码拉取的原生 arm64 Dart SDK；Windows arm64 使用 `windows-11-arm` 运行器与原生 arm64 Flutter 工具链。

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
