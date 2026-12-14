// Android Release 打包配置与瘦身守卫：
// 1. Android 端使用系统 SQLite（sqflite），禁止将 sqlite3_flutter_libs 的
//    libsqlite3.so 打包进 APK；
// 2. CD 与 Tag Release 工作流必须使用 `--split-per-abi` 分架构构建，
//    并输出 arm64-v8a / armeabi-v7a / x86_64 三架构独立包。
// 3. 独立 CI 工作流已合并进 CD：CD 先跑格式检查/静态分析/测试，再构建 APK。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android Gradle 构建排除冗余的 sqlite3 原生库', () {
    final rootGradle = File('android/build.gradle.kts');
    final appGradle = File('android/app/build.gradle.kts');
    expect(rootGradle.existsSync(), isTrue);
    expect(appGradle.existsSync(), isTrue);

    final rootText = rootGradle.readAsStringSync();
    expect(rootText, contains('eu.simonbinder'));
    expect(rootText, contains('sqlite3-native-library'));

    final appText = appGradle.readAsStringSync();
    expect(appText, contains('**/libsqlite3.so'));
  });

  test('CD 与 Release 工作流启用 --split-per-abi 并覆盖全部目标 ABI', () {
    for (final path in const [
      '.github/workflows/cd.yml',
      '.github/workflows/release.yml',
    ]) {
      final workflow = File(path);
      expect(workflow.existsSync(), isTrue, reason: '缺少工作流文件 $path');
      final text = workflow.readAsStringSync();
      expect(
        text,
        contains('flutter build apk --release --split-per-abi'),
        reason: '$path 必须启用 --split-per-abi 构建分架构 Release APK',
      );
      for (final abi in const ['arm64-v8a', 'armeabi-v7a', 'x86_64']) {
        expect(text, contains(abi), reason: '$path 缺少 $abi 产物处理');
      }
    }
  });

  test('独立 CI 工作流已移除，CD 在构建前执行静态分析与全部测试', () {
    expect(
      File('.github/workflows/ci.yml').existsSync(),
      isFalse,
      reason: 'CI 工作流已合并进 CD，不应再保留独立 ci.yml',
    );
    final text = File('.github/workflows/cd.yml').readAsStringSync();
    final formatIndex = text.indexOf(
      'dart format --output=none --set-exit-if-changed lib test',
    );
    final analyzeIndex = text.indexOf('flutter analyze --no-fatal-infos');
    final testIndex = text.indexOf('flutter test --reporter github');
    final buildIndex = text.indexOf(
      'flutter build apk --release --split-per-abi',
    );
    expect(formatIndex, greaterThan(0), reason: 'CD 缺少格式检查');
    expect(analyzeIndex, greaterThan(formatIndex), reason: 'CD 缺少静态分析');
    expect(testIndex, greaterThan(analyzeIndex), reason: 'CD 缺少单元/Widget 测试');
    expect(buildIndex, greaterThan(testIndex), reason: 'CD 必须在测试之后才构建 APK');
  });

  test('CD IPA 在 macOS 上构建未签名 IPA 且只上传 artifact', () {
    final workflow = File('.github/workflows/cd-ipa.yml');
    expect(
      workflow.existsSync(),
      isTrue,
      reason: '缺少 .github/workflows/cd-ipa.yml',
    );
    final text = workflow.readAsStringSync();
    expect(text, contains('runs-on: macos-latest'));
    expect(text, contains('flutter build ios --release --no-codesign'));
    expect(
      text,
      isNot(contains('flutter build ipa')),
      reason: '--no-codesign 时 Flutter 不会导出 IPA，需要自行打包',
    );
    expect(text, contains('Payload/Runner.app'));
    expect(text, contains('-unsigned.ipa'));
    expect(text, contains('actions/upload-artifact@v4'));
    expect(
      text,
      isNot(contains('gh release')),
      reason: '未签名 IPA 不应发布到 GitHub Release',
    );
    expect(text, isNot(contains('contents: write')));
  });
}
