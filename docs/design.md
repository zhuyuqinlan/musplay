# Musplay 设计规范

> 版本：阶段 3 播放器界面设计基线。本文与 `lib/app/theme/` 中的代码保持同步，修改任一方需同步另一方。

## 1. 设计原则

1. **内容优先，控件退后。** 封面、标题、UP 主是主角；按钮、图标、容器使用中性色，只有当前操作焦点使用强调色。
2. **一屏一个强调点。** 强调色（紫罗兰）只出现在：选中的导航项、主按钮、播放键、进度条、品牌标识。禁止在同一屏内多处平铺。
3. **靠层级而非阴影。** 卡片用 1px 描边 + 略高/略低的表面色区分层级，阴影只留给浮层（弹窗、菜单、Sheet）。
4. **不用渐变堆砌。** 唯一允许的渐变是首页主视觉卡片的品牌渐变 token；其余场景一律实底。当前实现中首页卡片也使用单色实底，`gradientStart/End` 仅供阶段 2 之后的封面叠加遮罩使用。
5. **有节奏的动效。** 只在「页面切换、选中态变化、弹层进出」三类时刻动效；时长不超过 360ms；列表项不做逐项飞入。
6. **诚实。** 不放无效按钮；未实现的能力用说明页；加载、空、错误三态必须有明确文案。
7. **桌面与移动同源。** 同一组件两种密度，而不是两套设计。

## 2. 设计 Tokens

实现位置：`lib/app/theme/app_tokens.dart`（间距/圆角/尺寸/动效）、`lib/app/theme/app_colors.dart`（品牌语义色，`ThemeExtension<AppColors>`）。

### 2.1 颜色

基色：Material 3 `ColorScheme.fromSeed(#6E56CF)`。页面代码**优先使用 `Theme.of(context).colorScheme`**，只有下表的语义色从 `context.appColors` 读取。

| Token | 浅色 | 深色 | 用途 |
|---|---|---|---|
| `accent` | `#6E56CF` | `#BBA8FF` | 侧边栏选中底、主播放键、主按钮覆盖色 |
| `onAccent` | `#FFFFFF` | `#2A1E6E` | 强调色上的文字/图标 |
| `sidebar` | `#F7F5FC` | `#131218` | 桌面侧边栏 |
| `playerBar` | `#FFFFFF` | `#18171F` | 桌面播放栏 |
| `hover` | `#0A1C1B1F` | `#14FFFFFF` | 悬停/按下叠层 |
| `shimmerBase / Highlight` | 6% / 10% 黑 | 8% / 12% 白 | 骨架屏 |
| `success` | `#2E7D4F` | `#7CD6A3` | 登录成功、下载完成 |
| `qrDarkModule / qrQuietZone` | 黑 / 白 | 黑 / 白 | 二维码，两种主题保持一致 |
| `gradientStart / End` | `#6E56CF → #3B6FD6` | `#7C63E0 → #4480E8` | 仅封面遮罩/品牌视觉 |
| `coverScrim` | `#000@45%` | 同左 | 封面上叠加文字的遮罩（不随主题变化） |
| `progressBuffered` | `#6E56CF@12%` | `#BBA8FF@20%` | 进度条已缓冲段轨道色 |

M3 表面使用约定：

| 场景 | 浅色 | 深色 |
|---|---|---|
| 页面画布 `scaffold` | `#FDFCFB` | `surface` |
| 卡片 / 弹窗 / 菜单 | `surfaceContainerLowest` + 1px `outlineVariant@60%` | 同左 |
| 搜索框 / 输入框 | `surfaceContainerLow` | 同左 |
| 底部导航（移动） | `surfaceContainer` | 同左 |

### 2.2 字体层级

字体跟随系统（Windows: Segoe UI / Linux: 系统 sans / Android: Roboto），不内置字体文件。层级在 `AppTheme._typography` 中统一定义：

| 角色 | TextTheme | 字重 | 字距 | 行高 | 用途 |
|---|---|---|---|---|---|
| 页面标题 | `headlineMedium` 28 | 700 | -0.5 | 1.25 | PageScaffold 标题 |
| 卡片大标题 / Hero 文案 | `headlineSmall` 24 | 700 | -0.3 | 1.3 | 首页主视觉、登录面板标题 |
| 弹窗标题 / 详情标题 | `titleLarge` 22 | 600 | -0.2 | 1.3 | |
| 区块标题 | `titleMedium` 16 | 600 | 0 | 1.35 | 「功能模块」「外观」 |
| 列表项标题 | `titleSmall` 14 | 600 | 0 | 1.4 | 视频标题、歌曲名 |
| 正文 | `bodyMedium` 14 | 400 | 0 | 1.5 | |
| 辅助说明 | `bodySmall` 12 | 400 | 0 | 1.45 | UP 主、时长、副标题 |
| 标签 / 徽标 | `labelMedium` 12 | 600 | 0 | — | 胶囊标签 |

规则：页面标题不再在页面内重复设置 `fontWeight`（已由主题提供）；辅助文字一律 `onSurfaceVariant`；禁止在页面上使用 `displayLarge/Medium`。

### 2.3 圆角

| Token | 值 | 用途 |
|---|---|---|
| `radiusXs` | 6 | 进度条轨道、小标签 |
| `radiusSm` | 10 | 图标容器、Tooltip |
| `radiusMd` | 14 | 按钮、输入框、列表项、侧边栏项 |
| `radiusLg` | 18 | 卡片、封面（中） |
| `radiusXl` | 24 | 主视觉卡片、弹窗、底部 Sheet |
| `radiusFull` | 999 | 搜索框、胶囊标签、滚动条 |

### 2.4 间距

4pt 基准：`space1=4, 2=8, 3=12, 4=16, 5=20, 6=24, 8=32, 10=40, 12=48`。

- 页面左右内边距：紧凑 16 / 宽屏 32；内容最大宽度 1120。
- 页面顶部：紧凑 20 / 宽屏 32；标题与内容间距 24。
- 区块之间 32；区块标题与其内容 12。
- 卡片内边距 24；列表项左右 16。
- 图标与文字 12；同一行多个图标按钮之间 0（依靠 44 最小点击区）。

### 2.5 阴影

仅浮层使用：`shadowLow`（菜单、Tooltip）与 `shadowHigh`（弹窗、Sheet）。卡片、侧边栏项、播放栏不用阴影；深色主题下浮层阴影也保持极低不透明度，主要依靠描边区分。

### 2.6 动效

| Token | 值 | 用途 |
|---|---|---|
| `durationFast` | 120ms | 图标切换、按下反馈 |
| `durationBase` | 200ms | 选中态底色、悬停、展开 |
| `durationSlow` | 360ms | 页面切换、Sheet 进出 |
| `curveEnter` | `Cubic(0.2, 0, 0, 1)` | 进入/展开 |
| `curveExit` | `Cubic(0.4, 0, 1, 1)` | 退出/收起 |
| `curveEmphasized` | `Cubic(0.34, 1.2, 0.64, 1)` | 仅播放键 播放↔暂停 |

页面过渡：Android 使用预测性返回；Linux/Windows 使用 `FadeForwards`。减少动效（系统「移除动画」）时所有时长视为 0。

## 3. 浅色与深色主题规范

- 深色主题下强调色提亮为 `#BBA8FF`，文字/图标在强调底上改用深色 `#2A1E6E`，保证对比度 ≥ 4.5:1。
- 深色主题画布使用 `surface`，容器逐级提亮，**不要**在深色主题使用纯黑 `#000` 作为大面积背景（除二维码静区）。
- 二维码在两种主题下均为白底黑模块，面板容器保持 8px 以上白色静区。
- 图片/封面在深色主题下不做额外压暗；叠加文字时统一使用 `Colors.black@45%` 遮罩，不随主题变化。
- 所有 `withValues(alpha:)` 的叠层颜色来自 `AppColors.hover`，不要直接写 `Colors.white/black`。

## 4. 布局规范

### 4.1 断点

| 名称 | 宽度 | 布局 |
|---|---|---|
| 紧凑 compact | < 840 | 底部 NavigationBar（5 项），无侧边栏；有曲目时在导航上方显示 64px 紧凑播放条 |
| 宽屏 wide | ≥ 840 | 左侧 232px 侧边栏 + 内容区 + 底部 78px 播放栏 |

### 4.2 桌面

```
┌──────────┬──────────────────────────────────────┐
│ 侧边栏    │  页面标题（max 1120，左右 32）           │
│ 232px    │                                      │
│ 品牌      │  内容                                 │
│ 导航 ×7   │                                      │
│ 版本号    ├──────────────────────────────────────┤
│          │  播放栏 78px：封面 标题 ··· 控制 队列    │
└──────────┴──────────────────────────────────────┘
```

- 侧边栏固定宽度，不可折叠（阶段 5 视需要再评估）。
- 侧边栏项高 44，左右外边距 12，圆角 14；选中态为强调色实底。
- 播放栏与内容区之间用 1px `outlineVariant@50%` 分隔，不用阴影。
- 弹窗/登录面板宽度 400–480，圆角 24。

### 4.3 移动

- 页面左右 16，顶部 20；列表项全宽，圆角 14。
- 底部导航 66px，仅显示 `primary=true` 的 5 个目标；其余模块从首页进入。
- 弹层优先使用底部 Sheet（带拖拽把手），次选全屏页面。
- 触控目标最小 44×44。

## 5. 组件规范

### 5.1 侧边栏 / 导航项
见 4.2。导航项图标 22，未选中用 outline 变体、选中用 rounded 实心变体，切换时 `AnimatedSwitcher` 120ms 缩放。版本号固定在底部，`labelSmall` + `onSurfaceVariant`。

### 5.2 卡片
`Card` 默认：`surfaceContainerLowest`、圆角 18、1px 描边、无边距、无阴影。可点击卡片加 `InkWell` + `clipBehavior: Clip.antiAlias`。卡片内标题 `titleSmall`，描述 `bodySmall`。网格卡片高度 124，最大列宽 380。

### 5.3 搜索框
使用 `SearchBar`（已主题化）：胶囊形、`surfaceContainerLow` 底、1px 描边、高 44–48。左侧搜索图标，右侧清除按钮仅在 有输入时出现。聚焦时描边变 `primary` 1.5px，不抬升、不发光。

### 5.4 列表项（视频/音频）
```
┌ 封面 96×54(16:9) ┐ 标题（2 行，titleSmall）
│  右下角时长胶囊   │ UP 主 · 播放量 · 时长（bodySmall，onSurfaceVariant）
└─────────────────┘ 右侧：更多按钮（阶段 4 加入「加入队列」）
```
高 72–84，封面圆角 8，列表项圆角 14，悬停 `hover` 叠层。选中/正在播放的项：标题变 `primary`，封面左下角显示 3 根跳动的音柱（仅播放中显示）。

### 5.5 封面
三档：`coverSm 48`（播放栏）、`coverMd 96`（列表）、`coverLg 160`（详情页）。固定圆角 8（16:9 视频）/ 12（1:1 音频）。加载中使用 `shimmerBase` 占位，失败显示 `surfaceContainerHighest` + `broken_image_outlined`。

### 5.6 播放栏
78px。激活态布局、宽度分档与组件规格见第 8 章。空闲态：标题「未在播放」+ 说明，封面为低对比度占位，所有控制 `onPressed: null`。播放键启用强调色实底，切换 播放↔暂停 使用 `curveEmphasized`；进度条内嵌于栏中部（窄栏时收为顶部 2px 细线）。

### 5.7 登录面板（复刻 B 站官网）

宽屏（≥ 860）居中无卡片底板，最大宽 900：左侧二维码与扫码说明，右侧 402px 表单；窄屏上下堆叠（二维码在上、表单在下，可滚动）。右上角统一为关闭按钮。

```
┌────────────────────────────────────────────────────────────────┐
│                                                        ✕      │
│        ┌──────────────┐        密码登录 │ 短信登录            │
│        │  QR 160×160  │       ┌──────────────────────────────┐ │
│        └──────────────┘       │ 账号  请输入账号              │ │
│     使用手机 哔哩哔哩客户端     ├──────────────────────────────┤ │
│          扫码登录              │ 密码  请输入密码  👁 忘记密码？│ │
│         或扫码立即下载          └──────────────────────────────┘ │
│                              [没有账号立即注册] [     登录    ] │
│                     未注册过哔哩哔哩的手机号，我们将自动帮你注册账号 │
│                           登录即代表你同意 用户协议 与 隐私政策    │
└────────────────────────────────────────────────────────────────┘
```

- 二维码使用 `qr_flutter`，前景 `qrDarkModule`，白底静区；加载 / 已扫码 / 失效覆盖层与刷新沿用既有行为。
- 页签 `密码登录 / 短信登录`：18px，激活色 `#00A1D6`，未激活 `onSurfaceVariant`；不使用第三方式 SSO（不显示微信 / 微博 / QQ 登录）。
- 输入区为 1px 描边圆角 8 分组，行高 44、左右内边距 20：密码页签「账号 / 密码」，密码框带显示 / 隐藏按钮与「忘记密码？」；短信页签「手机号 / 验证码」，验证码右侧为「获取验证码」及 60 秒倒计时。
- 底部 `没有账号立即注册`（描边）与 `登录`（`#00A1D6` 实底）等高并排；字段为空或提交中时禁用登录；错误文案显示在输入框下方。
- 协议文案在面板下方居中：「用户协议」「隐私政策」以及「哔哩哔哩客户端 / 扫码立即下载」通过 `platform/external_url_launcher.dart` 打开 B 站官方页面（Android 使用 Intent，桌面使用系统浏览器）。
- 登录触发方式：
  - 扫码轮询。
  - 密码登录：App 登录接口 + RSA 加密密码，成功后写入 Cookie。
  - 短信登录：申请 B 站 `/x/passport-login/captcha` 参数，打开本地验证页加载 B 站同款极验脚本（`static.geetest.com/static/js/gt.0.4.9.js`），用户在浏览器完成验证后结果回传本机服务，再携带 `token / challenge / validate / seccode` 调用短信发送与登录接口。
- 成功后停留 600ms 并 SnackBar「已登录 · {用户名}」。

### 5.8 状态反馈

| 状态 | 组件 | 文案要求 |
|---|---|---|
| 加载（首屏） | 骨架屏：封面方块 + 两行文字条，`shimmerBase/Highlight` 1.2s 循环 | — |
| 加载（局部/提交） | 按钮内 18px `CircularProgressIndicator`，按钮宽度不变 | — |
| 空态 | 居中：48px `outlineVariant` 图标 + `titleMedium` 标题 + `bodySmall` 说明，可选一个主操作 | 标题说「是什么」，说明说「怎么做」，如「还没有搜索记录 / 输入关键词或粘贴 BV 号开始搜索」 |
| 错误 | 与空态同布局，图标 `error_outline`，主操作「重试」 | 显示 `ErrorMessage` 转换后的可读文案，不出现原始异常 |
| 成功提示 | `SnackBar` floating，1.5–3s，无图标 | 动词完成式：「已加入队列」 |
| 需登录 | 目标区域显示空态 + 主按钮「登录 Bilibili」，点击打开登录面板 | 不要在用户未操作时自动弹登录 |

## 6. 阶段 2 页面

### 6.1 登录
入口：搜索/收藏夹需要登录时、设置页「账号」分组。不自动弹出。

桌面与移动端统一使用 5.7 登录面板（复刻 B 站官网）：打开即启动二维码轮询；右侧可切换密码登录 / 短信登录；成功后停留 600ms 关闭面板并通过 SnackBar「已登录 · {用户名}」反馈；关闭面板即停止轮询。

### 6.2 搜索页
```
标题「搜索」                         [登录状态头像 或 登录按钮]
[ 🔍 搜索框（宽屏 560 居中，紧凑全宽）       ] [搜索]
历史标签（仅无结果且未输入时）：胶囊 Chip，最多 10 个，可清除
─────────────────────────────────────────────
结果：筛选栏（综合 / 视频 / 最多播放 / 最新发布） SegmentedButton
列表项 × N（见 5.4），滚动到底部自动加载下一页，底部 24px 线性进度
```
- 输入 BV/AV 号或 `b23.tv` 链接时，搜索框下方显示一条「解析为视频」卡片，点击直达详情页。
- 提交后搜索框失焦；空结果显示空态「没有找到相关视频 / 换个关键词试试」。
- 页面状态保留：切换底部导航返回时保留关键词与结果。

### 6.3 视频详情页
```
← 返回   标题（titleLarge，最多 2 行）
┌ 封面 16:9 ─────────────┐  UP 主头像 32 + 名称
│                        │  播放 · 时长
└────────────────────────┘  [加入收藏夹]
简介（最多 5 行）
分 P 选择（若多 P）
─────────────────────────────────────────────
音频播放   默认选择最佳音质 · Hi-Res 无损   [加入队列] [下载] [立即播放]
```
- 不提供音频流列表与单选，默认使用最佳音质；音质在底部播放栏（桌面）或移动全屏播放页通过下拉框切换。
- 没有可用音频流时展示明确说明，不显示播放操作。
- 桌面详情页替换内容区（保留侧边栏与播放栏）；移动端作为根导航 push，带返回键。

## 7. 实现约定

- 页面统一用 `PageScaffold`；区块标题统一 `titleMedium`，间距 12。
- 所有间距/圆角引用 `AppTokens`，不写魔法数字。
- 颜色优先 `colorScheme`；品牌语义色用 `context.appColors`。
- 可点击区域 ≥ 44；所有图标按钮必须带 `tooltip`。
- 不新增依赖、不复制第三方项目的素材。

## 8. 阶段 3 播放器界面

设计取向：**「电台」而非「视频播放器」**。没有画面时，封面就是舞台主角；界面用大面积留白、一枚清晰的封面和一条精确的进度条建立秩序感，不用模糊封面铺底、不用渐变光晕、不做频谱动画。强调色只落在播放键、进度条和激活态图标上，与原则 2 一致。

### 8.1 桌面播放栏激活态（78px）

```
┌────────────────────────────────────────────────────────────────────────────────────┐
│ [封面48] 标题 / UP 主   1:23 ─────●────────────  -2:37   [⇄|↻|↻¹] ⏮ (⏸) ⏭ 192K ▾ 🔊──● 1x ☰³ │
└────────────────────────────────────────────────────────────────────────────────────┘
   ← 可点击，打开全屏播放页 →    ← 进度条（拖动区高 44） →      ← 三态选择/控制/音质 → 音量 倍速 队列
```

| 区域 | 规格 |
|---|---|
| 封面 | `coverSm` 48，圆角 10，`PlayerCover` 统一处理加载/失败占位 |
| 标题 / UP 主 | `titleSmall` / `bodySmall onSurfaceVariant`，各单行省略，桌面最大宽 220；**封面与文字整体为一个可点击区域**，悬停 `hover` 叠层，圆角 14 |
| 进度条 | `PlayerProgress`，轨道 4px，默认不显示圆点，悬停/拖动时圆点 14px 淡入；两侧时间 `labelSmall` 等宽数字，右侧显示**总时长**（不是剩余时间，与 B 站/网易云一致） |
| 三态播放顺序 | `PlayerPlaybackModeSelector`：随机 / 列表循环 / 单曲循环在同一组内三选一；再次点击选中项回到顺序播放。激活图标 `accent` + `accentSoft` 底 |
| 上一首 / 下一首 | 图标 24，点击区 44 |
| 播放键 | 48 实心圆，`primary` 底；加载中保持底色 @70% 并以 18px 环形进度替换图标，尺寸不变 |
| 音质 | `PlayerQualitySelector` 从全屏详情页移入底部播放栏（仅非本地曲目、宽度 ≥ 760），点击展开全部可用音质 |
| 音量 | 静音键 + 桌面播放栏 80px 滑杆（全屏页 96 / 160；已主题化 `sliderTheme`：轨道 4、圆点 6、无气泡） |
| 倍速 | 文字按钮，`labelMedium` 等宽；非 1x 时显示如 `1.5x` 并用 `accent` |
| 队列 | `queue_music` 图标 + 右上角 `accent` 角标显示数量（>99 显示 99+） |

**宽度分档**（以播放栏自身宽度计，不含侧边栏）：

| 宽度 | 变化 |
|---|---|
| ≥ 1040 | 完整布局：内嵌进度条 + 两侧时间 + 音质选择器 + 音量滑杆 |
| ≥ 760 | 隐藏音量滑杆与时间文字，进度条占满中部；三态播放顺序 / 音质选择器 / 倍速 / 队列保留 |
| < 760 | 进度条收为播放栏**顶部 2px 细线**（不可拖动），仅保留 封面/标题 · 三态播放顺序 上一首 播放 下一首 队列 |

空闲态（无曲目）：标题「未在播放」+ 说明「从搜索或视频详情中选择音频开始播放」，封面为 `music_note` 占位，播放键置灰，其余按钮禁用；点击封面/标题无响应。

### 8.2 全屏播放页

**承载方式**：桌面端作为**内容区覆盖层**（`OverlayEntry` 或 `Stack` 覆盖在 `navigationShell` 之上、播放栏之下），侧边栏保留可见但不响应，播放栏继续显示——这样关闭时视觉上「落回」播放栏，有明确的来源感。移动端作为**根路由 push**（`/now-playing`，不带底部导航），使用预测性返回。

```
宽屏（≥ 840）                               紧凑（< 840）
┌──────────────────────────────────┐        ┌──────────────────┐
│  ⌄ 收起                     ▣    │        │  ‹ 返回           │
│                                  │        │   ┌──────────┐   │
│   ┌──────────┐   标题（titleLarge）│        │   │  封面     │   │
│   │          │   UP 主             │        │   └──────────┘   │
│   │  封面    │                     │        │   标题（titleLarge）
│   │  ≤320    │   ┌ 只读 B 站评论区 ┐ │        │   UP 主 · 192K ▾  │
│   │          │   │ 用户 · 内容      │ │        │ 1:23 ───●── 3:45│
│   └──────────┘   │ 加载更多评论     │ │        │  ⏮ (⏸) ⏭  …   │
│                  └────────────────┘ │        │ 只读 B 站评论区    │
└──────────────────────────────────┘        └──────────────────┘
```

- **宽屏歌曲详情页**：保留封面、标题 / UP 主、错误重试与顶栏；移除了进度、主控制、音量 / 倍速 / 队列与音质选择器，右侧内容改为**只读 B 站评论区**（`VideoCommentsPanel`，`/x/v2/reply` 分页加载，不提供点赞 / 回复 / 输入）。所有播放控制统一放在底部播放栏，避免重复。
- **移动全屏页**：保留封面、标题、音质下拉、进度、播放控制与次级控制（底部紧凑播放栏无法容纳全部控制），并在页面下方展示只读评论区。
- **顶栏**：左侧「收起」（桌面 `expand_more`，标题栏外点击侧边导航时也会收起详情页），右侧「迷你播放器」。
- **错误态**：标题下显示 `error_outline` + 可读文案 + 「重试」`FilledButton.tonal`；桌面端仍可浏览评论区。
- **封面、文字、过渡**：封面正方形（宽屏 320 / 紧凑 `min(宽度−64, 360)`），圆角 18；标题 `titleLarge` 最多 2 行，UP 主 `bodyMedium onSurfaceVariant`；进入过渡仍为封面 `Hero` + 分段淡入。

### 8.3 播放队列面板

- **桌面**：右侧固定面板（非 Dialog），宽 360，从右缘滑入覆盖内容区，播放栏仍可见可操作。点击面板外区域关闭。左侧 1px `outlineVariant` 分隔，无阴影。
- **移动**：底部 Sheet，高度 70%，拖拽把手，可滚动。
- **结构**：

```
播放队列 · 3 首                        [清空]
─────────────────────────────────────────────
♪ 标题（最多 2 行）                      ✕
  UP 主 · 192K                         ← 当前曲目：左侧 3px accent 竖条 + 标题 primary
   ▶▮▮ (音柱，仅播放中)
─────────────────────────────────────────────
  标题                                  ✕
  UP 主 · 64K
```

- 列表项高 64–72，圆角 14，悬停 `hover`；**移除按钮默认隐藏**，悬停/长按时显示；当前曲目的移除按钮禁用（tooltip「正在播放」）。
- 「清空」为 `TextButton`，队列 ≤ 1 时禁用；点击后直接清空，用 SnackBar「已清空队列」+ 「撤销」（若控制器支持）。
- 来源标识：在 UP 主后以 `bodySmall` 显示音质（`AudioStream.qualityLabel`，如 `192K` / `Hi-Res 无损`），不做胶囊，避免与详情页的「推荐」标签混淆。
- 空态：「队列是空的 / 在视频详情页点「加入队列」」，图标 `queue_music`。
- 自动滚动到当前曲目（`Scrollable.ensureVisible`，200ms）。

### 8.4 视频详情页播放操作

简化为默认最佳音质的播放入口，不再展示音频流选择列表：

```
音频播放   默认选择最佳音质 · Hi-Res 无损     [＋ 加入队列]  [下载]  [▶ 立即播放]
```

- 详情页不提供音质选择，统一使用接口返回的最佳音质（按音质优先级排序后的第一条），收藏 / 歌单同样使用最佳音质。
- 「立即播放」`FilledButton.icon`（主操作），「加入队列」「下载」`OutlinedButton.icon`，两者高 44，间距 12。
- 行为：「立即播放」清空当前队列并播放最佳音质；「加入队列」追加到队尾，不清空。
- 音质切换放在底部播放栏的音质下拉框中（移动端紧凑播放条放不下，保留在移动全屏播放页），切换后保持当前播放进度，不再放到视频详情页。
- 禁用条件：没有可用音频流 / 正在解析。无可用流时展示说明卡片，不显示操作按钮。
- 底部说明文案：「默认选择最佳音质，播放后可在底部播放栏切换音质（桌面端）。音频流地址有效期约 2 小时，过期后会自动重新解析。」

### 8.5 状态反馈

| 状态 | 位置 | 表现 |
|---|---|---|
| 缓冲中 | 播放键 | 图标替换为 18px 环形进度（`loading=true`），控制不中断，进度条停在当前位置 |
| 加载中（解析流） | 播放栏标题区 | 标题显示曲目名，副标题显示「正在解析音频…」+ 12px 环形进度 |
| 播放错误 | 播放栏 | 标题变 `error` 色 + 右侧出现 `error_outline` 图标按钮，点击打开全屏页显示错误态与「重试」；同时 SnackBar「无法播放，已跳过」（若自动跳过） |
| 音频流过期 | 播放栏副标题 | 「正在刷新音频地址…」2s 后自动恢复，不打断播放；刷新失败则进入播放错误态 |
| 队列为空（播完） | 播放栏 | 回到空闲态，SnackBar「队列已播放完毕」 |
| 队列面板空态 | 面板 | 见 8.3 |
| 后台播放被系统停止 | 重新进入应用时 | SnackBar「播放已暂停」+ 「继续」操作 |

错误文案统一经 `ErrorMessage` 转换；网络错误提示「网络连接失败，请检查网络后重试」，403/过期提示「音频地址已过期，正在重新获取」。

### 8.6 动效

| 时刻 | 时长 / 曲线 | 说明 |
|---|---|---|
| 播放↔暂停图标 | 360ms `curveEmphasized` / 退出 `curveExit` | `AnimatedSwitcher` 缩放，暂停图标略小于播放图标形成「按下」感 |
| 进度条已播放段 | 200ms `curveEnter`（拖动时 0ms） | 位置更新平滑但不滞后；拖动时即时跟手 |
| 圆点出现 | 120ms `curveEnter` | 0 → 14px |
| 进度条悬停轨道 | 120ms | 轨道高度 4 → 6（可选，仅全屏页） |
| 播放栏 → 全屏页 | 360ms `curveEnter`，关闭 200ms `curveExit` | 封面 `Hero`；其余元素 4 段错开 40ms，位移 16px + 淡入 |
| 队列面板 | 200ms `curveEnter` / 120ms `curveExit` | 桌面自右滑入；移动 Sheet 走平台默认 |
| 音柱（正在播放标识） | 600ms 循环，3 根错开 120ms | 仅列表/队列中的当前曲目，高度 4–12px 往复；减少动效时静态显示 |
| 缓冲环形进度 | 平台默认 | — |

### 8.7 组件规格（已实现于 `lib/features/player/presentation/widgets/`）

| 组件 | 文件 | API |
|---|---|---|
| `PlayerCover` | `player_cover.dart` | `size`, `url?`, `borderRadius?`, `iconSize?` |
| `PlayerProgress` | `player_progress.dart` | `position`, `duration`, `buffered`, `onSeek?`（松手）, `onDrag?`（拖动中）, `thumbAlwaysVisible` |
| `PlayerPlayButton` | `player_controls.dart` | `playing`, `loading`, `onPressed?`, `size` |
| `PlayerIconButton` | 同上 | `tooltip`, `icon`, `onPressed?`, `selected`, `iconSize` |
| `PlayerRepeatButton` / `PlayerShuffleButton` | 同上 | `mode: PlayerRepeatMode{off,all,one}` / `shuffle: bool`, `onPressed?`（移动全屏页使用） |
| `PlayerPlaybackModeSelector` | 同上 | `shuffle`, `repeat`, `onChanged?`（底部播放栏随机 / 列表循环 / 单曲循环三态选择） |
| `PlayerQualitySelector` | 同上 | `label`, `streams`, `selectedStreamId?`, `selectedSource?`, `onSelected?`（底部播放栏的音质下拉框） |
| `PlayerSpeedButton` | 同上 | `speed`, `onChanged?`, `onPressed?`（覆盖为自定义菜单） |
| `PlayerVolumeControl` | 同上 | `volume`, `muted`, `onChanged?`, `onToggleMute?`, `width` |
| `PlayerBar` | `player_bar.dart` | 见下 |

**`PlayerBar` 接入约束**：纯展示组件，不引入 Riverpod/控制器；`const PlayerBar()` 表示空闲态。接入时在 `app_shell.dart` 用 `ConsumerWidget` 包装并传参（见 `player_binding.dart`）。`compact: true` 为移动端紧凑布局：高 64、封面 40、仅保留 播放/下一首，顶部 2px 细进度；点击封面/标题打开全屏页。`coverHeroTag` 非空时封面参与 `Hero` 过渡。

```dart
PlayerBar(
  title: state.current?.title, subtitle: state.current?.ownerName,
  coverUrl: state.current?.coverUrl,
  playing: state.isPlaying, loading: state.isBuffering,
  position: state.position, duration: state.duration, buffered: state.buffered,
  volume: state.volume, muted: state.isMuted, speed: state.speed,
  shuffle: state.shuffle, repeat: state.repeat, queueCount: state.queue.length,
  qualityLabel: ..., qualityStreams: ..., selectedStreamId: ...,
  selectedSource: ..., onStreamSelected: ...,
  onTogglePlay: ..., onPrevious: ..., onNext: ..., onSeek: ...,
  onVolumeChanged: ..., onToggleMute: ..., onSpeedChanged: ...,
  onPlaybackModeChanged: ..., onOpenQueue: ..., onOpenFullscreen: ...,
)
```

所有回调可空，为 null 时对应按钮自动禁用；`title == null` 时所有控制禁用。

**新增 tokens**：`coverXl 320`、`playerPlaySize 48`、`playerPlaySizeLg 64`、`playerBarHeightCompact 64`、`playerProgressHeight 4`、`playerProgressThin 2`、`playerProgressThumb 14`、`playerVolumeWidth 96`、`playerBarVolumeWidth 80`、`queuePanelWidth 360`、`queueSheetHeightFactor 0.7`、`playerBarWide 1040`、`playerBarMedium 760`、`playbackSpeeds`。**新增颜色**：`coverScrim`（`#000@45%`，封面遮罩）、`progressBuffered`（缓冲段轨道色）。

### 8.8 状态接入约定

| 文件 | 职责 |
|---|---|
| `player_binding.dart` | `PlayerBinding`：把 `PlayerState` + `PlaybackCoordinator` 映射为可空回调；`PlaybackRepeatMode` ↔ `PlayerRepeatMode` 的唯一转换点；`watchPlayerBinding(ref)` 以流状态优先、控制器同步快照兜底 |
| `now_playing_page.dart` | `NowPlayingView`：全屏播放页内容，桌面由外壳 Stack 覆盖、移动由根路由 push 复用；桌面端右侧为只读 B 站评论区 |
| `video_comments_panel.dart` | `VideoCommentsPanel`：只读 B 站评论区，分页加载评论与楼中楼预览 |
| `queue_panel.dart` | `QueuePanelBody` + `openQueueSheet(context)`：队列面板内容与移动端 Sheet |

- 没有独立静音状态：`volume <= 0` 视为静音，`onToggleMute` 在 0 与 1 之间切换。
- 错误 / 播放完毕提示通过外壳内的 `ref.listen(playerStateProvider)` 触发，不使用全局状态；桌面端 SnackBar 预留 `playerBarHeight + 12` 的底部边距，避免遮挡播放栏。
- `PlayerProgress` 在总时长未知时**不使用**无限进度动画（改用静态轨道），避免测试与减少动效场景下出现永不结束的动画。

## 9. 曲库与平台界面

- **收藏夹 / 历史顶部切换**：收藏夹页仅展示设置中开启的收藏夹，顶部提供「覆盖播放队列」一键用整个收藏夹替换当前播放队列；历史页使用 `SegmentedButton` 切换「最近播放 / Bilibili 历史」，宽度受限时保持两项不换行，图标 18px。Bilibili 收藏夹即歌单，不再提供本地收藏、本地歌单与稍后再看。
- **曲库列表项（`LibraryListTile`）**：封面 96×54（本地音乐 / 无封面时使用 48×48 图标容器），圆角 8；标题 `titleSmall`（最多 2 行），副标题 `bodySmall onSurfaceVariant`（作者 · 音质 · 时长 / 进度）；行内左右 8、上下 8，尾部为 `PopupMenuButton`（`more_vert`，tooltip「更多操作」）。
- **列表操作**：每个列表区块顶部使用 `Wrap` 放置「播放全部」等 `FilledButton.tonal` / `OutlinedButton`；危险操作（清空记录、删除任务）必须二次确认。
- **分页**：列表底部使用 22px 线性加载指示；错误时显示「加载失败」+「重试」文字按钮，不改变上方已加载内容。
- **下载任务卡**：`Card`（1px 描边）内 72×42 缩略图 + 标题 / 状态 / 大小 + 任务操作图标（暂停 / 继续 / 重试 / 删除，全部带 tooltip），下方 4px `LinearProgressIndicator`；完成后右侧显示「播放」按钮。
- **导航与首页**：桌面侧边栏显示全部 6 个入口（首页 / 搜索 / 收藏夹 / 历史 / 下载 / 设置）；点击侧边导航会收起歌曲详情页 / 队列覆盖层并进入对应页面。移动底栏显示 5 个主要入口（首页 / 搜索 / 收藏夹 / 下载 / 设置），首页提供「历史」入口与使用提示，不再重复铺全部模块卡片。
- **收藏夹展示设置**：设置页登录后列出全部 Bilibili 收藏夹，使用 `SwitchListTile` 控制是否在主界面作为歌单展示；选择持久化到 SharedPreferences（`settings.hidden_favorite_folders`）。
- **Mini Player**：桌面端 420×200 小窗口，`Scaffold` 实底 `surface`；单行封面 50 + 标题 / 作者 + 右上「恢复完整窗口」；中部全宽进度条（可拖动）；底部居中 上一首 / 播放 40 / 下一首。不显示侧边栏与底部导航。
- **桌面设置**：设置页新增「桌面」分组（仅 Linux / Windows），包含「关闭窗口时最小化到托盘」「桌面通知」两个 `SwitchListTile`。
- **Android 通知**：使用 `drawable/ic_stat_music` 白色矢量通知图标；应用图标为强调色圆角底 + 白色波形。
