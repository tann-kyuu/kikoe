import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 按标点小句为单位的歌词自动换行器。
///
/// 规则：
/// 1. 保留显式换行符 `\n`，逐段处理；
/// 2. 优先按中/日/英常见标点（含连续标点、紧随收尾引号/括号及尾随空格）将单段切分为
///    语义完整的小句；开头前导标点（如 `……那个，`）不单独孤立成句；
/// 3. 按**最大字体样式**（[maxStyle]，通常为播放页激活态字号与字重）计算每行可容纳的
///    小句组合：整句放得下时绝不从小句中间折断，只有当**单个小句本身**在 [maxStyle] 下
///    宽度超过 [maxWidth]（边界情况）时，才对该小句回退到常规按宽度换行；
/// 4. 因为所有断点均按最大字体状态预先确定，歌词在未激活 ↔ 激活间切换字号/字重时，
///    每行文字的换行位置完全稳定，不再发生文本重排跳动。
class LyricLineWrapper {
  LyricLineWrapper._();

  /// 无条件触发小句结束的全角/排版标点。
  static const Set<String> _unconditionalBreakChars = <String>{
    '，',
    '、',
    '。',
    '！',
    '？',
    '；',
    '：',
    '～',
    '~',
    '—',
    '–',
    '…',
    '‥',
    '｡',
    '､',
    '\u3000', // 全角空格（日文/中文歌词常见分句隔断）
  };

  /// 需要结合上下文（避开数字小数/千分位与时间）判断的 ASCII 标点。
  static const Set<String> _asciiBreakChars = <String>{
    ',',
    ';',
    ':',
    '!',
    '?',
    '.',
  };

  /// 收尾引号 / 括号：跟在标点后一并归入当前小句，或在有实质内容时结束引用小句。
  static const Set<String> _closingChars = <String>{
    '”',
    '’',
    '」',
    '』',
    '）',
    ')',
    '】',
    '》',
    '〉',
    ']',
    '}',
    '〕',
    '〗',
    '〙',
    '〛',
    '〞',
    '〟',
    '｣',
    '｠',
    '"',
    "'",
  };

  /// 开启引号 / 括号：不能算作前导“实质内容”，避免 `「……` 被单独切成一句。
  static const Set<String> _openingChars = <String>{
    '“',
    '‘',
    '「',
    '『',
    '（',
    '(',
    '【',
    '《',
    '〈',
    '[',
    '{',
    '〔',
    '〖',
    '〘',
    '〚',
    '〝',
    '｢',
    '｟',
  };

  /// 按标点将单段文本（不含 `\n`）切分为保留原始标点与尾随空格的小句列表。
  static List<String> splitClauses(String paragraph) {
    if (paragraph.isEmpty) return const <String>[];
    final clauses = <String>[];
    final length = paragraph.length;
    var start = 0;
    var hasContent = false;
    var i = 0;

    while (i < length) {
      final ch = paragraph[i];
      if (_isBreakChar(paragraph, i)) {
        if (!hasContent) {
          // 句首前导标点（如 `……那个`、`——什么`）并入随后的第一句正文。
          i++;
          continue;
        }
        // 吞掉连续标点（如 `……`、`？！`、`...`）。
        i++;
        while (i < length && _isFollowPunctuation(paragraph, i)) {
          i++;
        }
        // 吞掉紧跟标点后的收尾引号 / 括号（如 `？”`、`。」`）。
        while (i < length && _closingChars.contains(paragraph[i])) {
          i++;
        }
        // 吞掉紧随其后的 ASCII 空格（如 `Hello, world` 中逗号后的空格）。
        while (i < length && paragraph.codeUnitAt(i) == 0x20) {
          i++;
        }
        clauses.add(paragraph.substring(start, i));
        start = i;
        hasContent = false;
        continue;
      }
      if (hasContent && _isStandaloneClosingBoundary(paragraph, i)) {
        i++;
        while (i < length && _closingChars.contains(paragraph[i])) {
          i++;
        }
        while (i < length && paragraph.codeUnitAt(i) == 0x20) {
          i++;
        }
        clauses.add(paragraph.substring(start, i));
        start = i;
        hasContent = false;
        continue;
      }
      if (!_isNonContentChar(ch)) {
        hasContent = true;
      }
      i++;
    }

    if (start < length) {
      final tail = paragraph.substring(start);
      if (clauses.isNotEmpty && _isOnlyTrailingSymbols(tail)) {
        clauses[clauses.length - 1] = '${clauses.last}$tail';
      } else {
        clauses.add(tail);
      }
    }
    return clauses;
  }

  /// 将整条歌词在 [maxStyle] 与 [maxWidth] 下拆分为最终逐行显示的字符串列表。
  ///
  /// [clauseWrap] 为 `false` 时跳过标点小句分组，直接按常规最大行宽折行。
  static List<String> wrap(
    String text, {
    required TextStyle maxStyle,
    required double maxWidth,
    TextScaler textScaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
    bool clauseWrap = true,
  }) {
    if (text.isEmpty) return const <String>[];
    final paragraphs = text.replaceAll('\r\n', '\n').split('\n');
    if (!maxWidth.isFinite || maxWidth <= 0) {
      return paragraphs.where((line) => line.isNotEmpty).toList();
    }
    // 预留 0.5px 浮点舍入余量，避免 RenderParagraph 因亚像素差异再次折行。
    final limit = math.max(1.0, maxWidth - 0.5);
    final result = <String>[];
    final measurePainter = TextPainter(
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    );
    try {
      double measure(String value) {
        if (value.isEmpty) return 0;
        measurePainter.text = TextSpan(text: value, style: maxStyle);
        measurePainter.layout(maxWidth: double.infinity);
        return measurePainter.width;
      }

      List<String> breakOverlongClause(String clause) {
        final trimmed = clause.trimRight();
        if (trimmed.isEmpty) return const <String>[];
        final painter = TextPainter(
          text: TextSpan(text: trimmed, style: maxStyle),
          textDirection: textDirection,
          textScaler: textScaler,
        )..layout(maxWidth: limit);
        try {
          final lines = <String>[];
          var start = 0;
          while (start < trimmed.length) {
            final range = painter.getLineBoundary(TextPosition(offset: start));
            var end = range.end;
            if (end <= start) {
              end = _nextCodePointIndex(trimmed, start);
            }
            final slice = trimmed.substring(start, end).trimRight();
            if (slice.isNotEmpty) {
              lines.add(slice);
            }
            start = end;
            while (start < trimmed.length &&
                trimmed.codeUnitAt(start) == 0x20) {
              start++;
            }
          }
          return lines.isEmpty ? <String>[trimmed] : lines;
        } finally {
          painter.dispose();
        }
      }

      for (final rawParagraph in paragraphs) {
        final paragraph = rawParagraph.trim();
        if (paragraph.isEmpty) continue;
        if (!clauseWrap) {
          result.addAll(breakOverlongClause(paragraph));
          continue;
        }
        final clauses = splitClauses(paragraph);
        if (clauses.isEmpty) continue;

        var current = '';
        for (final clause in clauses) {
          if (current.isEmpty) {
            final cleaned = clause.trimLeft();
            if (measure(cleaned.trimRight()) <= limit) {
              current = cleaned;
            } else {
              final broken = breakOverlongClause(cleaned);
              if (broken.length > 1) {
                result.addAll(broken.sublist(0, broken.length - 1));
              }
              current = broken.isEmpty ? '' : broken.last;
            }
          } else {
            final candidate = '$current$clause';
            if (measure(candidate.trimRight()) <= limit) {
              current = candidate;
            } else {
              final flushed = current.trimRight();
              if (flushed.isNotEmpty) result.add(flushed);
              final cleaned = clause.trimLeft();
              if (measure(cleaned.trimRight()) <= limit) {
                current = cleaned;
              } else {
                final broken = breakOverlongClause(cleaned);
                if (broken.length > 1) {
                  result.addAll(broken.sublist(0, broken.length - 1));
                }
                current = broken.isEmpty ? '' : broken.last;
              }
            }
          }
        }
        final tail = current.trimRight();
        if (tail.isNotEmpty) {
          result.add(tail);
        }
      }
    } finally {
      measurePainter.dispose();
    }
    return result.isEmpty ? <String>[text.trim()] : result;
  }

  static bool _isBreakChar(String text, int index) {
    final ch = text[index];
    if (_unconditionalBreakChars.contains(ch)) return true;
    if (!_asciiBreakChars.contains(ch)) return false;

    final prevIsDigit = index > 0 && _isAsciiDigit(text.codeUnitAt(index - 1));
    final nextIsDigit =
        index + 1 < text.length && _isAsciiDigit(text.codeUnitAt(index + 1));
    if (prevIsDigit && nextIsDigit) {
      // 避开 1,000 / 3.14 / 12:30 等数字内部符号。
      return false;
    }
    if (ch == '.') {
      // ASCII 省略号 `...` 视作标点断点。
      final prevIsDot = index > 0 && text.codeUnitAt(index - 1) == 0x2E;
      final nextIsDot =
          index + 1 < text.length && text.codeUnitAt(index + 1) == 0x2E;
      if (prevIsDot || nextIsDot) return true;
      // 避开 Mr.Smith / foo.bar 等英文内部点号，仅在末尾/空格/引号/非 ASCII 前断句。
      if (index + 1 < text.length) {
        final nextCode = text.codeUnitAt(index + 1);
        final nextChar = text[index + 1];
        if (_isAsciiLetter(nextCode) || _isAsciiDigit(nextCode)) {
          return false;
        }
        if (nextCode != 0x20 &&
            !_closingChars.contains(nextChar) &&
            nextCode < 0x80) {
          return false;
        }
      }
    }
    return true;
  }

  static bool _isFollowPunctuation(String text, int index) {
    final ch = text[index];
    return _unconditionalBreakChars.contains(ch) ||
        _asciiBreakChars.contains(ch);
  }

  /// 全角收尾引号/括号后紧接正文（且后面不再紧接标点）时，将其视为引用小句结束。
  static bool _isStandaloneClosingBoundary(String text, int index) {
    final ch = text[index];
    if (ch != '」' &&
        ch != '』' &&
        ch != '”' &&
        ch != '）' &&
        ch != '】' &&
        ch != '》') {
      return false;
    }
    if (index + 1 >= text.length) return false;
    final next = text[index + 1];
    // 若后方紧跟标点（例如 `（笑），`），留待标点处统一断句，不拆散括号与逗号。
    if (_unconditionalBreakChars.contains(next) ||
        _asciiBreakChars.contains(next) ||
        _closingChars.contains(next)) {
      return false;
    }
    return true;
  }

  static bool _isNonContentChar(String ch) =>
      ch.trim().isEmpty ||
      _unconditionalBreakChars.contains(ch) ||
      _asciiBreakChars.contains(ch) ||
      _openingChars.contains(ch) ||
      _closingChars.contains(ch);

  static bool _isOnlyTrailingSymbols(String value) {
    for (var i = 0; i < value.length; i++) {
      if (!_isNonContentChar(value[i])) return false;
    }
    return true;
  }

  static bool _isAsciiDigit(int code) => code >= 0x30 && code <= 0x39;

  static bool _isAsciiLetter(int code) =>
      (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A);

  static int _nextCodePointIndex(String text, int index) {
    if (index >= text.length) return text.length;
    final unit = text.codeUnitAt(index);
    if (unit >= 0xD800 && unit <= 0xDBFF && index + 1 < text.length) {
      final low = text.codeUnitAt(index + 1);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        return index + 2;
      }
    }
    return index + 1;
  }
}

/// 按当前排版参数（宽度 / 最大字体样式 / 缩放 / 文字方向）缓存歌词换行结果，
/// 避免 60/120fps 滚动与高亮动画期间反复创建 [TextPainter]。
class LyricWrapCache {
  double? _widthBucket;
  TextStyle? _style;
  TextScaler? _textScaler;
  TextDirection? _textDirection;
  bool? _clauseWrap;
  final Map<String, List<String>> _cache = <String, List<String>>{};

  List<String> wrap(
    String text, {
    required TextStyle maxStyle,
    required double maxWidth,
    required TextScaler textScaler,
    required TextDirection textDirection,
    bool clauseWrap = true,
  }) {
    final bucket = maxWidth.isFinite
        ? (maxWidth * 2).floorToDouble() / 2
        : -1.0;
    // 只比较影响排版度量的样式字段，忽略颜色变化，避免深浅/高亮颜色变化击穿缓存。
    final metricStyle = TextStyle(
      fontFamily: maxStyle.fontFamily,
      fontFamilyFallback: maxStyle.fontFamilyFallback,
      fontSize: maxStyle.fontSize,
      fontWeight: maxStyle.fontWeight,
      fontStyle: maxStyle.fontStyle,
      letterSpacing: maxStyle.letterSpacing,
      wordSpacing: maxStyle.wordSpacing,
      height: maxStyle.height,
    );
    if (_widthBucket != bucket ||
        _style != metricStyle ||
        _textScaler != textScaler ||
        _textDirection != textDirection ||
        _clauseWrap != clauseWrap) {
      _widthBucket = bucket;
      _style = metricStyle;
      _textScaler = textScaler;
      _textDirection = textDirection;
      _clauseWrap = clauseWrap;
      _cache.clear();
    }
    return _cache.putIfAbsent(
      text,
      () => LyricLineWrapper.wrap(
        text,
        maxStyle: metricStyle,
        maxWidth: maxWidth,
        textScaler: textScaler,
        textDirection: textDirection,
        clauseWrap: clauseWrap,
      ),
    );
  }

  void clear() => _cache.clear();
}
