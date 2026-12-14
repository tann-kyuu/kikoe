# 项目管理与发布规范

> 适用：Kikoe 全周期开发与发布（当前版本 `0.1.0+13`）。维护者：项目负责人 / 发布 Agent。

## 1. 版本号规范

格式：`MAJOR.MINOR.PATCH[-(alpha|beta|rc).N]+BUILD`

| 部分 | 规则 |
| --- | --- |
| `MAJOR` | 首个公开稳定里程碑前保持 `0`；达到 `1.0.0` 后，仅在不兼容数据/重大架构变更时递增 |
| `MINOR` | 向下兼容的功能迭代、重要模块新增或较大体验升级时递增（如 `0.1.0` → `0.2.0`），并把 `PATCH` 归 `0` |
| `PATCH` | Bug 修复、性能优化、细节打磨或小步增量发布时递增（如 `0.1.0` → `0.1.1`） |
| `-(alpha\|beta\|rc).N` | 可选预发布阶段标识；`N` 为从 `1` 开始的正整数。正式分发版本**不带**该后缀（如 `0.1.0`、`0.1.1`、`0.2.0`） |
| `+BUILD` | **全局严格单调递增的正整数**（对应 Android `versionCode` 与 iOS `CFBundleVersion`）。每次对外发布或调整版本均须比上一版本 `+1`，**切换 `PATCH`、`MINOR`、`MAJOR` 或预发布阶段时绝对禁止重置为 `1`**（否则 Android 无法覆盖升级安装，报 `INSTALL_FAILED_VERSION_DOWNGRADE`） |

### 单一来源与守卫

- `pubspec.yaml` → `version: <version>+<build>`（如 `0.1.0+13`）
- `lib/core/constants.dart` → `AppInfo.version = '<version>'`（如 `'0.1.0'`）
- `CHANGELOG.md` → 对应的发布小节 `## [<version>] - YYYY-MM-DD`
- **禁止**在其他 Dart 源码或文档标题中硬编码当前版本号；UI 统一展示 `v${AppInfo.version}`（设置关于页可结合 `PackageInfo` 附加 `(<build>)`）。
- `test/version_consistency_test.dart` 会强制校验 `pubspec.yaml`、`AppInfo.version`、`+BUILD` 合法性以及 `CHANGELOG.md` 条目一致性。

### 何时推进版本号

- **日常开发阶段**：提交代码时将变更记录在 `CHANGELOG.md` 的 `## [Unreleased]` 下，不每次 commit 都改版本号；`CD APK` 会自动执行格式检查、静态分析、全量测试并构建可预览 APK。
- **准备发布阶段**：需要对外分发或阶段性收口时，推进版本号并收口 `[Unreleased]` 到 `## [<version>] - YYYY-MM-DD`，推送 `master` 验证 `CD APK`（测试 + 构建）绿灯成功后，打 Git Tag 触发自动 Release。

### 版本推进示例

| 场景 | 旧版本 | 新版本 | Git Tag | 说明 |
| --- | --- | --- | --- | --- |
| 脱离 Alpha 首个正式版 | `0.1.0-alpha.12+12` | `0.1.0+13` | `v0.1.0` | SemVer 中 `0.1.0-alpha.12 < 0.1.0`，`+BUILD` 从 `12` 增至 `13` |
| 补丁修复版 | `0.1.0+13` | `0.1.1+14` | `v0.1.1` | 缺陷修复 / 细节优化，`PATCH +1`、`BUILD +1` |
| 兼容功能版本 | `0.1.1+14` | `0.2.0+15` | `v0.2.0` | 新增功能里程碑，`MINOR +1`、`PATCH` 归 `0`、`BUILD +1` |
| 新里程碑先发预览 | `0.2.0+15` | `0.3.0-beta.1+16` | `v0.3.0-beta.1` | 带 `-beta.1` 后缀触发 GitHub Pre-release，`BUILD` 继续递增 |
| 同版本重打构建包 | `0.3.0-beta.1+16` | `0.3.0-beta.1+17` | —（不改 Tag） | 若不改版本名仅重打包，`BUILD +1` |
| 预览版转正式版 | `0.3.0-beta.1+17` | `0.3.0+18` | `v0.3.0` | 去掉预发布后缀，`BUILD +1` |

## 2. 分支与提交

- 主分支：`master`（始终保持分析、测试与构建全绿）。
- 功能/修复分支：`feat/<scope>-<short>`、`fix/<scope>-<short>`、`docs/<scope>-<short>`；完成后合并回 `master`。
- 提交信息：Conventional Commits，如
  `fix(download): validate Content-Range before appending`。
- 禁止提交：构建产物、截图、密钥、`android/key.properties`、本机路径。
- 一个提交只做一件事；重构与功能分开。

## 3. 质量门禁（DoD）

任何合并/发布必须满足：

1. `dart format --output=none --set-exit-if-changed lib test` → **0 变更**
2. `flutter analyze --no-fatal-infos` → **0 error / 0 warning**（Flutter 3.50+ 迁移提示为 info）
3. `flutter test` → **全部通过**（当前 **917 / 917** 用例，67 个测试文件）
4. 新增/修改持久化 → 有迁移说明与测试
5. 用户可见变化 → `CHANGELOG.md` 已更新
6. 无新增密钥/token；日志不含敏感信息
7. 关键路径手工冒烟：启动 → 首页 → 搜索 → 详情 → 播放 → 歌词 → 下载 → 资料库 →
   设置 → 备份导入导出（Android 模拟器/真机）
8. **文档已实时更新**：`AGENTS.md` / `README.md` / `CHANGELOG.md` / `docs/QA.md`
   以及受影响的 docs；版本号、测试数、APK 文件名/SHA256 与当前产物一致。
   **文档未更新视为本轮未完成。**

## 4. 发布流程（Tag 与 GitHub Release）

```bash
# 0) 推进版本并收口 CHANGELOG
#    同时更新 pubspec.yaml + lib/core/constants.dart + CHANGELOG.md + README/AGENTS/QA
flutter pub get

# 1) 本地质量门禁
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-fatal-infos
flutter test

# 2) 推送 master，等待 GitHub Actions 的 CD APK（测试 + 构建）通过
git push origin master

# 3) 打附注 Tag（格式 v<version>，不含 +BUILD）并推送触发 Release APK 流水线
git tag -a v0.1.0 -m "Release v0.1.0 (build 13)"
git push origin v0.1.0
```

发布包命名：`kikoe-<version>+<build>-<abi>.apk`（例如 `kikoe-0.1.0+13-arm64-v8a.apk`、`kikoe-0.1.0+13-armeabi-v7a.apk`、`kikoe-0.1.0+13-x86_64.apk`）及配套校验文件 `kikoe-<version>+<build>-<abi>.apk.sha256`。
使用 `--split-per-abi` 时，Flutter 会按 ABI 自动叠加 `versionCode` 偏移（`armeabi-v7a: 1000+build`、`arm64-v8a: 2000+build`、`x86_64: 4000+build`），保证可平滑覆盖升级旧包。
本地可归档至 `dist/`（已 gitignore）；发布说明由流水线自动从 `CHANGELOG.md` 对应章节提取并附加分架构选包表、构建指纹与签名状态。

### 签名

- 正式签名材料放在 `android/key.properties`（模板见 `android/key.properties.example`），
  与 keystore 一起放在仓库外；GitHub Actions 通过 secrets（`ANDROID_KEYSTORE_BASE64`、`ANDROID_STORE_PASSWORD`、`ANDROID_KEY_PASSWORD`、`ANDROID_KEY_ALIAS`）注入。
- 未提供 `key.properties` / secrets 时构建会退回 debug 签名，**只允许内部验证**，禁止作为正式签名包对外分发（不可与正式签名包覆盖安装）。
- 更换签名密钥会导致无法覆盖安装，正式发布前必须固定并备份。

### GitHub Actions 发布（`release.yml`）

`.github/workflows/release.yml` 支持两种触发方式：

1. **Tag 自动发布（推荐）**：推送 `v*` Tag（如 `v0.1.0`、`v0.2.0-beta.1`）自动触发；
2. **手动触发（`workflow_dispatch`）**：`version`、`build_number` 留空时自动读取 `pubspec.yaml`（填写时用于强校验），可通过 `create_release` 开关决定是否同时创建 GitHub Release。

流水线执行步骤：
1. 使用 **JDK 21**（AGP 9.3.x 运行要求）+ **Flutter 3.50.1**；
2. 校验 `pubspec.yaml` 符合 SemVer + 单调 `+BUILD` 规范、与 `AppInfo.version` 一致、若为 Tag 推送则与 `v<version>` 一致，且 `CHANGELOG.md` 存在 `## [<version>] - YYYY-MM-DD` 条目；
3. 执行 `flutter analyze --no-fatal-infos` 与 `flutter test --reporter github`；
4. 按可选 secrets 配置签名后执行 `flutter build apk --release --split-per-abi`，生成 `kikoe-<version>+<build>-<abi>.apk`（`arm64-v8a` / `armeabi-v7a` / `x86_64`）与对应 `.sha256`，上传 14 天保留期 Artifact；
5. 自动从 `CHANGELOG.md` 提取该版本更新日志，在推送 Tag（或手动开启 `create_release`）时自动创建/更新 **GitHub Release**（附加全部分架构 APK 与 `.sha256` 并在说明中生成选包校验表；版本号含 `-alpha` / `-beta` / `-rc` 时自动标记 Pre-release；未配置签名 secrets 时明确标注 Debug 签名警告）。

### GitHub Actions 自动 CD（`cd.yml`）

`.github/workflows/cd.yml`：推送到 `master`（忽略 `**.md` 与 `docs/**`）或手动触发时，
自动装配 **JDK 21** + **Flutter 3.50.1**，校验版本单一来源与 SemVer 格式后依次执行格式检查（advisory）、`flutter analyze --no-fatal-infos`、`flutter test --reporter github`；全部通过后才按可选
secrets 配置签名并执行 `flutter build apk --release --split-per-abi`，把全部分架构 `kikoe-<version>+<build>-<abi>.apk` 与 `.sha256` 上传为 artifact
（保留 14 天，artifact 名称 `kikoe-<version>+<build>-<short_sha>`）。测试失败即停止，不会产出新构建。独立 CI 工作流（`ci.yml`）已移除，PR 不再自动运行检查；质量门禁由 CD APK 与 Tag `v*` 的 Release APK 承担；未配置
签名 secrets 时为 debug 签名，仅限内部验证。

### GitHub Actions 自动 CD IPA（`cd-ipa.yml`）

`.github/workflows/cd-ipa.yml`：推送到 `master`（忽略 `**.md` 与 `docs/**`）或手动触发时，在 `macos-latest` 上使用 Flutter 3.50.1 执行 `flutter build ios --release --no-codesign`，按 `Payload/Runner.app` 结构把 `build/ios/iphoneos/Runner.app` 打包为 `kikoe-<version>+<build>-unsigned.ipa` 与 `.sha256`，上传为 artifact（保留 14 天）。**当前未配置 Apple 证书/描述文件：不签名、不创建 GitHub Release**；未签名 IPA 只能用于产物验证，或由本机/第三方工具重签后再安装。

首次在 macOS runner 上构建时，Flutter 3.50.1 会自动把 iOS 工程迁移到 iOS 15 部署目标并接入 SwiftPM 插件集成（发生在 runner 的临时工作区，不回写仓库）。iOS 真机验证仍未完成，详见 `docs/ROADMAP.md`。

## 5. QA 与缺陷分级

| 级别 | 定义 | 处理时限 |
| --- | --- | --- |
| P0 | 启动失败/崩溃/数据丢失/安全泄漏 | 立即修复，阻塞发布 |
| P1 | 核心功能不可用（播放、下载、同步、搜索） | 当前迭代修复 |
| P2 | 明显体验问题/性能问题/错误文案 | 下个迭代 |
| P3 | 细节优化、文案、样式 | 有空处理 |

QA 记录写入 `docs/QA.md`（追加轮次小节），必须包含：环境、版本、用例、结果、截图路径
（截图仅本地，不入库）、已知问题。

## 6. 文档维护（每轮强制）

**每个会话、每一轮实际修改后必须实时更新文档，不能留到以后补。**
`AGENTS.md` 是 Agent 第一入口与强制契约（见其 §0.1 / §9）。

| 变更 | 必须更新 |
| --- | --- |
| 任何一轮 | `AGENTS.md`（快照/历史/规则）、`CHANGELOG.md`、`docs/QA.md` |
| 用户可见功能/界面/配置 | `README.md` |
| 版本/发布 | `pubspec.yaml` + `lib/core/constants.dart`、`CHANGELOG.md`、`README.md`、`docs/QA.md` |
| 表结构/文档 scope | `docs/DB_SCHEMA.md` |
| 分层/启动/数据流/模块 | `docs/ARCHITECTURE.md` |
| 规范/检查单/设计规则 | `AGENTS.md` / `docs/CONVENTIONS.md` |
| 已知债务/计划 | `docs/ROADMAP.md` |
| 接口/第三方服务行为 | `docs/kikoeru-api.md` / `docs/asmrone-*.md` / `docs/asr-nonrealtime-api.md` |

- 代码、测试、文档、版本、APK 记录必须同一提交完成；历史文档追加不删除。
- 文档与代码不一致时，以代码为准并在同一提交修正文档。
- 每轮在 `docs/QA.md` 追加轮次小节，并同步测试总数、APK 构建信息、设备验收与限制。

## 7. 备份与恢复

- 应用内「导出数据」由 `BackupService` 生成 schema v2 JSON，覆盖：收藏 / 歌单 / 历史 / 标记 / 设置。
- 导入为合并语义（去重、不删除现有数据）；**不导入** `serverUrl` 与任何凭据字段。
- **有意不导出**：下载清单与 ASR 任务。它们引用设备本地绝对路径（音频、字幕），换机后无效；
  需要迁移时重新下载/重新生成，避免产生指向不存在文件的“已完成”记录。
- 数据库文件位置：`<support>/kikoe/kikoe.db`；重大数据变更必须提供 `_upgrade()` 迁移，禁止静默丢用户数据。
- 恢复流程：先升级应用（触发迁移），再导入 JSON；禁止手工替换数据库文件跨版本使用。
