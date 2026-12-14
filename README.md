<div align="center">

<img src="assets/icon/app_icon.png" width="112" height="112" alt="Kikoe Icon" />

# Kikoe

**非官方 [Kikoeru](https://github.com/kikoeru-project/kikoeru-express) / [ASMR One](https://asmr.one) 移动客户端**

[![Version](https://img.shields.io/badge/Version-0.1.0-F8BBD0?style=flat-square&labelColor=333333)](CHANGELOG.md)
[![Status](https://img.shields.io/badge/Status-%E7%A7%AF%E6%9E%81%E5%BC%80%E5%8F%91%E4%B8%AD-EC407A?style=flat-square&labelColor=333333)](docs/ROADMAP.md)
[![Flutter](https://img.shields.io/badge/Flutter-3.50.1-02569B?style=flat-square&logo=flutter&logoColor=white&labelColor=333333)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.14.0-0175C2?style=flat-square&logo=dart&logoColor=white&labelColor=333333)](https://dart.dev)
[![Platform](https://img.shields.io/badge/Platform-Android%20-3DDC84?style=flat-square&logo=android&logoColor=white&labelColor=333333)](CONTRIBUTING.md)
[![UI](https://img.shields.io/badge/UI-Material%203-757575?style=flat-square&logo=materialdesign&logoColor=white&labelColor=333333)](https://m3.material.io)

</div>

> **免责声明**：Kikoe 仅提供音声作品的浏览、搜索、播放、下载、字幕/ASR 转写、翻译与本地资料管理能力，**不提供、不存储、不分发任何音声内容**，与 Kikoeru / ASMR One 官方无隶属关系。

- **支持平台**：Android、*iOS (计划中)、HarmonyOS（计划中）*
- **默认服务器**：`https://api.asmr.one`，支持切换或连接任意自建 Kikoeru 服务器，*计划添加本地导入作品*

---

## 核心功能

### 浏览与搜索
- **首页集成搜索**：聚焦展开全屏搜索面板，支持搜索历史、标签 / 社团 / 声优联想以及评分、销量、时长、年龄分级、仅中文字幕等高级筛选。

### 作品详情与文档
- **文件列表双模式**：
  - **原始目录**：层次清晰，布局自适应。
  - **专辑模式**：默认曲目列表与自定义分组展示。
- **文档查看器**：自动检测文档字符编码并切换，自动翻译。

### 播放与歌词
- **后台播放**：基于 `audio_service` 与 `just_audio`，支持通知栏 / 锁屏媒体控制与通知栏歌词。
- **全屏播放页**：
  - **深 / 浅双模式**：跟随应用主题自动切换沉浸式暗色与柔和浅色磨砂渐变界面，底部毛玻璃工具弹层与更多菜单同步适配。
  - **实用工具**：睡眠模式（自定义时长 / 播完当前 / 淡出）、A-B 区间循环、播放标记点（进度条吸附与导出）、播放队列、合并声道。
  - **自定义歌词呈现**：可以自行交互式调整布局参数，让歌词呈现更满足你的审美。

### 字幕与 ASR 语音转写
- **多格式字幕**：自动识别并解析 VTT / LRC / SRT，支持 LRC 与 VTT 互转及本地缓存。
- **ASR 自动字幕**：支持**阿里云百炼非实时文件转写**（默认，单文件最长 12 小时 / 2GB），未来将支持更多 ASR 提供商与本地 ASR 模型。

### AI 多场景翻译与图片翻译
- **全场景自动翻译**：各场景翻译全适配，全自动无感。
- **多渠道选择**：同时具有 `Bing` 和 `Index-Translate` 开箱即用翻译与 LLM API 高质量翻译。

### 下载、离线与资料库
- **可靠下载**：按作品或曲目下载音频与字幕，支持并发限制、断点续传、超时重试、磁盘空间预检与离线播放（manifest 快照）。
- **资料库**：整合账号「我的评价 / 歌单 / 收听进度」、本地「专门播放列表」与「播放历史」，并支持收藏、歌单、历史、标记与设置的 JSON 备份导入导出。

### 外观与引导
- **Material 3 设计**：浅色 / 深色模式、自定义主题色、毛玻璃效果。
- **歌词页**：滚动歌词呈现，纵深关系、平滑动画，可自定义呈现参数。

---

## 快速上手

### 1. 连接服务器与登录
- 应用默认连接 `https://api.asmr.one`。
- 可在首次启动引导第 1 步或「设置 → 账号与服务器」切换预设服务器（ASMR One / ASMR 200）或填写自建 Kikoeru 地址。
- 登录后可同步评价、收藏进度与账号歌单；账号凭据仅保存在本机系统安全存储（Android Keystore / iOS Keychain）。

### 2. 配置可选第三方服务

- **AI 翻译 / 图片翻译**（「设置 → 翻译」）：
  - `Bing` 与 `Index` **免费**通道开箱即用。
  - `LLM` 通道支持任意 OpenAI Chat Completions 兼容接口（填写 Endpoint、模型与 API Key 即可），**翻译效果更好**。
- **ASR 语音转写**（「设置 → ASR」）：
  - **阿里云百炼**：在百炼控制台获取 API Key 后填入，选择模型与识别语言。
  - 本地自动后处理字幕分句与标点，*未来版本将使用LLM进行更合理的分句和修正*
  - 配置完成后，可在作品详情长按音频或播放页字幕面板触发生成。
- **本地推理 & 免费渠道**
  - *计划在未来版本中引入本地 `OCR`、`ASR` 小模型，满足基本需求*。
  - 翻译已添加 `Bing` 和 `Index-Translate` 免费 API，可直接自由使用。 

---

## 构建

本地运行与验证的最小命令：

```bash
flutter pub get
flutter run                                # Android 真机 / 模拟器
flutter run -d windows                     # Windows 桌面预览
flutter build apk --release --split-per-abi # 分架构 Release APK
flutter analyze --no-fatal-infos
flutter test
```

> **安装包选择**：Release 产物按 CPU 架构拆分发布，主流 64 位 Android 手机请选择 `arm64-v8a`，旧款 32 位设备选择 `armeabi-v7a`，Android 模拟器 / x86_64 设备选择 `x86_64`。

质量门禁已合并进 `CD APK`：推送 `master`（或手动触发）会依次执行格式检查（advisory）、静态分析、全量测试，全部通过后才构建分架构 Release APK 并上传 artifact；独立 CI 工作流已移除，PR 不再自动运行检查。

未签名 iOS IPA 由 `CD IPA` 流水线在 macOS runner 上构建：先执行 `flutter build ios --release --no-codesign`，再把 `Runner.app` 按 `Payload/Runner.app` 结构打包为 `kikoe-<version>+<build>-unsigned.ipa`，作为 14 天保留的 GitHub Actions artifact 上传。当前没有 Apple 签名材料，IPA 未签名、不能直接安装，也不会自动发布到 GitHub Release；需要自行用开发者证书重签（或后续给流水线补签名 secrets）。

完整的开发环境要求、Release 签名打包、测试门禁、分支与提交规范以及 PR 清单，请阅读 **[构建与贡献指南 (CONTRIBUTING.md)](CONTRIBUTING.md)**。

---
## TODO

- [ ] 添加 `iOS` 支持
- [ ] 添加 `HarmonyOS` 支持
- [ ] 添加可选 `SenseVoiceSmall` 本地模型 ASR
- [ ] 使用 LLM Agent 流程优化 ASR 结果后处理流程
- [ ] 添加时长统计
- [ ] 适配预见式返回手势
- [ ] TTS 翻配
- [ ] 支持本地音声导入
- [ ] 直接使用 DLSite 列表

## 已知限制

- **自建服务器差异**：不同 Kikoeru 分叉的接口字段与鉴权方式可能存在差异，客户端已做常见兼容回退，但无法保证覆盖全部自定义部署。

---

## 相关文档

| 文档 | 说明 |
| --- | --- |
| [CONTRIBUTING.md](CONTRIBUTING.md) | 环境搭建、构建签名、测试门禁与贡献规范 |
| [AGENTS.md](AGENTS.md) | 项目全景手册、设计决策与 Agent 工作规范 |
| [CHANGELOG.md](CHANGELOG.md) | 版本变更记录 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 系统架构与模块分层 |
| [docs/CONVENTIONS.md](docs/CONVENTIONS.md) | Dart 编码、状态管理与 UI 细则 |
| [docs/DB_SCHEMA.md](docs/DB_SCHEMA.md) | SQLite 表结构与文档 scope 登记 |
| [docs/PROJECT_MANAGEMENT.md](docs/PROJECT_MANAGEMENT.md) | 版本号规则、Tag/Release 流程与 CI/CD |
| [docs/QA.md](docs/QA.md) | 测试矩阵、验收记录与构建校验 |
| [docs/ROADMAP.md](docs/ROADMAP.md) | 功能规划与路线图 |

---

## 贡献

欢迎通过 `Issue` 和 `Pull Requests` 向我们提供漏洞信息、功能建议和代码补丁！

参考 [贡献指南](CONTRIBUTING.md)

## 致谢

感谢以下项目与开源仓库为 Kikoe 提供的生态、协议与核心基础设施支持：

- [kikoeru-project/kikoeru-express](https://github.com/kikoeru-project/kikoeru-express) — Kikoeru 开源音声服务端实现
- [ASMR One](https://asmr.one) — 默认兼容的音声服务平台
- [flutter/flutter](https://github.com/flutter/flutter) — 跨平台应用框架与 Material 3 组件库
- [ryanheise/just_audio](https://github.com/ryanheise/just_audio) & [ryanheise/audio_service](https://github.com/ryanheise/audio_service) — 音频播放引擎与后台媒体控制支持
- [google/material-design-icons](https://github.com/google/material-design-icons) — UI 图标与 Material Symbols 启动图标来源