import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kikoe/ui/player/lyric_line_wrapper.dart';

void main() {
  group('LyricLineWrapper.splitClauses', () {
    test('按中/日/英标点切分小句并保留标点、收尾引号与尾随空格', () {
      expect(LyricLineWrapper.splitClauses('夜里下起了小雨，街道安静得只剩下雨声。'), [
        '夜里下起了小雨，',
        '街道安静得只剩下雨声。',
      ]);
      expect(LyricLineWrapper.splitClauses('“欢迎光临，今天想喝点什么呢？”'), [
        '“欢迎光临，',
        '今天想喝点什么呢？”',
      ]);
      expect(LyricLineWrapper.splitClauses('ねえ、こっち向いて…もう、恥ずかしいの？'), [
        'ねえ、',
        'こっち向いて…',
        'もう、',
        '恥ずかしいの？',
      ]);
      expect(LyricLineWrapper.splitClauses('Hello, world! How are you?'), [
        'Hello, ',
        'world! ',
        'How are you?',
      ]);
    });

    test('处理连续标点、前导省略号、全角空格与数字内符号', () {
      expect(LyricLineWrapper.splitClauses('……那个，真的吗？！太好了！'), [
        '……那个，',
        '真的吗？！',
        '太好了！',
      ]);
      expect(LyricLineWrapper.splitClauses('现在是 12:30，一共 1,000 日元，约 3.14 秒。'), [
        '现在是 12:30，',
        '一共 1,000 日元，',
        '约 3.14 秒。',
      ]);
      expect(LyricLineWrapper.splitClauses('ゆっくりしてね\u3000もう大丈夫だよ'), [
        'ゆっくりしてね\u3000',
        'もう大丈夫だよ',
      ]);
      expect(LyricLineWrapper.splitClauses('「おはよう」今日もいい天気だね'), [
        '「おはよう」',
        '今日もいい天気だね',
      ]);
    });
  });

  group('LyricLineWrapper.wrap', () {
    const activeStyle = TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w700,
      height: 1.4,
    );
    const inactiveStyle = TextStyle(
      fontSize: 17.5,
      fontWeight: FontWeight.w500,
      height: 1.4,
    );

    double measureWidth(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: double.infinity);
      final width = painter.width;
      painter.dispose();
      return width;
    }

    test('优先将标点小句作为整体换行，不从小句中间截断', () {
      const text = '夜里下起了小雨，街道安静得只剩下雨声。';
      final clause1Width = measureWidth('夜里下起了小雨，', activeStyle);
      final clause2Width = measureWidth('街道安静得只剩下雨声。', activeStyle);
      final fullWidth = measureWidth(text, activeStyle);
      // 选一个大于单小句宽度、但小于整句宽度的显示区域。
      final maxWidth =
          (clause1Width > clause2Width ? clause1Width : clause2Width) + 24;
      expect(maxWidth, lessThan(fullWidth));

      final lines = LyricLineWrapper.wrap(
        text,
        maxStyle: activeStyle,
        maxWidth: maxWidth,
      );
      expect(lines, ['夜里下起了小雨，', '街道安静得只剩下雨声。']);
    });

    test('多个短小句能同行放下时合并在同一行', () {
      const text = '嗯，好的，没问题。';
      final fullWidth = measureWidth(text, activeStyle);
      final lines = LyricLineWrapper.wrap(
        text,
        maxStyle: activeStyle,
        maxWidth: fullWidth + 20,
      );
      expect(lines, ['嗯，好的，没问题。']);
    });

    test('边界情况：单句无标点且宽度超过可显示区域时回退常规自动换行且不丢字', () {
      const overlong = '这是一句完全没有任何标点符号并且宽度显著超过屏幕可显示区域的超长测试台词';
      final singleCharWidth = measureWidth('这', activeStyle);
      final maxWidth = singleCharWidth * 10;

      final lines = LyricLineWrapper.wrap(
        overlong,
        maxStyle: activeStyle,
        maxWidth: maxWidth,
      );
      expect(lines.length, greaterThan(2));
      expect(lines.join(), overlong);
      for (final line in lines) {
        expect(measureWidth(line, activeStyle), lessThanOrEqualTo(maxWidth));
      }
    });

    test('按最大字体样式计算的换行结果在激活与未激活状态下均无需再折行', () {
      const text = '夜里下起了小雨，街道安静得只剩下雨声，风铃轻轻响了一下。';
      final maxWidth = measureWidth('街道安静得只剩下雨声，', activeStyle) + 12;

      final lines = LyricLineWrapper.wrap(
        text,
        maxStyle: activeStyle,
        maxWidth: maxWidth,
      );
      expect(lines.length, greaterThanOrEqualTo(2));
      for (final line in lines) {
        expect(measureWidth(line, activeStyle), lessThanOrEqualTo(maxWidth));
        expect(measureWidth(line, inactiveStyle), lessThanOrEqualTo(maxWidth));
      }
    });

    test('保留显式换行符并在极窄宽度下安全推进不死循环', () {
      const multiline = '第一行，短句。\n第二行内容';
      final lines = LyricLineWrapper.wrap(
        multiline,
        maxStyle: activeStyle,
        maxWidth: 400,
      );
      expect(lines, ['第一行，短句。', '第二行内容']);

      final tinyLines = LyricLineWrapper.wrap(
        '测试😀字',
        maxStyle: activeStyle,
        maxWidth: 4,
      );
      expect(tinyLines.join(), '测试😀字');
    });
  });

  test('LyricWrapCache 忽略仅颜色变化并在宽度或字号变化时重新计算', () {
    final cache = LyricWrapCache();
    const text = '夜里下起了小雨，街道安静得只剩下雨声。';
    const white = TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w700,
      color: Colors.white,
    );
    const black = TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w700,
      color: Colors.black,
    );
    const larger = TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w700,
      color: Colors.white,
    );

    final first = cache.wrap(
      text,
      maxStyle: white,
      maxWidth: 260,
      textScaler: TextScaler.noScaling,
      textDirection: TextDirection.ltr,
    );
    final second = cache.wrap(
      text,
      maxStyle: black,
      maxWidth: 260,
      textScaler: TextScaler.noScaling,
      textDirection: TextDirection.ltr,
    );
    expect(identical(first, second), isTrue);

    final third = cache.wrap(
      text,
      maxStyle: larger,
      maxWidth: 260,
      textScaler: TextScaler.noScaling,
      textDirection: TextDirection.ltr,
    );
    expect(identical(first, third), isFalse);

    final ungrouped = cache.wrap(
      text,
      maxStyle: white,
      maxWidth: 260,
      textScaler: TextScaler.noScaling,
      textDirection: TextDirection.ltr,
      clauseWrap: false,
    );
    expect(identical(first, ungrouped), isFalse);
    // 关闭标点小句换行后直接在最大宽度处折行，不再刻意停在逗号末尾。
    expect(ungrouped.length, greaterThanOrEqualTo(2));
    expect(ungrouped.first.endsWith('，'), isFalse);
    expect(ungrouped.join(), text);
  });
}
