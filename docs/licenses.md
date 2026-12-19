# 第三方依赖许可证审计

审计日期：2026-12-18（v1.0.1 依赖复核：2026-12-19）
审计方式：检查 `pubspec.lock` 中每个包的本地缓存 `LICENSE` 文件。

## 直接依赖

| 包 | 版本 | 许可证 | 与 MIT 兼容 |
| --- | --- | --- | --- |
| `material_ui` | 1.14.0 | BSD-3-Clause（Copyright 2013 The Flutter Authors） | 是 |
| `cupertino_icons` | 1.0.9 | MIT | 是 |
| `flutter_riverpod` | 3.5.0 | MIT | 是 |
| `go_router` | 18.2.1 | BSD-3-Clause（Copyright 2013 The Flutter Authors） | 是 |
| `dio` | 5.11.1 | MIT | 是 |
| `intl` | 0.20.3 | BSD-3-Clause（Copyright 2013 The Dart Project Authors） | 是 |
| `shared_preferences` | 2.5.6 | BSD-3-Clause（Copyright 2013 The Flutter Authors） | 是 |
| `flutter_secure_storage` | 11.2.0 | BSD-3-Clause（Copyright 2017 German Saprykin） | 是 |
| `qr_flutter` | 4.1.0 | BSD-3-Clause（Copyright (c) 2020 Luke Freeman） | 是 |
| `crypto` | 3.0.8 | BSD-3-Clause（Copyright 2015 The Dart Project Authors） | 是 |
| `http_parser` | 4.1.3 | BSD-3-Clause（Copyright 2014 The Dart Project Authors） | 是 |
| `just_audio` | 0.10.6 | MIT（Copyright 2019-2020 Ryan Heise） | 是 |
| `just_audio_media_kit` | 2.1.0 | Unlicense（公有领域） | 是 |
| `media_kit` | 1.2.6 | MIT（Copyright 2021 Hitesh Kumar Saini） | 是 |
| `media_kit_libs_linux` | 1.2.1 | MIT（不打包 libmpv） | 是 |
| `media_kit_libs_windows_audio` | 1.0.9 | MIT（随构建下载 libmpv-2.dll；最终由 `windows/libmpv.cmake` 替换为统一校验的 `libmpv-r29`） | 是 |
| `audio_service` | 0.18.19 | MIT（Copyright 2018-2021 Ryan Heise） | 是 |
| `audio_service_mpris` | 0.2.1 | MIT（Copyright 2023 Boris Drazhzhov） | 是 |
| `audio_service_win` | 0.1.0 | MIT（Copyright 2025 Hemant KArya） | 是 |
| `audio_session` | 0.2.4 | MIT（Copyright 2020 Ryan Heise） | 是 |
| `path_provider` | 2.1.7 | BSD-3-Clause（Copyright 2013 The Flutter Authors） | 是 |
| `window_manager` | 0.7.2 | MIT（Copyright 2021 LeanFlutter） | 是 |
| `tray_manager` | 0.9.2 | MIT（Copyright 2021 LeanFlutter） | 是 |
| `nativeapi` | 0.6.3 | MIT（Copyright 2025 LiJianying） | 是 |
| `uni_platform` | 0.1.3 | MIT（Copyright 2024 LiJianying） | 是 |
| `dbus` | 0.7.15 | MPL-2.0（弱 copyleft，仅约束库自身源文件；原已由 `audio_service_mpris` 传递依赖） | 是 |
| `flutter_lints`（dev） | 6.0.0 | BSD-3-Clause | 是 |
| `flutter` / `flutter_test`（SDK） | 3.50.3 | BSD-3-Clause | 是 |

## 传递依赖

除直接依赖中的 MPL-2.0 `dbus`（弱 copyleft，仅约束库自身源文件）外，其余全部为宽松许可证，未发现 GPL / AGPL / 非商业限制类许可证：

- **MIT**：`riverpod`、`state_notifier`、`uuid`、`lints`、`nativeapi_flutter`（0.6.3）等。
- **BSD-3-Clause**：`async`、`boolean_selector`、`characters`、`collection`、`crypto`、`cupertino_ui`、`dio_web_adapter`、`fixnum`、`http_parser`、`leak_tracker*`、`listen`、`logging`、`matcher`、`meta`、`mime`、`path`、`source_span`、`stack_trace`、`stream_channel`、`string_scanner`、`term_glyph`、`test_api`、`typed_data`、`vector_math`、`vm_service`、`web`、`shared_preferences_*`、`flutter_secure_storage_*`、`path_provider*`、`xdg_directories`、`yaml`、`plugin_platform_interface`、`jni`、`jni_flutter`、`jni_util`、`win32`、`qr`、`json_annotation`（4.12.0）等。
- **Apache-2.0**：`clock`、`fake_async`、`material_color_utilities`、`rxdart`。
- **新增传递依赖**：`audio_service_platform_interface`、`just_audio_platform_interface`、`just_audio_web`、`audio_service_web`、`media_kit` 的 Dart 依赖（`http`、`image`、`uri_parser`、`safe_local_storage`、`universal_platform`、`synchronized` 等）均为 MIT / BSD-3-Clause / Apache-2.0 等宽松许可证。

以上均与 MIT 项目分发兼容。后续阶段新增依赖（音频引擎、存储、系统托盘、媒体控制等）须在引入前完成同样的许可证检查并更新本文件。

## 平台系统依赖说明

- **Linux**：`flutter_secure_storage_linux` 依赖系统库 `libsecret`（Secret Service API）。编译需要开发包（Fedora：`libsecret-devel`，Debian/Ubuntu：`libsecret-1-dev`）；运行时需要可用的密钥环（KDE Plasma 的 KWallet / GNOME Keyring 等）。密钥环不可用时应用会降级为内存 Cookie（登录态不持久化），不会崩溃。播放所需的 libmpv **由应用自带**：`linux/libmpv.cmake` 在构建时从 `mpv_audio_kit` 的 `libmpv-r29` 发布下载 `libmpv_linux-x86_64.so` / `libmpv_linux-aarch64.so`（LGPL-3.0-or-later，SHA-256 校验），复制为 `bundle/lib/libmpv.so.2` 并随应用分发；运行时只需要桌面环境与系统音频服务（PipeWire / PulseAudio / ALSA），不依赖系统安装的 mpv / libmpv。系统媒体控制由 `audio_service_mpris` 通过 D-Bus（MPRIS 2.0）提供，与 Wayland / X11 无关。
- **Windows**：`windows/libmpv.cmake` 在构建时下载并校验 LGPL `libmpv-r29` 的 `libmpv_windows-x86_64.dll` / `libmpv_windows-arm64.dll`，替换 `media_kit_libs_windows_audio` 的旧库并随应用分发为 `libmpv-2.dll`，运行时不需要安装 mpv；`audio_service_win` 通过 WinRT SMTC 提供系统媒体控制。
- **Android**：`flutter_secure_storage` 使用 Android Keystore / EncryptedSharedPreferences；`qr_flutter` 为纯 Dart 渲染，无额外系统依赖。
- **Windows**：`flutter_secure_storage` 使用 Windows 凭据管理器；`win32` 包用于窗口相关适配。

## 特别说明

- **libmpv / FFmpeg 原生库（Linux，已随应用分发）**：
  - 版本：`libmpv-r29`（mpv 0.42.0、FFmpeg 9.0.3 等），来源：`https://github.com/ales-drnz/mpv_audio_kit/releases/tag/libmpv-r29`，由 `https://github.com/ales-drnz/libmpv-scripts`（commit `3fbfc862975b740732bf57ede0199f110708f88d`）以 LGPL 构建，许可证为 **LGPL-3.0-or-later**。
  - 固定校验：`libmpv_linux-x86_64.so` SHA-256 `566156c41224a8616996092008540c731d040e7be755a8e631de63a730c14b51`；`libmpv_linux-aarch64.so` SHA-256 `2a06f5afc251c2f6f0a9984cd3b537d5bbf98bc2e9bfeebd3b7de4f161cff1cd`；`libmpv_windows-x86_64.dll` SHA-256 `0a3bf84ee627c38760c52f65bf9a5d901ed0a0466d460638a03740f6d51705fb`；`libmpv_windows-arm64.dll` SHA-256 `2bc17028aaf8892c90a83165565be6b8f8fc69dbdb21141f1d9ad596068af131`。
  - Windows 的 `libmpv-2.dll` 由 `windows/libmpv.cmake` 在构建时下载并校验 SHA-256，替换 `media_kit_libs_windows_audio` 自带的旧版 x64 库，同时支持 amd64 与 arm64。
  - 许可证文本与源码说明已随仓库保存在 `third_party/libmpv/README.txt`、`third_party/libmpv/THIRD_PARTY_LICENSES.txt`（由 `main()` 注册到 Flutter `LicenseRegistry`，在应用「开源许可」页展示）。
  - 合规方式：libmpv 作为独立动态库（`bundle/lib/libmpv.so.2`）加载，用户可替换为自行构建的版本；源码获取方式见 `third_party/libmpv/README.txt`（包含上游源码地址与 SHA-256 固定信息）。Musplay 原创代码保持 MIT License。
- **libmpv（Windows，已随应用分发）**：与 Linux 使用同一 `libmpv-r29`（LGPL-3.0-or-later，mpv 0.42.0 / FFmpeg 9.0.3），由 `windows/libmpv.cmake` 按架构下载并校验 SHA-256，替换 `media_kit_libs_windows_audio` 自带的旧版 x64 库；LGPL 文本与源码信息随应用资源 `third_party/libmpv/` 分发。
- `audio_service_mpris`（Linux MPRIS）与 `audio_service_win`（Windows SMTC）为社区维护的 `audio_service` 平台实现，均为 MIT 许可证；Windows 构建与 SMTC 行为需在 Windows 主机实测。
- `window_manager`（MIT）与 `tray_manager`（MIT）基于 `nativeapi`（MIT）/ `nativeapi_flutter`（MIT）绑定系统窗口与托盘；Linux 构建需要 GTK 3、X11、Xi 开发包，桌面端用于窗口尺寸记忆与系统托盘。
- 全局快捷键直接使用 `nativeapi`（MIT）与 `uni_platform`（MIT，键码转换）：Windows 使用 `RegisterHotKey`，Linux X11 使用 `XGrabKey`，Linux Wayland 使用标准的 `org.freedesktop.portal.GlobalShortcuts` 桌面门户（不依赖 X11 专用方案）；KDE Plasma 5.27+ / GNOME 48+ / Hyprland 等提供该 Portal 的环境可用，缺少 Portal 的 Wayland 合成器会返回明确的不支持提示（可改用 X11 会话或桌面自带快捷键配置）。注册时以动作 ID 作为稳定注册键、以中文动作名称作为描述，避免 KDE 系统快捷键设置中出现 `Hotkey Ctrl+Alt+…` 等临时条目。未沙箱应用的 app_id 为 `com.zhuyuqinlan.musplay`，DEB / RPM 额外安装隐藏的 `/usr/share/applications/com.zhuyuqinlan.musplay.desktop`（`NoDisplay=true`）用于门户身份识别，AppImage 内桌面入口使用同名反向域文件名；`.desktop` 的 `Exec=musplay` 指向安装后的可执行文件。
- `path_provider`（BSD-3-Clause）用于应用数据与离线音频缓存目录。
- 不引入任何 PolyForm Noncommercial License 或其他非商业许可证下的代码（包括参考项目 Biu 的代码）。
