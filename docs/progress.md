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

## 阶段 2：Bilibili API（未开始）

计划内容：网络请求层（Dio、Cookie、WBI、错误处理）、二维码登录、用户信息、视频搜索、视频信息解析、音频流获取。详见 [research.md](research.md) 与 [architecture.md](architecture.md)。
