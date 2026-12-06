import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kikoe/core/constants.dart';

/// 版本号单一来源与格式守卫。
///
/// 规范见 `docs/PROJECT_MANAGEMENT.md`：
/// - 格式为 `MAJOR.MINOR.PATCH[-(alpha|beta|rc).N]+BUILD`
/// - 修改版本时必须同步 `pubspec.yaml`、`AppInfo.version` 与 `CHANGELOG.md`
void main() {
  final semverPattern = RegExp(
    r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(alpha|beta|rc)\.[1-9]\d*)?$',
  );
  final buildPattern = RegExp(r'^[1-9]\d*$');

  test('pubspec 版本、AppInfo.version 与 CHANGELOG 保持一致且符合 SemVer 规范', () {
    final pubspec = File('pubspec.yaml');
    expect(pubspec.existsSync(), isTrue, reason: '应在项目根目录运行测试');
    final match = RegExp(
      r'^version:\s*([^\s#]+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec.readAsStringSync());
    expect(match, isNotNull, reason: 'pubspec.yaml 缺少 version 字段');

    final declared = match!.group(1)!;
    final parts = declared.split('+');
    expect(parts.length, 2, reason: '必须以 MAJOR.MINOR.PATCH[...]+BUILD 格式声明');

    final versionName = parts[0];
    final buildNumberRaw = parts[1];
    expect(versionName, AppInfo.version);
    expect(versionName, matches(semverPattern));
    expect(buildNumberRaw, matches(buildPattern));

    final buildNumber = int.parse(buildNumberRaw);
    expect(
      buildNumber,
      inInclusiveRange(1, 2100000000),
      reason: 'Android versionCode 必须为单调递增正整数且不超过平台上限',
    );

    final changelog = File('CHANGELOG.md');
    expect(changelog.existsSync(), isTrue, reason: '缺少 CHANGELOG.md');
    final changelogPattern = RegExp(
      '^## \\[${RegExp.escape(AppInfo.version)}\\] - \\d{4}-\\d{2}-\\d{2}',
      multiLine: true,
    );
    expect(
      changelogPattern.hasMatch(changelog.readAsStringSync()),
      isTrue,
      reason: 'CHANGELOG.md 必须包含当前版本 [${AppInfo.version}] 的发布日期条目',
    );
  });

  test('SemVer 全阶段版本格式守卫覆盖正式版与预发布阶段', () {
    const valid = [
      '0.1.0',
      '0.1.1',
      '0.2.0',
      '1.0.0',
      '0.2.0-alpha.1',
      '0.2.0-beta.2',
      '1.0.0-rc.1',
    ];
    for (final candidate in valid) {
      expect(
        semverPattern.hasMatch(candidate),
        isTrue,
        reason: '$candidate 应符合版本规范',
      );
    }

    const invalid = [
      '0.1.0-alpha.0',
      '0.1.0-alpha',
      '0.1.0-preview.1',
      '01.0.0',
      '0.01.0',
      '0.1.0+1',
      'v0.1.0',
    ];
    for (final candidate in invalid) {
      expect(
        semverPattern.hasMatch(candidate),
        isFalse,
        reason: '$candidate 不应通过版本格式校验',
      );
    }
  });
}
