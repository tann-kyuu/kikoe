// Android Release 打包配置与瘦身守卫：
// 1. Android 端使用系统 SQLite（sqflite），禁止将 sqlite3_flutter_libs 的
//    libsqlite3.so 打包进 APK；
// 2. CD 与 Tag Release 工作流必须使用 `--split-per-abi` 分架构构建，
//    并输出 arm64-v8a / armeabi-v7a / x86_64 三架构独立包。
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
}
