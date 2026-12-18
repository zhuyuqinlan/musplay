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
data/services (Bilibili API、播放引擎、下载、存储服务)
        │ 依赖
        ▼
core (网络、存储、常量、工具)  +  platform (平台 Adapter)
```

### app/

- `app/app.dart`：应用根组件，注入主题、路由与本地化。
- `app/router.dart`：GoRouter 配置，使用 `StatefulShellRoute.indexedStack` 保留各 Tab 状态。
- `app/navigation/app_destination.dart`：导航目标单一来源（标签、路由、图标、目标阶段、移动端是否显示）。
- `app/layout/app_shell.dart`：响应式外壳。
  - 宽度 ≥ 840：侧边栏 + 内容区 + 底部播放栏（桌面端）。
  - 宽度 < 840：内容区 + 底部 `NavigationBar`（移动端）。
- `app/theme/app_theme.dart`：浅色 / 深色 Material 3 主题，种子色 `#6E56CF`。

### core/

- `core/constants`：应用常量。
- `core/storage`：本地存储封装。当前通过 `SettingsStore` 封装 `SharedPreferences`，仅暴露原始值读写；主题模式状态由 `features/settings/application/theme_mode_controller.dart` 管理。
- `core/utils`：响应式断点等通用工具。
- `core/widgets`：通用组件（页面骨架、模块占位说明页）。
- `core/network`：阶段 2 引入，封装 Dio 实例、Cookie、WBI 签名、统一响应与错误。

### data/

- `models/`：Bilibili API 响应与业务实体的不可变 Dart 模型（阶段 2 起）。
- `services/`：API Service 按领域拆分：登录、用户、视频、音频流、收藏夹、历史、稍后再看、搜索等。
- `repositories/`：组合 service 与本地存储，向功能层提供稳定接口。

### features/

每个功能模块包含：

```text
features/<feature>/
├── application/    # Riverpod Provider / Notifier
├── domain/         # 必要的领域模型或接口（按需）
└── presentation/   # 页面与组件
```

阶段 1 已建立全部模块目录与路由；`home` 与 `settings` 为实际功能页，其余模块当前展示明确的阶段说明页，不包含虚假功能或无效按钮。

### platform/

- `platform/windows/`：系统托盘、窗口管理、全局媒体按键、通知。
- `platform/linux/`：Wayland 优先、X11 兼容；评估 MPRIS 2.0（D-Bus）与 KDE Plasma 集成；避免仅支持 X11 的方案。
- `platform/android/`：后台播放服务、MediaSession、音频焦点、耳机按键。

平台能力通过统一接口（如 `PlatformIntegration`）暴露，由各平台实现，业务层不直接 import 平台插件。

## 状态管理约定

- 使用 `flutter_riverpod` 3.x，优先 `NotifierProvider` / `AsyncNotifierProvider`。
- 页面级状态放在对应 `features/<name>/application`。
- 全局服务通过 Provider 注入，测试中可 override（例如 `sharedPreferencesProvider`）。
- 副作用（网络、存储、播放）由 Notifier 或 Repository 发起，Widget 只监听状态并发送意图。

## 路由与导航

- 使用 GoRouter 的 `StatefulShellRoute.indexedStack`，每个导航目标对应一个 branch。
- 导航目标统一定义在 `AppDestination` 枚举中，侧边栏、移动端底部导航与首页模块入口共用同一份数据。
- 移动端底部导航仅显示 5 个主要目标（首页、搜索、收藏、歌单、设置），历史与下载通过首页模块入口进入。

## 音频引擎方案（阶段 3 确定）

候选方案：

| 平台 | 候选 | 说明 |
| --- | --- | --- |
| Android | `just_audio` + `audio_service` / `media_kit` | 需支持后台播放、MediaSession、音频焦点与中断恢复 |
| Linux | `media_kit`（libmpv） | 通过 libmpv 支持 FLAC / AAC 等格式与 HTTP 缓冲 |
| Windows | `media_kit`（libmpv）或 `just_audio_windows` | 需验证打包体积、许可证与流式播放稳定性 |

统一接口草案（阶段 3 实现）：

- `AudioPlayerEngine`：`load(stream, headers)`、`play`、`pause`、`seek`、`setVolume`、`setSpeed`、`dispose`，以及位置 / 时长 / 缓冲 / 播放状态流。
- `PlaybackController`：维护播放队列、循环 / 随机模式、错误重试与断点恢复。
- Bilibili 音频流请求需要正确的 `Referer` / `User-Agent`，统一由网络层或引擎注入。

## 存储方案

| 数据 | 方案 | 阶段 |
| --- | --- | --- |
| 主题等轻量设置 | `shared_preferences` | 阶段 1（已实现） |
| 播放列表、历史、歌曲缓存 | Hive 或 SQLite（引入前评估跨平台支持与许可证） | 阶段 4 |
| Bilibili 登录 Cookie | `flutter_secure_storage` | 阶段 2 |

## 网络与错误处理（阶段 2）

- 统一 Dio 实例：超时、User-Agent、Referer、Cookie 拦截器。
- 统一响应模型：校验 Bilibili `code` 字段，映射为领域异常（未登录 `-101`、风控 `-412`、参数 / 权限错误等）。
- WBI 签名独立封装，缓存 `img_key` / `sub_key`。
- 登录过期统一触发重新登录流程，不静默失败。

## 平台适配要点

- **Linux**：Wayland 优先，不使用仅适用于 X11 的窗口管理方案；系统媒体信息通过 MPRIS 2.0（D-Bus）暴露，KDE Plasma 可直接集成。
- **Windows**：系统托盘、最小化到托盘、关闭窗口后后台播放、全局媒体按键、窗口尺寸记忆。
- **Android**：前台服务 + MediaSession，处理音频焦点与来电中断；锁屏与通知栏控制。
