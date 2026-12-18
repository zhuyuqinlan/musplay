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
| `flutter_lints`（dev） | 6.0.0 | BSD-3-Clause | 是 |
| `flutter` / `flutter_test`（SDK） | 3.50.3 | BSD-3-Clause | 是 |

## 传递依赖

全部为宽松许可证，未发现 GPL / AGPL / 非商业限制类许可证：

- **MIT**：`riverpod`、`state_notifier`、`uuid`、`lints` 等。
- **BSD-3-Clause**：`async`、`boolean_selector`、`characters`、`collection`、`crypto`、`cupertino_ui`、`dio_web_adapter`、`fixnum`、`http_parser`、`leak_tracker*`、`listen`、`logging`、`matcher`、`meta`、`mime`、`path`、`source_span`、`stack_trace`、`stream_channel`、`string_scanner`、`term_glyph`、`test_api`、`typed_data`、`vector_math`、`vm_service`、`web`、`shared_preferences_*`、`xdg_directories`、`path_provider_linux`、`yaml`、`plugin_platform_interface` 等。
- **Apache-2.0**：`clock`、`fake_async`、`material_color_utilities`。

以上均与 MIT 项目分发兼容。后续阶段新增依赖（音频引擎、存储、安全存储、系统托盘、媒体控制等）须在引入前完成同样的许可证检查并更新本文件。

## 特别说明

- `media_kit` 依赖的 libmpv 可能涉及 LGPL / GPL 构建选项，阶段 3 引入前需单独评估动态链接与分发合规性。
- 不引入任何 PolyForm Noncommercial License 或其他非商业许可证下的代码（包括参考项目 Biu 的代码）。
