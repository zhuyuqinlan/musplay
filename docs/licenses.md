# 第三方依赖许可证审计

审计日期：2026-12-18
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
| `media_kit_libs_linux` | 1.2.1 | MIT | 是 |
| `media_kit_libs_windows_audio` | 1.0.9 | MIT（打包的 libmpv 原生库需另行核实，见下） | 是 |
| `audio_service` | 0.18.19 | MIT（Copyright 2018-2021 Ryan Heise） | 是 |
| `audio_service_mpris` | 0.2.1 | MIT（Copyright 2023 Boris Drazhzhov） | 是 |
| `audio_service_win` | 0.1.0 | MIT（Copyright 2025 Hemant KArya） | 是 |
| `audio_session` | 0.2.4 | MIT（Copyright 2020 Ryan Heise） | 是 |
| `flutter_lints`（dev） | 6.0.0 | BSD-3-Clause | 是 |
| `flutter` / `flutter_test`（SDK） | 3.50.3 | BSD-3-Clause | 是 |

## 传递依赖

全部为宽松许可证，未发现 GPL / AGPL / 非商业限制类许可证：

- **MIT**：`riverpod`、`state_notifier`、`uuid`、`lints` 等。
- **BSD-3-Clause**：`async`、`boolean_selector`、`characters`、`collection`、`crypto`、`cupertino_ui`、`dio_web_adapter`、`fixnum`、`http_parser`、`leak_tracker*`、`listen`、`logging`、`matcher`、`meta`、`mime`、`path`、`source_span`、`stack_trace`、`stream_channel`、`string_scanner`、`term_glyph`、`test_api`、`typed_data`、`vector_math`、`vm_service`、`web`、`shared_preferences_*`、`flutter_secure_storage_*`、`path_provider*`、`xdg_directories`、`yaml`、`plugin_platform_interface`、`jni`、`jni_flutter`、`jni_util`、`win32`、`qr` 等。
- **Apache-2.0**：`clock`、`fake_async`、`material_color_utilities`、`rxdart`。
- **新增传递依赖**：`audio_service_platform_interface`、`just_audio_platform_interface`、`just_audio_web`、`audio_service_web`、`media_kit` 的 Dart 依赖（`http`、`image`、`uri_parser`、`safe_local_storage`、`universal_platform`、`synchronized` 等）均为 MIT / BSD-3-Clause / Apache-2.0 等宽松许可证。

以上均与 MIT 项目分发兼容。后续阶段新增依赖（音频引擎、存储、系统托盘、媒体控制等）须在引入前完成同样的许可证检查并更新本文件。

## 平台系统依赖说明

- **Linux**：`flutter_secure_storage_linux` 依赖系统库 `libsecret`（Secret Service API）。编译需要开发包（Fedora：`libsecret-devel`，Debian/Ubuntu：`libsecret-1-dev`）；运行时需要可用的密钥环（KDE Plasma 的 KWallet / GNOME Keyring 等）。密钥环不可用时应用会降级为内存 Cookie（登录态不持久化），不会崩溃。播放引擎 `media_kit` 运行时依赖系统 `libmpv`（Fedora：`mpv-libs`，Debian/Ubuntu：`libmpv2` / `mpv`）；`media_kit_libs_linux` 仅提供 mimalloc 与初始化，不打包 libmpv。系统媒体控制由 `audio_service_mpris` 通过 D-Bus（MPRIS 2.0）提供，与 Wayland / X11 无关。
- **Windows**：`media_kit_libs_windows_audio` 在构建时下载预编译的 libmpv（`mpv-dev-x86_64-20230924-git-652a1dd.7z`）并随应用分发；`audio_service_win` 通过 WinRT SMTC 提供系统媒体控制。
- **Android**：`flutter_secure_storage` 使用 Android Keystore / EncryptedSharedPreferences；`qr_flutter` 为纯 Dart 渲染，无额外系统依赖。
- **Windows**：`flutter_secure_storage` 使用 Windows 凭据管理器；`win32` 包用于窗口相关适配。

## 特别说明

- **libmpv / FFmpeg 原生库**：mpv 默认以 GPLv2+ 构建，使用 `-Dgpl=false` 构建时为 LGPL。`media_kit_libs_linux` 不随包分发 libmpv，Linux 使用发行版提供的系统库；`media_kit_libs_windows_audio` 会下载并随应用分发预编译的 libmpv-2.dll，其具体构建选项与许可证文本需在阶段 6 发布前核实，并在应用许可页与发行包中附带对应许可证与源码获取方式（如为 GPL 构建）。Musplay 采用 MIT 开源协议，可通过附带许可证与源码获取说明满足 GPL/LGPL 合规要求。
- `audio_service_mpris`（Linux MPRIS）与 `audio_service_win`（Windows SMTC）为社区维护的 `audio_service` 平台实现，均为 MIT 许可证；Windows 构建与 SMTC 行为需在 Windows 主机实测。
- 不引入任何 PolyForm Noncommercial License 或其他非商业许可证下的代码（包括参考项目 Biu 的代码）。
