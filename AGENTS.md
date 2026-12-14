# AGENTS.md — Kikoe 项目手册与 Agent 工作规范

> **本文件是仓库内 Agent / 贡献者的第一入口。**
> 适用：所有参与 Kikoe 开发的 AI Agent 与人类维护者。
> 权威顺序：**代码与测试 > AGENTS.md > docs/** > 旧注释 / 历史文档。
> 发现文档与代码不一致时，以代码为准，并**在同一轮提交中修正文档**。

---

## 0. 本轮快照（每轮必须更新）

| 项目 | 当前值 |
| --- | --- |
| 应用名 | Kikoe（Kikoeru / ASMR One 非官方 Flutter 客户端） |
| 版本 | **`0.1.0+13`**（正式版 `0.1.0`，结束自 `0.1.0-alpha.12+12` 以来的停滞） |
| UI 语言 | 中文 |
| 主要平台 | Android；Windows / Linux 桌面可运行预览（无音频输出） |
| 技术栈 | Flutter 3.50.1 / Dart 3.14.0 / Material 3 / Provider / SQLite |
| 默认服务器 | `https://api.asmr.one`（可自建 Kikoeru） |
| 质量门禁 | `dart format --output=none --set-exit-if-changed lib test` 0 issue（242 文件）；`flutter analyze --no-fatal-infos` 0 error / 0 warning；`flutter test` **919 / 919 通过**（67 个测试文件；默认使用 `flutter_test` 内置字体，与 GitHub Actions 环境一致，无需双跑）；Kotlin 源码未改动 |
| 最近验证版本 | 本机已验证 `0.1.0+13` 分架构 Release APK 构建（`flutter build apk --release --split-per-abi`，debug 签名仅供本地校验，且已剔除冗余 `libsqlite3.so`）；本地归档历史旧包仍为 `dist/kikoe-0.1.0-alpha.12+12.apk`（gitignored） |
| APK 校验 | `app-arm64-v8a-release.apk` **23,782,832 bytes（22.68 MiB）** · SHA256 `58D7F21A7230756C7C009BB4AD965CC057E82F60B5BCB0EDB0732C1A987994F1`；`app-armeabi-v7a-release.apk` **22,058,154 bytes（21.04 MiB）** · SHA256 `123B66EB697B1170DC8AFA01E1434C7C2E6EDD2C9F958F71F35AE5E3EBDD4F53`；`app-x86_64-release.apk` **25,231,243 bytes（24.06 MiB）** · SHA256 `3F3266E43E3193DF59632DB7F0599852006A2C3FEB01EA8B53639A4D545568A6`（2026-12-07 本地 debug 签名验证包） |
| 文档更新时间 | 2026-12-14（独立 CI 工作流合并进 CD APK；新增 `.github/workflows/cd-ipa.yml` 在 macOS runner 构建未签名 IPA artifact；`flutter test` **919 / 919** 通过） |

### 0.1 文档更新契约（强制）

**每个会话、每一轮实际修改后，必须实时更新文档，不得留到“以后”或单独补文档。**
代码、测试、文档、版本、APK 记录属于同一个交付物。做不到时不得宣称本轮完成。

本轮必须检查并更新：

- `AGENTS.md`：本轮快照、架构/功能变化、规范变化、迭代历史。
- `README.md`：用户可见功能/配置/界面变化。
- `CHANGELOG.md`：该版本或 Unreleased 小节，写清行为变化与兼容性。
- `docs/QA.md`：验证项、测试用例数、APK 构建信息、设备验收、已知限制。
- 按改动类型同步：`docs/ARCHITECTURE.md`、`docs/DB_SCHEMA.md`、
  `docs/CONVENTIONS.md`、`docs/PROJECT_MANAGEMENT.md`、`docs/ROADMAP.md`。
- 文档中的版本号、测试总数、APK 文件名 / SHA256 / 构建时间必须与当前产物一致。
- 历史数据不要删，用追加轮次的方式保留可追溯性。

**DoD 增加一条：文档未更新 = 本轮未完成。**

---

## 1. 项目定位与边界

Kikoe 是 [Kikoeru](https://github.com/kikoeru-project/kikoeru-express) /
[ASMR One](https://asmr.one) 的**非官方移动客户端**：

- 只做浏览、搜索、详情、播放、下载、歌词/ASR、翻译与本地资料管理；
- 不提供、不存储、不分发任何音声内容；
- 与 Kikoeru / ASMR One 官方无隶属关系；
- 默认匿名可用；登录后才启用评分、收藏、账号歌单等能力；
- 不把 API Key / token / 服务器凭据写入仓库、日志、URL 或发布说明。

**产品语言**：中文；文案优先短、直接、无冗余灰字说明。
**设计语言**：Material 3 + 淡粉品牌色；大圆角卡片、轻描边、无重阴影。

### 1.1 已确认的设计决策（不可擅自回退）

| 决策 | 当前实现 | 原因 / 禁止事项 |
| --- | --- | --- |
| 品牌色 | 种子色 `#F8BBD0`，MD3 淡粉表面 + 深粉前景 | 曾尝试提高图标/主色饱和度，用户明确要求回退；不要再次全局提饱和 |
| API Key 输入 | 普通单行文本（可粘贴），登录密码才是密码框 | 密码框无法粘贴、体验差 |
| 文案密度 | 删除大面积灰字说明，状态放行尾 | 用户多次要求精简 |
| 渠道名称 | 用户可见统一 **Index** | 不再出现「哔哩哔哩 / B站」 |
| 模型尺寸 | chips 只显示 2B / 9B / 35B-A3B | 不显示「轻量 / 均衡 / 旗舰」营销词 |
| 首页搜索提示 | 仅「搜索」 | 不写长提示语 |
| 档案账号卡 | 用户名下显示服务器 Endpoint | 不显示「已登录 · 评分/收藏同步可用」 |
| 主题外观 | 标题一行、选项下一行，可换行 | 窄屏/大字体不得把标题挤成竖列 |
| 版本号 | SemVer 全阶段：`MAJOR.MINOR.PATCH[-(alpha\|beta\|rc).N]+BUILD`（当前 `0.1.0+13`）；`+BUILD` 全局严格单调递增；Tag `v<version>`；UI `v<version>` | 禁止切换阶段或大小版本时重置 `+BUILD`；不硬编码其它版本，不在 UI 显示重复/不规则版本串 |
| ASR 字幕 | 手动翻译整段一次；默认行长 48 单位 | 不退回 20 行一批；旧字幕不自动重排 |
| 图片翻译 | 与图片并列面板 | 不用遮挡图片的弹窗/BottomSheet |
| 界面图标 | Material Icons | 不引入 SVG/CupertinoIcons 混用 |

---

## 2. 快速开始与命令

```bash
flutter pub get
flutter analyze          # 必须 0 issue
flutter test             # 必须全绿
flutter run              # Android 模拟器/真机
flutter run -d windows   # 桌面 UI 预览（无音频）
flutter build apk --release --split-per-abi
# 产物：build/app/outputs/flutter-apk/app-{arm64-v8a,armeabi-v7a,x86_64}-release.apk
# 本地归档：dist/kikoe-<version>+<build>-<abi>.apk（dist/ 已 gitignore）
```

- Flutter **3.50.1** / Dart 3.14.0；Android compileSdk/targetSdk **36**、minSdk 24；JDK **21**（Gradle / AGP 9.3.x 运行要求，字节码目标 Java 17）。
- 修改版本必须同步 `pubspec.yaml`、`lib/core/constants.dart`（`AppInfo.version`）与 `CHANGELOG.md`（`## [<version>] - YYYY-MM-DD`）；
  `test/version_consistency_test.dart` 会校验。
- 不提交：APK、截图、`android/key.properties`、本机路径、任何 Key。
- 调试日志用 `debugPrint('[模块] ...')`，禁止 `print`。

---

## 3. 架构总览

依赖方向严格单向：

```
lib/ui  →  lib/state  →  lib/services + lib/data  →  lib/core
```

禁止反向依赖；禁止 UI 直接发 HTTP；禁止新增全局单例（DAO / 基础存储除外）。

### 3.1 目录职责

| 目录 | 职责 |
| --- | --- |
| `lib/core` | 常量、SQLite/DAO、本地 JSON store、安全存储、主题、字幕解析、格式化 |
| `lib/data` | API 门面 `KikoeruApi`、数据模型 `Work/Track/…` |
| `lib/services` | 下载、缓存、播放媒体解析、ASR、翻译、字幕、标签、标记、文件树 |
| `lib/state` | Provider 状态：设置/账号/搜索/下载/ASR/播放/歌单/评价 |
| `lib/ui` | 页面与组件；按 home / work / library / player / downloads / profile / settings / welcome / asr / translation 分模块 |
| `lib/app.dart` | 根组件：Provider 注入、主题、AppShell/播放页路由 |
| `lib/app_services.dart` | 构造期依赖容器（settings/auth/api/cache/stores） |

### 3.2 启动序列

```
main()
 ├─ WidgetsFlutterBinding.ensureInitialized()
 ├─ AppPaths.init()
 ├─ AppDatabase.open()            # SQLite v1 + 迁移；失败尽早暴露
 ├─ AudioServiceBootstrap.init()  # 失败降级为本地 handler
 ├─ AppServices.bootstrap()       # 设置/API/Auth/缓存/Store，只读本地
 ├─ runApp(KikoeApp)
 └─ auth.initialize() 异步网络校验；8s 超时降级匿名
```

首帧不得被网络/大文件阻塞。账户态变化通过 `notifyListeners` 渐进刷新。

### 3.3 状态与依赖注入

- 根组件一次性构造长生命周期对象，`MultiProvider.value` 注入。
- 页面用 `context.watch` / `Selector` 订阅；禁止在 build 内做 I/O。
- 异步后使用 `context` 必须 `mounted` 检查。
- 长任务（下载、ASR、翻译）必须可取消或允许离页；不得阻塞 UI 线程。
- 内存先行 + 异步落库；失败保留内存状态并重试。

### 3.4 关键状态

- `AppSettings`：所有设置（SharedPreferences 单 JSON）。
- `AuthState`：服务器、登录、token（安全存储）。
- `SearchState` / `WorkListController`：搜索、分页、请求竞态。
- `DownloadsState` + `DownloadEngine`：下载队列、manifest、续传。
- `AsrState` + `AsrFiletransService`：ASR 任务编排、LRC/SRT/meta/raw。
- `TranslationController`：多场景渠道、缓存、整段字幕翻译。
- `PlaybackController` 抽象 + `KikoPlaybackController`：播放、队列、A-B、睡眠模式；桌面模拟模式。
- `PlaybackListState` / `PlaylistState` / `ServerPlaylistsState`：本地文件顺序表 / 专门播放列表 / 账号歌单。
- `UserReviewsState`：账号评价 / 五档进度列表（收藏页数据源）。
- `MarkerStore`、`PersistentPlaylistStore`、`DedicatedPlaylistStore`。

---

## 4. 功能地图（当前版本）

### 4.1 首页 / 搜索
- 3 Tab：首页 / 资料库 / 档案；详情/设置/文档压在内部 Navigator，底栏 + 迷你播放器常驻；播放页根 Navigator 全屏。
- **返回键层级统一由 `lib/ui/navigation/app_back.dart` 定义**：根 Navigator 覆盖层（播放页 / 全屏图片预览 / 根级弹层）→ AppShell 内部页面（含页面自己的 PopScope）→ 非首页标签切回首页 → 首页退出；下层页面不得抢先处理返回。
- 首页单页集成搜索：提示语仅「搜索」；聚焦进入全屏预选；历史/标签/社团/声优联想、DSL 高级搜索、筛选面板。
- 信息流默认最新收录；数据源最新 / 热门 / 推荐可切换；排序字段合并升降序；随机排序固定 seed，下拉刷新重新随机；「随心听」= betterRandom 单条。
- 底部左右浮动玻璃胶囊（数据源/排序、随心听），不随滚动；搜索态隐藏。
- 卡片：无阴影、淡描边、12 圆角；编号+日期同一行共享最终字号、超大字号硬约束；社团灰字带图标；不展示评分/销量。

### 4.2 作品详情
- 常驻返回/更多浮层（滚动淡入），封面/标题/标签/操作行/文件列表同一滚动视图。
- 标签、社团、声优 pill 点击均回首页并以 `$tag:` / `$circle:` / `$va:` DSL 展示标准搜索结果页。
- 文件列表双模式：原始缩进树 / 专辑列表。
- 原始树：无引导线；≤3 层固定 30dp 缩进，>3 层相对缩进（每级 3×30/最深可见层，最深处恒 90dp），180ms 动画；音频副行显示合并字幕、**已有 ASR 字幕**、**已下载/下载中/失败**内联图标。
- 目录音频播放队列 = 所在目录全部直接音频；长按多选：建歌单/加入歌单/下载/生成 ASR。
- 文档查看器：干净标题行 + Scrollbar + 可选中正文；编码自动检测/手动切换；无「台本/文本文档·编码」副信息行。

### 4.3 资料库
- 收藏页范围 chips 同一行：我的评价 / 歌单 / 想听 / 在听 / 听过 / 重听 / 搁置。
- 收藏页 = 账号评价卡片流；歌单 = 服务端 `/api/playlist/*`，沿用收藏页样式；本地播放列表页只含本地专门播放列表。
- 历史 = 作品卡片流；底部浮动切换玻璃胶囊常驻。
- 字幕文件管理：进行中/已完成字幕、导出 LRC/SRT/JSON、编辑、导入替换、生效音频范围、删除。

### 4.4 播放
- audio_service + just_audio；通知栏/锁屏控制、通知栏歌词。
- 全屏播放页：跟随应用明暗模式（`PlayerColors` 自适应深/浅背景磨砂渐变、前景、控件与菜单配色）；竖屏以**播放列表页（左）｜封面页（中）｜歌词页（右）**横向无缝衔接滑动，沿用「封面 ±24dp 视差淡化 + 目标页跟手滑入淡入」过渡动画，底部固定主控/进度栏单实例不动且底部播放列表键随滑动进度平滑变色；封面页标题与单句歌词均左对齐，有歌词且纵向空间充裕时保持封面与标题紧密相邻并将多余留白主要分配给封面顶距（「封面 + 标题」整体适当下移、单句歌词区域保持紧凑不空旷），封面页歌词仅显示当前一句、在歌词区内上下居中、默认 `19sp / w700`（并可在「设置 → 歌词 → 封面歌词切换动画」开关向上淡出 3D 上仰翻及毛玻璃缓入渐模糊过渡）；所有播放器控制按钮（含迷你播放器）统一使用 `PlayerNoRippleButton` 禁用 Material 涟漪动画。横屏（`width > height && width >= 480`）面向手机全屏沉浸设计，无左上角返回键、安全边距避开摄像头挖孔与四角 R 角死区，左栏展示封面与底部进度条/主播放控制区（极窄左栏下自动等比 `scaleDown` 防溢出），右栏主区域顶部左对齐各级标题（与歌词文本左缘对齐）下方为独立配参的全屏滚动歌词（无歌词留白），最右侧一列顶部为三点「更多」（在开启调参入口时附带调参键）、底部为竖排次级功能按钮，队列模式保持左栏封面/控制区、右顶标题与右列三点/竖排功能按钮不变、仅将右栏歌词区替换为紧凑头栏 + `PlayerQueueList`；三点菜单新增「横屏模式 / 竖屏模式」开关（离开播放页自动恢复系统方向）。
- **横屏沉浸式系统栏**：仅在播放页处于横屏模式时隐藏状态栏与系统导航栏（边缘滑动可临时呼出），转回竖屏或退出播放页立即恢复；Android 侧由 `PlayerSystemUi` 经 `kikoe/system_ui` 通道在 `MainActivity` 中调用 `WindowInsetsControllerCompat`（兼容 targetSdk 36 edge-to-edge 与挖孔屏 `SHORT_EDGES`），其它页面保留状态栏。
- **合并声道（单声道）**：播放页右上角三点菜单提供「合并声道 / 关闭合并声道」选项，仅在开启时于次级控件行显示关闭按钮（无文字徽标、无底部 SnackBar 提示）；Android 侧通过本地覆写 `packages/just_audio` 中的 `MonoDownmixAudioProcessor` 在 ExoPlayer `AudioSink` 中实时对立体声做 `(L+R)/2` 等权平均，经 `kikoe/audio_channel` 通道即时切换；开关状态由 `AudioChannelStore` 按文件（`workId/trackKey`）持久化到 `audio_channel_preferences`，切歌/恢复队列时自动同步。
- **返回键**：播放页压在根 Navigator 上，系统返回只作用于播放页（竖屏先收起队列 → 歌词内部视图，横屏收起队列后直接退出播放页），绝不会把下面的 AppShell 页面弹出；竖屏顶栏返回 / 歌词页关闭按钮始终直接退出播放页。
- **下滑退出**：`AppRoutes.player` 使用 `opaque: false` 的非不透明路由；竖屏封面与横屏双栏页均支持下滑手势退出，页内跟手下滑时下层 AppShell 保持渲染，透出原界面而不是黑屏；下层交互由路由 `ModalBarrier` 拦截。**不得改回默认不透明路由**。
- 队列：长按拖动排序、更多菜单、左滑删除；无清空按钮；同作品不重复作品名。
- 标记：A-B 单击三态；长按保存或打开玻璃标记列表弹层（随深/浅模式）；进度条标记吸附。
- 睡眠模式：玻璃底部弹层（随深/浅模式），分钟数框 + 左右双箭头粗调（20 分钟）+ 加减号微调（5 分钟）/ 播完当前 / 关闭 / 淡出。
- 歌词与参数调参工作台：内嵌 VTT/LRC/SRT；ASR 歌词/译文切换；歌词页文本左缘与标题行严格对齐，默认当前句 `24.0sp / w600`、非当前句 `19.0sp / w500`、行高 `1.25`、句间垂直边距 `11.0dp`、自动跟随锚点 `0.44`、边界最小缩放 `0.92`；由 `LyricLineWrapper` 按标点小句作为整体自动换行（单小句超宽时回退常规换行），并按最大激活字体预计算断点；上下边界由 `LyricEdgeLine` / `RenderLyricEdgeLine` **以整句（单句）为单位**做左锚定缩小与淡化过渡；自由滑动时间戳采用零布局高度 `Positioned + FractionalTranslation` 浮放在句间上留白，**不参与行间距与滚动高度计算**，切回自动跟随时带过期保护与残余偏移二次收敛；**竖屏与横屏歌词持有各自独立的 `LyricStyleParams` 与滚动记忆 `Expando`**，横屏窄垂直视口采用更宽容默认边界参数（`edgeZoneRatio 0.10 / edgeZoneMaxHeight 36dp / edgeMinScale 0.95 / edgeMinOpacity 0.25`）及居中偏置判定（`edgeZone` 封顶 20% 视口高度、接近句中线度量且当前句保底 `minEdgeFactor 0.85`）。开启「设置 → 歌词 → 封面与歌词参数入口」（`AppSettings.lyricTunerEnabled`，默认关）后，竖屏封面/歌词顶栏与横屏右侧栏开放 `LyricDebugTunerOverlay`（独立置于页面下滑退出手势容器外防手势冲突），支持按**竖屏歌词 / 封面页 / 横屏布局 / 横屏歌词**四作用域实时调整全部布局与渲染参数，修改结果通过差分 JSON 持久保存至 `AppSettings.lyricRenderParams`（关闭入口后仍生效）。

### 4.5 ASR 歌词
- 双提供方：DashScope 非实时文件转写（默认）/ OpenAI 兼容。
- 上传来源：**同主文件名 MP3 优先**；**公开跨域 CDN 直链**直接交给 DashScope `file_urls`，跳过下载/压缩/OSS 上传；同源/私网不直传；直链立即失败可回退上传。
- 长句拆分：只用 API 强标点 / 静音 / 长度；逗号顿号不断行；行末 `。，、`（含 ASCII）去掉；默认 48 单位，短行合并。
- 保存 LRC/SRT/meta/raw gzip；主文件名共享；原始数据保留；字幕管理编辑/重拆分/范围。
- 手动翻译整段一次发送：LLM 整段 JSON；Index 方向可判定时 `Index-Nailong-2B` 整段 JSON；失败回退通用整段/逐行；Bing 也支持整段。
- 旧字幕不会自动重排；需重新拆分/重新翻译。

### 4.6 翻译
- 场景：标题、文件名、曲目列表名、台本/文档、歌词/字幕、图片。
- 渠道：LLM（OpenAI Chat Completions 兼容）、Bing 免费、Index 免费。
- 用户可见渠道名统一 **Index**；模型尺寸 chips 只显示 **2B / 9B / 35B-A3B**。
- 文档：整篇一次请求，不截断/不分块；Index 文档用 `Index-Nailong-2B`（262144 ctx；ja↔zh / en↔zh / zh↔ja / zh↔en 固定方向模板；其他语向回退普通模型）。
- 图片：内嵌并列面板，不是弹窗/底部弹层；模型尺寸统一在设置；无文字提示。
- 缓存按 场景+目标语言+模型+原文；失败回退原文。

### 4.7 下载 / 离线
- 按作品/曲目下载，并发限制、暂停/恢复/取消/重试、断点续传、磁盘预检、manifest 快照。
- 离线播放本地文件；存储管理（下载/音频缓存/歌词缓存分开统计与清理）。
- 导出/导入 JSON 备份：收藏/歌单/历史/标记/设置；不导出下载清单与 ASR 任务（本地绝对路径无意义）。

### 4.8 档案 / 设置 / 欢迎引导
- **欢迎引导（`WelcomePage`）**：全新安装（本地设置为空、安全存储无账号/服务器、SQLite 与本地 store 无历史数据）冷启动直接进入 5 步引导（`1 / 5 · 登录` → `2 / 5 · 外观与隐私` → `3 / 5 · 播放与下载` → `4 / 5 · AI 翻译` → `5 / 5 · ASR 歌词`）；升级老用户自动跳过。首屏以登录框为主体、不堆砌“免登录”小字说明、服务器选择置于登录框下方；支持账号登录或 ASMR One 游客登录（自动推进）及直接点「下一步」或「跳过」继续；四个设置分类各自独立成页，配顶部说明卡片与逐项功能介绍（所有 API Key 均为普通单行文本框）；底栏置于 `Scaffold.bottomNavigationBar`；支持从「设置 → 关于 → 欢迎引导」随时重开。
- 档案：紧凑账号卡（用户名 + **服务器 Endpoint** + 登录/退出）、四项统计、我的内容、数据、详细设置、版本页脚。
- 设置单页分组：账号与服务器 / 外观 / 播放 / 歌词 / 翻译 / 下载 / ASR / 存储 / 关于（含「欢迎引导」重开入口）；卡片 + 图标标题 + 细分割线；无大面积灰字。「歌词」分组已移除无效的「歌词字号」滑块与预览框，保留「歌词居中」、「封面歌词切换动画」与「封面与歌词参数入口」。
- 外观：主题模式 / 主题色采用**标题一行、选项下一行**；主题模式 ChoiceChip 可换行，主题色 Wrap 色点；支持「毛玻璃效果」开关（同步 `AppEffects.glassEnabledNotifier`）。
- API Key 输入：普通单行文本（可粘贴），不得用密码框；登录密码仍密码框。
- 版本：档案页脚 `v<version>`；关于页版本行 `v<version> (<build>)`；APK 命名 `kikoe-<version>+<build>-<abi>.apk`；Git Tag `v<version>`。

---

## 5. 数据、数据库与存储

### 5.1 SQLite（schema v1）

路径：`<应用支持目录>/kikoe/kikoe.db`，WAL。实现 `lib/core/db/app_database.dart`。

关系表：

| 表 | 用途 |
| --- | --- |
| `favorites` | 本地收藏 + 云端评分/进度同步状态 |
| `history` | 每作品最近播放进度 |
| `playlists` / `playlist_items` | 本地歌单 |
| `dedicated_playlists` / `dedicated_playlist_items` | 专门播放列表（关系表已建；部分仍走文档快照） |
| `markers` | 播放标记 |
| `search_history` | 搜索历史 |

文档表 `documents(scope TEXT PK, json TEXT, updated_at INTEGER)`，登记在
`docs/DB_SCHEMA.md`；新增 scope 必须同步文档并保证字符串全局唯一。
常见 scope：`downloads_index`、`download.manifest.<workId>`、`asr_tasks`、
`playback_state`、`persistent_playlist`、`dedicated_playlists`、`work_track_cache`、
`tag_catalog`、`translation_cache`、`translation_settings`、`collection_meta`、
`audio_channel_preferences`。

### 5.2 其他存储

| 类型 | 实现 |
| --- | --- |
| 设置 | SharedPreferences（单 JSON，`AppSettings`） |
| 凭据 | flutter_secure_storage（Keystore / Keychain） |
| 歌词/ASR | `AppPaths.lyrics`：LRC/SRT/meta/raw gzip |
| 音频缓存 / 下载 | `AppPaths.audioCache` / `downloads` + manifest |
| 临时文件 | `AppPaths.tmp/asr` 等，启动清理陈旧 `.part` |

### 5.3 迁移规则

1. `AppDatabase.schemaVersion` +1；
2. `_upgrade()` 增加 `if (oldVersion < N)` 迁移；
3. 更新 `docs/DB_SCHEMA.md` 与 `CHANGELOG.md`；
4. 增加旧库 → 新库迁移测试；
5. 正式版本升级禁止丢用户数据，schema 变更必须提供 `_upgrade()` 平滑迁移。

### 5.4 文件与 key

- 歌词 key = 主文件名归一化（`LyricKey.normalize`）：只在**最后一个点**之后、
  且后缀是可识别音频/字幕扩展名（`audioExtensions` / `subtitleExtensions`）时去掉；
  `foo.bar.mp3` → `foo.bar`，`foo.bar` 再归一化仍为 `foo.bar`（幂等，播放页与 ASR
  两侧算出的 key 必须一致）；同主文件名不同后缀共享；
- 旧版按 track hash / 错误截断 key（`foo.bar` 被记成 `foo`）存储的歌词，
  启动时由 `AsrState` 迁移（`LyricCache.migrateLegacyAsr` / `migrateAsrToken`）；
- 缓存 TTL：文件树 / 标签目录 7 天；
- 备份 schema v2 只含用户数据，不导入服务器地址/凭据。

---

## 6. API 与第三方服务

### 6.1 服务器

- 默认 `https://api.asmr.one`；支持自建 Kikoeru。
- 服务器类型：ASMR One（`/api/work/{id}`、`/api/tracks/{id}`）与通用 Kikoeru
  （`/api/works/{id}`、`/api/works/{id}/tracks`）。
- token 只走 `Authorization: Bearer`；**绝不拼 URL**。仅同源请求带 token
  （`authHeadersFor`），第三方 CDN 不带。
- 媒体地址用 `resolveMediaUrl`；播放/下载/封面/字幕统一鉴权策略。
- 详细端点见 `docs/kikoeru-api.md`、`docs/asmrone-endpoints.md`、
  `docs/asmrone-frontend-logic.md`。

### 6.2 翻译 Index

- Base：`https://index-translate.bilibili.com/v1`，OpenAI Chat Completions 兼容。
- 文本模型：`Index-Translate-2B / 9B / 35B-A3B`；默认 9B。
- 文档模型：`Index-Nailong-2B`（262144 ctx；固定方向模板；省略 max_tokens）。
- 字幕整段翻译：LLM/Index 整段一次；Index 方向可判定时 Nailong + JSON 数组提示词；
  失败回退通用整段 → 逐行。
- 用户可见名称统一 **Index**，不要写“哔哩哔哩 / B站”；模型选择不显示“轻量/均衡/旗舰”。

### 6.3 ASR

- DashScope 文件转写：getPolicy → 流式 multipart 上传 OSS → submit → poll → 下载结果；
  也可直接把公开 CDN URL 放入 `input.file_urls`（同源/私网不直传）。
- 上传源：同作品同主文件名 MP3 优先（即使 WAV 有直链）；否则原曲目公开直链；
  否则下载 → WAV 本地压缩 → 上传。
- 文件上限 2GB / 模型时长上限；轮询 6h 总超时、指数退避、连续错误上限。
- OpenAI 兼容 `/audio/transcriptions` 仍保留分段/并发。
- 详见 `docs/asr-nonrealtime-api.md`。

### 6.4 安全

- 仓库/构建产物不得含任何个人 Key；不提交 key.properties/keystore。
- 日志脱敏；不打印 token/Key/完整敏感 URL。
- 第三方服务无 SLA：失败必须可回退（原文/重试/提示），不得让 UI 崩溃。

---

## 7. UI / 界面设计

### 7.1 设计 token

- 主题：Material 3；品牌种子色 `#F8BBD0`（淡粉）；品牌填充用
  `AppTheme.brandFill` / `onBrandFill`，禁止页面硬编码粉色。
- 卡片大圆角 16 / 控件 12 / 小标签 6–8；设置卡片 18；档案/设置/服务器 AppBar 高斯模糊（详情返回行使用纯色渐变过渡，不使用 `BackdropFilter`）；玻璃参数统一收口 `AppGlass`（`lib/core/theme/glass.dart`），并受「设置 → 外观 → 毛玻璃效果」与系统「减少动态效果」降级控制。
- 表面：`AppSurfaces`；文字：`textTheme`；圆角：`AppRadius`；间距：`AppSpacing`。
- UI 图标：Material Icons（无 SVG / CupertinoIcons / 自绘图标字体）。
- 启动图标：Material Symbols earbuds，白色图形 + `#F8BBD0` 纯色背景，生成脚本
  `tool/generate_icons.py`，`launcher_icon_test` 守卫。

### 7.2 关键界面规范

- **首页卡片**：无阴影、淡描边、圆角 12；元信息同一行、超大字号硬约束；
  标签暗色模式提亮 + 细描边。
- **详情树**：无引导线；缩进/动画/分隔线规则见 §4.2；ASR/下载状态内联在副行，
  不贴右边缘；目录标题字重 w600 > 文件行 w500。
- **播放页**：随系统/设置自动切换深浅色模式（浅色采用模糊封面 + `surface` 柔和渐变遮罩，深色保留黑底渐变）；竖屏采用「播放列表（左）｜封面（中）｜歌词（右）」三页横向无缝滑动（封面 ±24dp 视差淡化 + 目标页跟手滑入淡入），底部固定控制栏单实例不动且播放列表键随进度平滑变色；封面页顶栏无标题、标题与单句大号歌词左对齐（单句歌词上下居中且切换动画可在设置中开关）；歌词页标题区无封面、歌词左缘与标题行齐平、按最大字体标点小句稳定换行、上下边界按视觉行单位缩小淡化、自由滑动时间置于行上方且所有纵向位置变化带平滑过渡；所有播放器控制按钮禁用 Material 涟漪。横屏面向手机全屏沉浸设计，无左上角返回键、左栏封面与底部进度/主控制区、右栏顶部左对齐各级标题（与歌词文本左缘对齐）及全屏滚动歌词、最右侧一列顶部三点「更多」+ 底部竖排功能按钮、左右留足摄像头挖孔与 R 角死区避让，无/有歌词共享同一双栏结构，队列仅替换右栏歌词区，并隐藏状态栏与系统导航栏；opaque 控件不整页重建。
  播放页路由保持 `opaque: false`（见 §4.4），下滑时下层界面必须可见。
- **返回键层级**：只作用于当前最上层页面（见 `lib/ui/navigation/app_back.dart` 与
  §4.1 / §4.4）；根 Navigator 覆盖层（播放页 / 全屏图片预览）先关闭，AppShell
  内部页面逐级返回，最后才切标签 / 退出。预测式返回动画已临时禁用：
  `AndroidManifest` 的 `android:enableOnBackInvokedCallback="false"` +
  Android 过渡使用 `ZoomPageTransitionsBuilder`，不得单独恢复其一。
- **弹层**：睡眠模式/标记/选择字幕/倍速与队列菜单统一玻璃底部弹层（`AppGlass.sheetSigma`
  24、顶部圆角 22，暗色黑 0.78 / 浅色 `surface` 0.84，关闭毛玻璃时回落高不透明遮罩），标记不再占满播放页。
- **设置**：主题模式/主题色等宽选项必须标题一行、选项另起一行并 Wrap；
  禁止塞 `ListTile.trailing` 导致窄屏竖排。
- **档案**：账号卡显示服务器 Endpoint，不显示“已登录 balabala”状态文案。
- **搜索**：首页搜索框提示仅「搜索」。
- **图片翻译**：并列面板，禁止遮挡图片的弹窗/BottomSheet。
- **无障碍**：图标按钮 tooltip/semanticLabel；文本缩放 1.3× 不溢出；对比度 ≥4.5:1。

---

## 8. 工程规范（必须遵守）

### 8.1 Dart / 文件

- 文件 snake_case；类 UpperCamelCase；变量 lowerCamelCase；私有 `_`。
- import：dart → flutter → 第三方 → 项目内相对路径；不得越出 `lib/`。
- 提交前 `dart format lib test`；禁止 `print`。
- 新增依赖需说明用途与许可证；图标只用 Material Icons。

### 8.2 状态/异步

- `ChangeNotifier` + 显式注入；高频局部用 Selector。
- 异步后 `mounted`；禁止 build 内 I/O。
- 写操作内存先行；失败日志 + 重试；禁止空 catch。
- 长任务支持取消/离页，不阻塞首帧。

### 8.3 错误

- 网络统一 `ApiException`；ASR/下载/翻译各自领域异常。
- UI 显示可读中文；可恢复错误提供重试；不可恢复说明原因与下一步。

### 8.4 测试

- 所有新增行为必须有测试；单元测试不联网，widget 测试用 `TestHarness`。
- widget 测试禁止真实数据库/网络 I/O；用 fake / `tester.runAsync`。
- 修 bug 先加回归测试；布局修复补窄屏/大字体场景。
- **测试不得依赖宿主机字体度量**：`loadTestFonts()` 默认使用 `flutter_test` 内置字体，与 CD（ubuntu-latest）环境完全一致，本地与 GitHub Actions 只需单次 `flutter test`（截图排查等场景可显式设置 `KIKOE_TEST_LOAD_FONTS=1` 或 `KIKOE_TEST_FONT=<path>`）；布局断言用相对度量或加宽行面，不要按某字体的绝对像素校准。
- 滚动到面板内控件时，给面板滚动容器加 `ValueKey` 并用 `find.descendant`
  定位它自己的 `Scrollable`；禁止 `find.byType(Scrollable).first/last` 猜顺序。
- 全量门禁：`flutter analyze` 0 issue；`flutter test` 全绿。
- 测试文件命名 `<module>_test.dart`；用例描述中文。

### 8.5 版本/发布

- 版本号格式为 `MAJOR.MINOR.PATCH[-(alpha|beta|rc).N]+BUILD`（正式版不带后缀），其中 `+BUILD` 对应 Android `versionCode` 必须**全局严格单调递增**、禁止跨版本重置为 `1`；改版须同步 `pubspec.yaml`、`AppInfo.version` 与 `CHANGELOG.md`，由 `test/version_consistency_test.dart` 守卫；UI 展示 `v<version>`。
- 日常开发变更记入 `CHANGELOG.md` 的 `## [Unreleased]`；发版时收口为 `## [<version>] - YYYY-MM-DD`，推送 `master` 待 `CD APK`（格式检查/静态分析/全量测试/构建）绿灯后打 `v<version>` 附注 Tag（不含 `+BUILD`），触发 `.github/workflows/release.yml` 自动创建 GitHub Release。
- 独立 `ci.yml` 已移除，质量门禁只在 `CD APK`（推送 master / 手动）与 `Release APK`（Tag / 手动）中执行；PR 不再自动运行检查，CD 测试失败即停止，不会进入构建。
- 发布 APK 命名 `kikoe-<version>+<build>-<abi>.apk`（`arm64-v8a` / `armeabi-v7a` / `x86_64`，配 `.sha256`），记录 SHA256/构建时间/Gradle 耗时。
- 未配置正式签名时 release 仅内部验证，禁止作为正式签名包对外分发。

### 8.6 变更纪律

- 一个提交一件事；重构与功能分开。
- 不提交构建产物/截图/密钥/本机路径。
- 不反弹已确认的设计决策；用户要求回退时保留历史记录并同步文档。
- 第三方 API 变更先查官方文档/实测，再写兼容与回退。

---

## 9. 每轮工作流（Agent 必须执行）

1. **读上下文**：`AGENTS.md` → `docs/ARCHITECTURE.md` → 相关模块 →
   `docs/CONVENTIONS.md` / `docs/QA.md` 最新节。
2. **改代码**：小步提交；修改持久化先看 DB 文档；修改 UI 先看设计规范。
3. **补测试**：新增行为/修复必须有回归；运行目标测试。
4. **跑门禁**：`flutter analyze`、`flutter test`；必要时设备冒烟。
5. **实时更新文档（强制）**：
   - `README.md` / `CHANGELOG.md` / `docs/QA.md` 必须更新；
   - `AGENTS.md` 快照与历史必须更新；
   - 架构/DB/规范/版本变化同步对应 docs；
   - 测试数、版本、APK hash、截图路径与当前一致。
6. **构建/验证**：需要交付时构建 release，安装到模拟器冒烟并截图到
   `docs/screenshots/`（gitignored，不提交）。
7. **提交**：文档与代码同一提交；提交信息 `feat(scope): ...` /
   `fix(scope): ...` / `docs: ...`。
8. **收尾检查**：`git status` 干净；`flutter analyze`/`flutter test` 绿；
   文档与版本一致。

> 如果本轮只改文档，也必须更新 `AGENTS.md` 快照时间与 `CHANGELOG.md` 的
> Documentation 小节，并核对版本/测试数。

---

## 10. 文档地图

| 文档 | 内容 | 更新触发 |
| --- | --- | --- |
| `AGENTS.md` | Agent 手册、架构/功能/规范/历史/文档契约 | 每轮 |
| `README.md` | 面向用户的功能、构建、Key 配置 | 用户可见变化 |
| `CHANGELOG.md` | 版本变更、兼容性 | 每轮 |
| `docs/QA.md` | 验收项、测试数量、APK/设备/截图/限制 | 每轮 |
| `docs/ARCHITECTURE.md` | 分层、启动、数据流、扩展点 | 架构/数据流变化 |
| `docs/DB_SCHEMA.md` | SQLite 表/文档 scope/迁移 | schema/scope 变化 |
| `docs/CONVENTIONS.md` | 编码/UI/测试规范 | 规范变化 |
| `docs/PROJECT_MANAGEMENT.md` | 版本/分支/发布/文档流程 | 流程/版本变化 |
| `docs/ROADMAP.md` | 技术债与计划 | 计划/债务变化 |
| `docs/kikoeru-api.md` 等 | 服务端接口调研 | 对接变化 |
| `docs/screenshots/` | 本地验收截图（gitignored） | 每轮设备验收 |

调研/API 文档（`kikoeru-api.md`、`asmrone-endpoints.md`、
`asmrone-frontend-logic.md`、`asr-nonrealtime-api.md`）保留原始实测数据；
若接口行为改变，同一提交更新对应文档，不删除历史 probe 文件。

---

## 11. 迭代历史（摘要，详细见 CHANGELOG / QA）

### 2026-11-04 · 工程地基（alpha.1–alpha.10）
- 从初版 Flutter 客户端到 SQLite 迁移、下载/ASR/播放可靠性、token 安全、
  备份、测试与发布流水线；版本 0.1.0-alpha.1 → alpha.10。
- 关键提交：`113da43` baseline → `8c1223f` 1.0.0 → `7c8ee74` alpha.2–10 工程重构。

### 2026-11-17～11-19 · 体验与功能迭代（build 10 阶段）
- `8e2d6e2` 详情双模式/设置重构/沉浸式队列/歌词动画。
- `22a05d1` ASR 改百炼非实时转写 + 语言标注/手动翻译。
- `f22dfe4` 对齐 ASMR One 首页排序 / 搜索 / 收藏评价进度。
- `5b5ec36` 首页热门推荐入流、收藏歌单语义、卡片流统一。
- `98ed7eb` ASR 主文件名归属、长句拆分、WAV 压缩、字幕管理。
- `250edb0` 首页随机刷新、底部浮动胶囊。
- `84dfa35` 设置/档案重做、播放睡眠/标记玻璃弹层、文档 Nailong、
  社团/声优搜索、深树自适应缩进。
- `cfc3c47` 回退图标/主色提饱和（保持淡粉）。
- `20f0378` ASR 行末标点/弱标点断行/默认 48/短行合并。
- `c5cf185` 字幕整段翻译、ASR 直链 + 同主文件名 MP3、详情 ASR/下载图标。

### 2026-11-19 · Alpha 0.1.0-alpha.11+11
- `e592aa7` API Key 普通文本框、主题选项上下布局、Index 通道命名、
  搜索提示「搜索」、档案 Endpoint、版本号规范、APK 规范命名。
- 当前质量：887 tests / 0 analyzer issue；APK
  `kikoe-0.1.0-alpha.11+11.apk`。

### 2026-11-24 · 文档整理
- 新增本 `AGENTS.md`；同步 README / ARCHITECTURE / DB_SCHEMA / CONVENTIONS /
  PROJECT_MANAGEMENT / ROADMAP / QA / CHANGELOG。
- 确立“每轮实时更新文档”的强制契约。

### 2026-11-24 · CI 测试可移植性修复
- 首次 CI（run `45416726600`）在 Unit & widget tests 失败 4 / 887：测试辅助
  `loadTestFonts()` 依赖宿主机 SimHei / Noto CJK 字体，Runner 无 CJK 字体后
  退化为方块测试字体，按具体字体度量校准的断言随之失败。
- 高级搜索 / 排序面板增加滚动 key、详情副行断言改用加宽行面、台本文档错误态
  改为可滚动；新增 `KIKOE_TEST_SKIP_FONTS` / `KIKOE_TEST_FONT`。
- 加载系统字体与无字体两种模式均通过（当时 887 / 887；并入 ASR 与返回键回归后 903 / 903）。

### 2026-11-24 · 修复 ASR 歌词主文件名点号切分
- `LyricKey.stemOf` 只在**最后一个点**之后、且后缀是可识别音频/字幕扩展名时去掉：
  `foo.bar.mp3` 的主文件名是 `foo.bar` 而不是 `foo`；归一化改为幂等，播放页与
  ASR 侧不再算出不同 key。
- 启动时按 `.asr.meta.json` 里的 `trackTitle` 重新规范化旧 key，并用
  `LyricCache.migrateAsrToken`（前缀精确匹配，含中文/空格 token）迁移
  `<workId>-<旧token>.asr.*`；修复 `foo` → `foo.bar` 迁移时前缀互相包含导致
  `foo.bar.bar` 的问题。
- 新增回归：`lyric_key_test`（点号主文件名 / 幂等）、`asr_subtitle_management_test`
  （点号保存读取 / 有任务与无任务两种重启迁移）、`player_page_test`
  （PlayerController 按展示名找到 `foo.bar` 的 ASR 歌词）。

### 2026-11-24 · Alpha 0.1.0-alpha.12+12（返回键层级 + 临时禁用预测式返回）
- 新增 `lib/ui/navigation/app_back.dart`：统一返回键层级（根 Navigator 覆盖层 →
  AppShell 内部 Navigator 页面 → 标签切回首页 → 退出应用）；AppShell 改为
  `maybePop` 委托，内部页面 / 首页搜索预选框的 PopScope 优先消费返回。
- 修复「从播放页 / 图片预览返回时先弹出下面页面」：根因是 Android 预测式返回
  手势按 observer 注册顺序派发，嵌套 Navigator 中压在顶层的详情页抢到手势。
- 临时禁用预测式（渐进式）返回动画：`AndroidManifest` 显式
  `enableOnBackInvokedCallback="false"`，主题 Android 过渡改回
  `ZoomPageTransitionsBuilder`。
- 播放页顶栏返回 / 歌词关闭键统一显式关闭根 Navigator 上的播放页；图片图集
  显式 `useRootNavigator: true`。
- 新增 `test/widget/back_navigation_test.dart`（10 用例）覆盖上述层级与配置守卫。
- **Android 16 / API 36 模拟器设备验收**（AVD `Medium_Phone_API_36.1`，1080×2400，
  手势导航）：系统返回手势逐级验证通过——详情上压播放页返回只关播放页、播放页
  队列返回只收队列、播放页返回留详情、详情返回回首页、首页返回退桌面、图集返回
  留详情；手势中无预测式缩放预览。并用 alpha.11 旧包复现原 bug（返回 #1 播放页
  仍在、下方详情被弹；返回 #2 落到首页跳过详情），A/B 对照成立。
- 当前质量：903 tests / 0 analyzer issue；APK
  `dist/kikoe-0.1.0-alpha.12+12.apk`（69,211,954 bytes，SHA256
  `7D5F4FFCAA9C7954C64029CDC06AC1738FA4C90FB7DD0C5912533E030E51F395`，
  2026-11-24 13:01:59 构建，Gradle 178.6s；合并清单已确认
  `enableOnBackInvokedCallback="false"`）。

### 2026-12-01 · 五步欢迎引导页（登录前置重构 + 四页独立设置）
- 新增 `lib/ui/welcome/welcome_page.dart` 与 `AppRoutes.welcome` / `openWelcome`：
  冷启动由 `buildKikoeInitialHome` 依据 `AppSettings.welcomeCompleted` 决定首页；
  「设置 → 关于 → 欢迎引导」走根 Navigator 重开。
  引导流转重构为 5 步（删去原介绍页）：
  1. `1 / 5 · 登录`：主登录框居中占主体，去除冗余“免登录”说明文案，服务器选择卡片
     置于登录框下方；
  2. `2 / 5 · 外观与隐私`、`3 / 5 · 播放与下载`、`4 / 5 · AI 翻译`、`5 / 5 · ASR 歌词`：
     每个设置分类独立一页，配顶部 `_StepHeroBanner` 与各设置项功能说明，所有 API Key
     保持普通单行文本输入与 `Index` / `2B`·`9B`·`35B-A3B` 规范。
- 新增老用户升级识别：`AppSettings.load()` 区分全新空设置（写 `welcomeCompleted = false`
  以防中途退出下次被跳过）与已有配置；`AppServices.bootstrap()` 额外检查 `AuthState` /
  `SecureStore` / `MarkerStore` / 歌单 store / `AppDatabase.hasUserData()` 避免老用户
  重装/无 prefs 时误弹欢迎页；备份导出/恢复排除 `welcomeCompleted`。
- 抽取共享组件与状态：`lib/ui/settings/server_account_section.dart`（`ServerAccountController`、
  `AuthStatusBanner`、`ServerSelectionCard`、`AccountLoginCard`，并修正空自定义地址下
  `isAsmrOne` 误判）；`lib/ui/settings/settings_widgets.dart`（`SettingsSectionCard`
  使用 `Material` 容器、`StackedSettingRow` 支持可选 `subtitle` 与 `Expanded` 标题、
  `_PlainTextInputDialog` 托管控制器生命周期）；`TranslationController`
  增加 `uniformTextProvider` / `setTextScenesProvider` / `flush`。
- 同步主分支 `332f913` 后全量验证（Flutter 3.50.1 / Dart 3.14.0）：`dart format`
  0 变更、`flutter analyze --no-fatal-infos --no-pub` 0 error / 0 warning、
  `flutter test --no-pub` 在默认字体与 `KIKOE_TEST_SKIP_FONTS=1` 两种模式下均 **914 / 914 全绿**
  （含 `welcome_page_test.dart` 8 用例与 `320×640 + 1.8×` 五步无溢出）。

### 2026-12-01 · 修复播放页下滑时黑屏（alpha.12 代码线，未重新打包）
- 现象：全屏播放页向下拖动时，播放页下方露出**纯黑背景**，看不到原本的首页 /
  详情页；松手回弹或路由关闭后才恢复。
- 根因：`AppRoutes.player` 的 `PageRouteBuilder` 默认 `opaque: true`，路由入场动画
  完成后 Overlay 会把下层 AppShell 移出舞台；页内跟手下滑（`AnimatedSlide`）期间
  还没有触发路由反向动画，所以下层根本没有被渲染，空白处即黑屏。
- 修复：播放页路由显式 `opaque: false`；下层 AppShell 在播放页打开期间保持渲染，
  下滑时透出原界面。路由自带 `ModalBarrier` 继续拦截下层点击/手势，
  `barrierColor` 仍为 null，不额外压暗。
- 回归：`test/widget/player_page_test.dart` 新增「真实播放页路由下滑过程中下层界面
  保持渲染（非黑屏）」：走 `AppRoutes.openPlayer` 真实路由，打开后与下划 100dp 时
  断言下层启动页仍在舞台（opaque 路由时该断言会失败），松手低于阈值回弹。
- 质量：在欢迎引导页主分支基础上 `flutter test` **915 / 915**（系统字体与
  `KIKOE_TEST_SKIP_FONTS=1` 两种模式均通过）；`flutter analyze --no-fatal-infos`
  0 error / 0 warning。版本保持 `0.1.0-alpha.12+12`，本轮未重新构建 APK；
  现有 alpha.12 APK 不包含本修复。

### 2026-12-01 · UI 布局、性能与一致性专项优化（alpha.12 代码线，未重新打包）
- **播放与重建隔离**：`PlaybackController` 拆分 `positionListenable` /
  `bufferedPositionListenable`（220ms 进度与缓冲不再触发整控制器通知）；
  `PlayerPage` 下滑退出改由局部 `_pageDrag` `ValueNotifier` + `ValueListenableBuilder`
  驱动，移除 `LayoutBuilder` 写 `_coverAreaHeight` 副作用，补充 `RepaintBoundary` 与切层
  `IgnorePointer`/`ExcludeFocus`；`MiniPlayer` 移除 `IntrinsicHeight`，改用固定高度与
  `Selector` + 跑马灯/进度条 `RepaintBoundary`。
- **玻璃效果与性能降级**：新增 `AppGlass` 设计 token 与 `GlassContainer.pill`，
  `AppEffects.glassEnabled` 升级为 `glassEnabledNotifier`，设置页外观分区新增
  「毛玻璃效果」开关（`AppSettings.enableGlassEffects`），与系统「减少动态效果」共同控制
  `BackdropFilter`；`AppShell` 底栏在不透明主体下移除无效模糊，改用半透明填充 + 顶边框；
  `LyricSourceSheet` 与队列菜单统一复用 `showPlayerGlassSheet`；播放页右上角更多菜单
  移除半透明全屏遮罩，菜单自身改用 `GlassContainer` 毛玻璃（降级回落不透明），
  前置小图标左对齐、文字居中对齐。
- **自适应布局与设计收敛**：`WorkSliverGrid` / `WorkGrid` 依据父约束宽度计算列数；
  首页搜索/词条/联想行、通用 pill 与播放进度时间行改用可变最小高度与 `1.8×` 无溢出；
  `CollectionPage` 浮动胶囊改由实测高度派生列表留白；`ProfilePage` 副标题移除 `FittedBox`
  改自然换行；详情顶栏加速淡入；首页词条与联想键增加类型前缀防止同名冲突。
- **清理与文档同步**：移除 `CategoryListPage`、`WorkLayout` / `WorkLayoutToggle` /
  `WorkRail`、`AppSpacing.radius*`；封面左右滑实验手势抽离为 `CoverScrubHost`；
  同步修正 §7.1 详情 AppBar 描述与各 docs 文档。
- **质量**：新增 `test/widget/work_grid_test.dart` 并扩充 9 份 widget 测试（+13 用例）；
  `dart format`、`flutter analyze --no-fatal-infos` 0 error/warning，
  `flutter test` 在系统字体与 `KIKOE_TEST_SKIP_FONTS=1` 两种模式下均 **928 / 928 全绿**。
  本轮未重新构建 APK，版本保持 `0.1.0-alpha.12+12`。

### 2026-12-01 · 测试流程优化与冗余用例精简
- **统一默认测试字体与 CI 一致**：`test/helpers/test_env.dart` 的 `loadTestFonts()` 默认不再加载宿主机大体积中文字体（仅在显式设置 `KIKOE_TEST_LOAD_FONTS=1` 或 `KIKOE_TEST_FONT=<path>` 时加载），消除本地与 CI 字体差异以及门禁双跑两遍 `flutter test` 的冗余。
- **消除测试真实阻塞等待**：`DownloadEngine` 增加 `@visibleForTesting debugRetryDelays`，`downloads_engine_test` 自动重试用例从 ~6.7s 降至 <0.1s；`settleRealAsync` 默认等待由 80ms 降至 20ms；`asr_subtitle_library_test` 将固定 30 轮 1050ms 空转改为按条件早退的 `drainUntil`。
- **合并碎片化测试文件与 CI 优化**：合并 8 个 1–5 用例的碎片化测试文件（`playback_source_state_test`、`audio_channel_store_test`、`app_services_test` → `state_test`；`asr_task_store_test` → `asr_state_test`；`translation_image_test` → `translation_image_panel_test`；`work_grid_test` → `work_card_test`；`detail_meta_search_test` → `work_detail_page_test`；`library_review_lists_test` → `collection_page_test`），测试文件从 73 精简至 **65**；新增 `dart_test.yaml`；CI/Release 工作流切换 `--reporter github`。
- **削减不必要/高度重叠测试项**：在保持全部核心业务与设计守卫覆盖的前提下，精简 `app_shell_test`、`settings_page_test`、`profile_page_test`、`work_card_test`、`work_cover_test`、`pill_segmented_test`、`home_search_test`、`player_page_test`、`detail_file_tree_test` 中的纯样式常量断言、空壳测试与重复多尺寸循环（932 → **882** 用例）。
- **质量**：`dart format --output=none --set-exit-if-changed lib test` 0 变更、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **882 / 882 全绿**。

### 2026-12-02 · 播放页横屏适配、浅色模式与横屏沉浸式系统栏
- **播放页浅色模式与玻璃弹层适配**：新增 `lib/ui/player/player_colors.dart`（`PlayerColors` 随 `Theme.of(context).brightness` 与 `ColorScheme` 切换背景占位、模糊封面渐变遮罩 `0.78 / 0.88 / 0.96`、前景文本/图标、控制按钮、全屏与预览歌词、队列与更多菜单配色），`PlayerPage` 同步更新 `AnnotatedRegion<SystemUiOverlayStyle>`；扩展 `AppGlass.sheetOverlayColor`（`sheetLightOverlayAlpha` 0.84 / `sheetLightFallbackAlpha` 0.96）与 `playerSheetTheme`，使睡眠模式、播放标记、选择字幕、队列菜单与倍速弹层均跟随深/浅模式。
- **播放页横屏双栏适配**：在 `width > height && width >= 480` 下自动切换分栏布局——无歌词左封面右标题+控制区、有歌词左封面+标题（`CustomMultiChildLayout` 真实封面比例分配）右全屏滚动歌词+控制区、队列模式左正在播放+控制区右完整 `PlayerQueueList`；补齐极矮（`tight`、`maxHeight < 460`）与极窄宽度下主控图标/间距紧凑收敛、`480×320 + 1.8×` 无溢出，以及短屏横屏弹层可滚动与系统返回层级（横屏无二级歌词层时收起队列后直接退出播放页，继续支持垂直下滑关闭）。
- **播放页横屏沉浸式系统栏**：新增 `lib/ui/player/player_system_ui.dart` 与 `MainActivity.kt` 的 `kikoe/system_ui` 原生通道（`WindowInsetsControllerCompat` 隐藏/恢复状态栏与系统导航栏，保留 `BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE` 与 Android 9–14 `SHORT_EDGES` 挖孔适配，且不破坏 Android 15/16 edge-to-edge）；仅在播放页处于横屏时生效，切回竖屏或退出播放页时立即恢复。
- **质量**：`test/theme_test.dart` 新增 `PlayerColors` 双模式对比度测试（6 → **7**），`player_sheets_test.dart` 扩充浅色玻璃与横屏短屏弹层用例（8 → **10**），`player_page_test.dart` 新增深浅双模式/横屏三分栏/极端 `480×320 + 1.8×`/系统返回与沉浸式系统栏用例（52 → **60**）；`dart format --output=none --set-exit-if-changed lib test` 0 变更、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **893 / 893 全绿**（65 文件）、`:app:compileDebugKotlin` 编译通过。

### 2026-12-05 · 播放页手机端横屏沉浸重构、更多菜单方向切换与 14px 溢出修复
- **手机端全屏沉浸横屏 chrome 优化**：横屏不再占用顶栏整行高度，移除左上角收起/返回键（通过垂直下滑、系统返回或三点菜单切回竖屏退出）；左栏展示封面与底部进度条/主控制区（`IconButton` 启用 `MaterialTapTargetSize.shrinkWrap` 防止 `480×320` 极端窄栏溢出），右栏主区顶部左对齐各级标题（`10dp` 左内边距与 `FullLyricsView` 歌词文本左缘对齐）、下方全屏展示歌词，最右侧一列顶部为三点「更多」、底部为竖排次级功能按钮（`_SecondaryActionsRow(direction: Axis.vertical)`），更多菜单位置同步贴合安全区下移；通过 `_landscapeSafeInsets` 基于 `media.padding` 与横向 `28dp`（紧宽 `20dp`）最小安全边距同时避开全面屏摄像头挖孔与四角 R 角死区，纵向边距压缩至 `8~14dp`。
- **横屏队列对齐默认界面**：移除横屏全宽 `_QueueTopBar`，横屏播放列表保留左栏封面/控制区、右栏顶部标题与右列三点/竖排功能按钮不变，仅将标题行下方的右栏歌词区替换为紧凑头栏（计数 / 播放模式 / 关闭）+ `PlayerQueueList(showHeader: false)`。
- **三点菜单方向切换 & 14px 溢出根治**：`PlayerSystemUi` 新增 `setPreferredLandscape` 封装，三点菜单新增「横屏模式 / 竖屏模式」入口，退出播放页自动恢复系统自动旋转；`_MainIconButton` 固定使用 `padding: EdgeInsets.zero` + `BoxConstraints.tightFor`，消除 `IconButton` 默认外边距叠加占位符宽在 `360×800`（`1080×2400 @ 3x`）标准手机竖屏导致的 `14px` 右侧溢出。
- **质量**：`player_page_test.dart` 补充 `360×800` / `320×720` 防溢出、无返回键/悬浮更多键/挖孔 R 角避让、仅右栏替换队列与三点菜单方向切换用例（60 → **62**）；`dart format --output=none --set-exit-if-changed lib test` 0 变更、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **895 / 895 全绿**（65 文件）。

### 2026-12-05 · 播放页竖屏三页无缝滑动、单句封面歌词与歌词排版动画重构
- **竖屏三页横向无缝衔接与平滑变色**：竖屏由局部 `AnimationController`（`0..2`）与手势驱动三页无缝横向滑动——左为播放列表页、中为封面页、右为歌词页；过渡沿用原封面 ↔ 歌词的「封面 ±24dp 视差交叉淡化 + 侧页跟手滑入淡入」风格；播放列表页顶栏移除「播放列表」标题字样仅保留收起按钮；底部进度条与主控行三页共享单实例不动，底部播放列表按键随滑动进度实时 `Color.lerp` 平滑变色（横屏队列切换同步平滑变色）；竖屏队列行禁用 `Dismissible` 左滑删除避免抢占切回封面手势；同时固定外层下滑退出 `GestureDetector` 拓扑结构（仅开关手势回调），避免切换队列/歌词时误重建 `Scaffold`、`PlayerBackground` 与横屏 `AnimatedSwitcher`。
- **封面页单句左对齐大号歌词、紧凑竖向间距与可开关切句动画**：`PlayerLyricsPreview` 改为仅展示当前一句歌词，采用与歌词页当前行一致的大号加粗样式（`19sp / w700`、`colors.foreground`）、在歌词区内上下居中并与左对齐的封面标题共享左缘；`_CoverPageLayout` 在有歌词且纵向空间充裕时保持封面与标题紧密相邻，以单句舒适高度为基准回收多余留白并主要分配给封面顶距，使「封面 + 标题」整体适当下移、避免高屏歌词区域过大过空，同时保持有/无歌词封面宽度一致与小屏零挤压；共用 `LyricLineWrapper` 标点小句换行规则；新增 `AppSettings.coverLyricTransition` 与「设置 → 歌词 → 封面歌词切换动画」开关（默认开启，切句时克制幅度的平滑位移 + 淡入淡出，淡出歌词向上移动附带 3D 向上仰翻透视效果，且在 `AppEffects.isGlassAvailable` 允许毛玻璃时通过 `ImageFiltered` 缓入式逐渐高斯模糊，关闭后即时切换）。
- **歌词页左对齐、非当前句字重增强、标点小句最大字号稳定换行、按行边界过渡、平滑纵移与切回零抽动定位**：新增 `lib/ui/player/lyric_line_wrapper.dart`（`LyricLineWrapper` + `LyricWrapCache`），按中/日/英标点分小句作为整体自动换行（单句超宽回退常规换行），统一按最大激活字号/字重预计算折行，消除播放态切换时的文本重排；`FullLyricsView` 清零左侧额外内边距（横屏同步移除 `10dp` 补偿），与标题行左缘齐平，并将非当前歌词与纯文本歌词字重由 `w500` 提升至 `w600`；通过 `Expando` 记忆每份歌词的已对齐滚动偏移与实测行高，配合首次进入/切词瞬时零动画落位（`Duration.zero` / `jumpTo`）与双向懒加载扫描，修复从封面页切回歌词页时歌词从顶部抽动滚回当前行的问题；移除 `ShaderMask`，新增 `LyricEdgeLine` / `RenderLyricEdgeLine` 以单个视觉行为单位在视口上下边界做左锚定缩小与淡化（smoothstep，滚动仅局部 `markNeedsPaint`）；自由滑动时将对应起始时间放在每句歌词上方，时间戳行、当前句进度条（`_SmoothCollapse`）与标题区（`AnimatedSize`）均带平滑上下位置过渡。
- **播放器控制按钮禁用 Material 涟漪**：新增 `PlayerNoRippleButton`（轻微缩放 + 透明度按压反馈），全面替换播放页顶栏、次级动作行、主控行、播放/暂停、队列操作与 `MiniPlayer` 按钮，播放页深/浅主题同步配置 `NoSplash.splashFactory`，歌词点击跳转改用无涟漪 `GestureDetector`。
- **质量**：新增 `test/lyric_line_wrapper_test.dart`（8 用例），扩充 `player_page_test.dart`（62 → **68**）、`settings_page_test.dart`（5 → **6**）与 `mini_player_test.dart`；`dart format --output=none --set-exit-if-changed lib test` 0 变更（239 文件）、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **910 / 910 全绿**（66 文件）。

### 2026-12-06 · 删除设置页无效「歌词字号」残留项并新增歌词页调试调参小窗口
- **清理设置页无效「歌词字号」残留**：移除 `AppSettings.lyricFontSize` 读写属性与「设置 → 歌词」卡片中已失效的「歌词字号」滑块及示例歌词预览框，旧本地 JSON 中残留键无害忽略。
- **歌词页调试模式临时可拖动调参小窗口**：新增 `lib/ui/player/lyric_debug_tuner.dart`（`LyricRenderParams`、`LyricDebugTuner` 与 `LyricDebugTunerOverlay`），严格限定仅 `kDebugMode` 生效（发布模式零渲染、零监听器）；在竖屏歌词页顶栏与横屏右侧工具栏增加调参入口（`Key('lyrics-debug-tune-toggle')`），打开可拖动、可折叠/半透明查看底层歌词的分标签浮动小窗口（排版 / 间距边界 / 透明时间 / 动画进度），覆盖当前/非当前句字号与字重/缩放比、行高、字间距、标点小句换行开关（`LyricLineWrapper`/`LyricWrapCache` 新增 `clauseWrap` 参数）、句间边距、标题下间距、列表留白与锚点、边缘缩放/淡化区参数、锁定预览滚动时间戳、透明度与进度条/动画时长等全部歌词渲染参数，支持一键复制格式化参数摘要与一键重置/单项复位。
- **质量**：更新 `state_test.dart` 与 `settings_page_test.dart` 守卫无效设置项已删除，`lyric_line_wrapper_test.dart` 补充 `clauseWrap: false` 断言，`player_page_test.dart` 新增全链路调试调参小窗口用例（68 → **69**）；`dart format --output=none --set-exit-if-changed lib test` 0 变更（240 文件）、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **911 / 911 全绿**（66 文件）。

### 2026-12-06 · 歌词新默认值、四项滚动与边界修复、开放设置控制的全播放页调参浮窗
- **参数模型重构与新默认值**：将 `LyricStyleParams` / `LyricRenderParams` 抽离至 `lib/state/lyric_render_params.dart`，应用新竖屏歌词默认值（`activeFontSize 24.0 / inactiveFontSize 19.0 / inactiveScale 1.000 / activeFontWeight w600 / inactiveFontWeight w500 / lineHeight 1.25 / cueVerticalPadding 11.0 / followAlignment 0.44 / edgeMinScale 0.92`），新增 `LyricStyleParams.landscapeDefaults`（`edgeZoneRatio 0.10 / edgeZoneMaxHeight 36.0 / edgeMinScale 0.95 / edgeMinOpacity 0.25`），并通过 `AppSettings.lyricTunerEnabled` + `AppSettings.lyricRenderParams` 差分 JSON 持久化支持在非调试构建中使用并在关闭入口后持久保留设置。
- **修复四项歌词渲染/动画问题**：自由滑动时间戳改为 `Positioned + FractionalTranslation` 零布局高度悬浮叠层（`collapseHeight: false`），不参与行间距与滚动高度计算且起滑手指相对位置不漂移；`LyricEdgeLine` 上收包裹整句歌词而非逐行包裹；`_performFollow` 与 `_animateEnsureVisible` 增加索引过期守卫及残余偏移二次平滑收敛，修复自由滚动 4 秒自动恢复未遵守 `followAlignment` 锚点的问题。
- **开放封面页与横屏模式参数调参 + 横屏宽容边界判定**：`LyricDebugTunerOverlay` 置于页面下滑退出手势容器外防冲突，支持**竖屏歌词 / 封面页 / 横屏布局 / 横屏歌词**四作用域实时调参（含「封面与歌词参数入口」设置开关、`PlayerCoverArea` / `_TrackHeading` / `PlayerLyricsPreview` 联动、`landscapeLyrics` 一键复制竖屏歌词参数、`edgeZoneMaxHeight` 下限放宽至 `8dp`、`edgeMinOpacity` 上限放宽至 `1.00`，以及极窄横屏左栏 `_MainControlsRow` 的 `FittedBox(scaleDown)` 防溢出）。`RenderLyricEdgeLine` 对横屏开启 `tolerant` 模式：限制上下过渡区最大占视口 `20%`、以 40% 趋近句中线度量边界距离，并为横屏跟随时当前句提供 `minEdgeFactor = 0.85` 清晰度保底。
- **质量**：扩充 `state_test.dart`（新增 `LyricStyleParams.landscapeDefaults`、独立 `landscapeLyrics` 与 `landscapeLayout` 持久化/统计/报告断言）与 `player_page_test.dart`（69 → **73** 用例，覆盖自由滚动锚点恢复、封面页全参数调参、横屏独立布局与歌词调参、`480×320` 全作用域无溢出与宽容边界过渡）；`dart format --output=none --set-exit-if-changed lib test` 0 变更（241 文件）、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **915 / 915 全绿**（66 文件）。

### 2026-12-06 · 版本号规范整理、0.1.0+13 推进与 CD/Release 流水线修复
- **脱离 Alpha 推进至 `0.1.0+13`**：结束自 2026-11-24 `0.1.0-alpha.12+12` 以来的停滞，按 SemVer 规则推进版本至 `0.1.0`（不含 `-alpha` 后缀），构建号顺延递增至 `+13` 以保持 Android `versionCode` 单调性；将 `CHANGELOG.md` 自 `alpha.12` 以来累积的 16 节 `[Unreleased]` 变更整理收口为 `## [0.1.0] - 2026-12-06`。
- **代码与测试守卫整理**：清理 `AppInfo.releaseName` / `AppInfo.displayVersion` 硬编码残留与 `test/utils_test.dart` 硬编码版本断言；重写 `test/version_consistency_test.dart`，解除 `0.1.0` / `Alpha` 前缀锁定，改为守卫全阶段 SemVer 格式（`MAJOR.MINOR.PATCH[-(alpha|beta|rc).N]+BUILD`）、`+BUILD` 正整数范围、`AppInfo.version` 与 `pubspec.yaml` 一致性及 `CHANGELOG.md` 对应日期条目。
- **修复 GitHub CD APK 构建并打通 Tag 自动 Release**：排查发现此前 `CD APK` 在 AGP `9.3.1` 升级后全部在 `:url_launcher_android:lintVitalAnalyzeRelease` 阶段因 `CommentDetector` 调用 JDK 21 API `List.removeLast()` 而崩溃（runner 仍为 JDK 17）；将 `.github/workflows/cd.yml` 与 `release.yml` 升级至 **JDK 21**，统一产物命名 `kikoe-<version>+<build>.apk` + `.sha256`，并改造 `release.yml` 支持推送 `v*` Git Tag 自动校验版本与 `CHANGELOG.md`、跑分析/测试、构建 APK、提取更新日志并创建/更新 GitHub Release（保留手动触发，本次不直接推送 tag）。
- **文档全景同步**：全面重写 `docs/PROJECT_MANAGEMENT.md` 版本号与 Tag/Release 规范（修正旧示例中 `+BUILD` 重置为 `+1` 会导致 Android 无法覆盖安装的缺陷），同步更新 `AGENTS.md`、`CONTRIBUTING.md`、`docs/CONVENTIONS.md`、`docs/ROADMAP.md`、`docs/ARCHITECTURE.md`、`docs/DB_SCHEMA.md`、`README.md`、`docs/QA.md` 与 `android/app/proguard-rules.pro`。
- **质量**：`dart format --output=none --set-exit-if-changed lib test` 0 变更（241 文件）、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **915 / 915 全绿**（66 文件）。

### 2026-12-07 · Release 分架构拆包与 Android 冗余 `libsqlite3.so` 清理
- **排除 Android 端冗余原生 SQLite 库**：Android 端 `AppDatabase` 使用系统自带 SQLite（`sqflite`），不走 `sqlite3_flutter_libs`；保留 `pubspec.yaml` 中的 `sqlite3_flutter_libs` 供 Windows / Linux / macOS 桌面端 FFI 使用，同时在 `android/build.gradle.kts` 排除 `eu.simonbinder:sqlite3-native-library` 传递依赖并在 `android/app/build.gradle.kts` 的 `packaging.jniLibs.excludes` 中排除 `**/libsqlite3.so`，每 ABI 减少 ~1.46 MiB（三架构共减少 ~4.39 MiB）。
- **分架构 Release 构建与流水线改造**：`.github/workflows/cd.yml` 与 `.github/workflows/release.yml` 改为执行 `flutter build apk --release --split-per-abi`，按 `arm64-v8a`、`armeabi-v7a`、`x86_64` 分别归档 `kikoe-<version>+<build>-<abi>.apk` 与 `.sha256`，并在 GitHub Release 正文中生成分架构安装说明与校验表（`versionCode` 由 Flutter 自动叠加 `1000/2000/4000 + build`，单调递增不阻塞覆盖升级）。
- **本地实测体积**：`app-arm64-v8a-release.apk` **22.68 MiB**（23,782,832 bytes）、`app-armeabi-v7a-release.apk` **21.04 MiB**（22,058,154 bytes）、`app-x86_64-release.apk` **24.06 MiB**（25,231,243 bytes），较原 70.84 MB（67.56 MiB）Fat APK 单包缩减 64%–69%，解包校验三个包内均不含 `libsqlite3.so`。
- **质量与守卫**：新增 `test/android_release_config_test.dart`（2 用例）守卫 Gradle 排除规则与 CD/Release 工作流分架构配置；`dart format --output=none --set-exit-if-changed lib test` 0 变更（242 文件）、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **917 / 917 全绿**（67 文件）。

### 2026-12-14 · 独立 CI 工作流合并进 CD APK（测试 + 构建一条流水线）
- **删除 `.github/workflows/ci.yml`**：`.github/workflows/cd.yml` 在版本校验后依次执行格式检查（advisory）、`flutter analyze --no-fatal-infos`、`flutter test --reporter github`，全部通过后才配置签名、执行 `flutter build apk --release --split-per-abi` 并上传 artifact；测试失败不会进入构建。PR 不再自动运行检查，质量门禁由推送 master / 手动触发的 CD APK 与 Tag `v*` 的 Release APK 承担。
- **守卫测试**：`test/android_release_config_test.dart` 新增第 3 个用例，断言 `ci.yml` 不存在且 CD 中 format → analyze → test → build 的顺序正确。
- **文档同步**：更新 `AGENTS.md`、`README.md`、`CHANGELOG.md`、`docs/QA.md`、`docs/PROJECT_MANAGEMENT.md`、`docs/ROADMAP.md`。
- **质量**：`dart format --output=none --set-exit-if-changed lib test` 0 变更（242 文件）、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **918 / 918 全绿**（67 文件）。

### 2026-12-14 · 未签名 iOS IPA 的 CD 流水线
- 新增 `.github/workflows/cd-ipa.yml`（`CD IPA`）：推送 master（忽略纯文档）或手动触发时，在 `macos-latest` 上以 Flutter 3.50.1 执行 `flutter build ios --release --no-codesign`，将 `build/ios/iphoneos/Runner.app` 按 `Payload/Runner.app` 结构打包为 `kikoe-<version>+<build>-unsigned.ipa` + `.sha256` 并上传 artifact（14 天）。未签名、不创建 GitHub Release、不写 `contents: write` 权限。
- `test/android_release_config_test.dart` 新增第 4 个用例守卫 `cd-ipa.yml` 的 macOS runner、`--no-codesign`、未签名命名、artifact 上传与无 Release 发布。
- 文档同步：`AGENTS.md`、`README.md`、`CHANGELOG.md`、`docs/QA.md`、`docs/PROJECT_MANAGEMENT.md`、`docs/ROADMAP.md`。
- 首次 GitHub Actions 实测（run `49315518909`，commit `0d8f381`）成功：`CD IPA` 在 `macos-latest` 上由 Flutter 自动迁移 iOS 工程并完成 `flutter build ios --release --no-codesign`（`Runner.app` 24.6MB），产出 `kikoe-0.1.0+13-unsigned.ipa` **10,399,834 bytes（9.9 MiB）**，SHA256 `8ccf713f508092d61d754975b503b88a31b253bad579ace144b0ef80de74c793`，artifact `kikoe-0.1.0+13-ipa-unsigned`（10,355,595 bytes，2026-12-28 过期）；未签名，未做真机安装。
- 质量：`dart format --output=none --set-exit-if-changed lib test` 0 变更（242 文件）、`flutter analyze --no-fatal-infos` 0 error / 0 warning、`flutter test` **919 / 919 全绿**（67 文件）。

---

## 12. 已知限制 / 技术债（不要误判为 bug）

- 桌面无音频输出，仅 UI/网络预览；播放控制器走模拟计时。
- iOS 工程完整但未真机验证后台音频/ATS/通知。
- 无 `integration_test` 端到端链路；回归以单元 + widget + 手工冒烟为主。
- 文档快照与关系表并存（下载队列/ASR 任务/专门播放列表部分仍是 JSON）。
- 第三方翻译/ASR 无 SLA；Index Nailong 仅部分语向；长字幕受输出 token 限制。
- ASR 直链提交成功后若 CDN 对阿里云不可达，任务会失败，当前不自动二次上传。
- 旧 ASR 字幕不会自动重排，需重新拆分/重新翻译。
- 未配置正式签名时 release APK 为 debug 签名，仅限本地验证。
- **预测式（渐进式）返回动画临时禁用**（Android 16 + targetSdk 36 默认开启）：
  根因是 Flutter 预测式返回手势按 observer 注册顺序派发，嵌套 Navigator 中
  压在播放页 / 全屏图片预览下方的页面会抢到手势。恢复条件：完成嵌套 Navigator
  的手势目标路由处理（手势只作用于根 Navigator 顶层路由），并同步移除
  `AndroidManifest` 开关与恢复 `PredictiveBackPageTransitionsBuilder`；
  恢复前需在 Android 16 真机复核（当前已在 API 36 模拟器完成 opt-out 与返回层级
  验收，并用 alpha.11 旧包复现原 bug 作 A/B 对照）。
- 截图仅本地 `docs/screenshots/`，不入库（可能含 R-18 封面）。

---

## 13. 快速定位

| 想改… | 看这里 |
| --- | --- |
| 首页/搜索 | `lib/ui/home/`、`lib/state/search_state.dart`、`work_list_controller.dart` |
| 详情/文件树 | `lib/ui/work/`、`lib/services/work/` |
| 播放/队列/歌词 | `lib/ui/player/`、`lib/state/playback/`、`lib/services/media/` |
| 返回键 / 路由层级 | `lib/ui/navigation/app_back.dart`、`app_routes.dart`、`lib/ui/shell/app_shell.dart` |
| ASR | `lib/state/asr_state.dart`、`lib/services/asr/`、`lib/ui/asr/` |
| 翻译 | `lib/services/translation/`、`lib/ui/translation/` |
| 下载/缓存 | `lib/services/download/`、`cache/`、`lib/state/downloads_state.dart` |
| 设置/主题/欢迎 | `lib/state/app_settings.dart`、`lib/ui/settings/`、`lib/ui/welcome/`、`lib/core/theme/` |
| 档案 | `lib/ui/profile/profile_page.dart` |
| DB | `lib/core/db/`、`docs/DB_SCHEMA.md` |
| 测试 harness | `test/helpers/test_app.dart`、`test/helpers/test_data.dart` |

> 最后核对：与本文件同提交的代码版本；任何不一致先修文档再继续开发。
