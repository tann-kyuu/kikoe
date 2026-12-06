import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kikoe/core/theme/glass.dart';
import 'package:kikoe/core/utils/format_utils.dart';
import 'package:kikoe/core/utils/lyric_key.dart';
import 'package:kikoe/core/utils/subtitle_parser.dart';
import 'package:kikoe/data/models/playback_marker.dart';
import 'package:kikoe/data/models/playback_track.dart';
import 'package:kikoe/services/subtitle/lyric_cache.dart';
import 'package:kikoe/state/playback/playback_controller.dart';
import 'package:kikoe/state/playback/player_controller.dart';
import 'package:kikoe/ui/asr/asr_sheet.dart';
import 'package:kikoe/ui/common/marquee_text.dart';
import 'package:kikoe/ui/navigation/app_routes.dart';
import 'package:kikoe/ui/player/lyric_debug_tuner.dart';
import 'package:kikoe/ui/player/lyric_source_sheet.dart';
import 'package:kikoe/ui/player/lyrics_fullscreen.dart';
import 'package:kikoe/ui/player/player_colors.dart';
import 'package:kikoe/ui/player/player_common.dart';
import 'package:kikoe/ui/player/player_cover_area.dart';
import 'package:kikoe/ui/player/player_page.dart';
import 'package:kikoe/ui/player/player_system_ui.dart';
import 'package:kikoe/ui/shell/app_shell.dart';
import 'package:kikoe/ui/work/work_detail_page.dart';

import '../helpers/settle.dart';
import '../helpers/test_app.dart';
import '../helpers/test_data.dart';

/// 用于验证「退出播放页」行为的入口页：push PlayerPage 到根 Navigator。
class _PlayerLauncher extends StatelessWidget {
  const _PlayerLauncher();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          key: const Key('open-player'),
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const PlayerPage())),
          child: const Text('打开播放页'),
        ),
      ),
    );
  }
}

/// 用于验证播放页真实路由（[AppRoutes.player]）行为的入口页。
///
/// 与 [_PlayerLauncher] 的 [MaterialPageRoute] 不同，真实播放页路由带自底部
/// 上滑过渡，且必须保持下层界面处于舞台中，才能在下滑时透出原界面。
class _PlayerRouteLauncher extends StatelessWidget {
  const _PlayerRouteLauncher();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          key: const Key('open-player-route'),
          onPressed: () => unawaited(AppRoutes.openPlayer(context)),
          child: const Text('打开播放页（真实路由）'),
        ),
      ),
    );
  }
}

void main() {
  late TestHarness harness;

  setUp(() async {
    harness = await TestHarness.create();
  });

  tearDown(() {
    harness.dispose();
  });

  Future<void> pumpPlayer(
    WidgetTester tester, {
    double width = 390,
    double height = 844,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      harness.app(const PlayerPage(), themeMode: themeMode),
    );
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    await pumpFrames(tester, count: 4);
    await drainImageCacheTimers(tester);
  }

  Future<void> pumpLauncher(WidgetTester tester) async {
    await setPhoneSurface(tester);
    await drainImageCacheTimers(tester);
    await tester.pumpWidget(harness.app(const _PlayerLauncher()));
    await pumpFrames(tester, count: 4);
  }

  Future<void> openPlayerFromLauncher(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('open-player')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    await drainImageCacheTimers(tester);
  }

  Future<void> pumpRouteLauncher(WidgetTester tester) async {
    await setPhoneSurface(tester);
    await drainImageCacheTimers(tester);
    await tester.pumpWidget(harness.app(const _PlayerRouteLauncher()));
    await pumpFrames(tester, count: 4);
  }

  Future<void> openPlayerFromRoute(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('open-player-route')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    await drainImageCacheTimers(tester);
  }

  Future<void> settlePortraitSlide(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await pumpFrames(tester, count: 4);
  }

  Future<void> enterLyricsMode(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('player-lyrics-preview')));
    await settlePortraitSlide(tester);
  }

  Future<void> toggleQueueAndSettle(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('player-queue')));
    await settlePortraitSlide(tester);
  }

  /// 检查当前封面页不含竖向滚动容器（允许竖屏三页切换用的横向 PageView）。
  Finder verticalScrollables() => find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable &&
        (widget.axisDirection == AxisDirection.down ||
            widget.axisDirection == AxisDirection.up),
  );

  Future<void> settleDialog(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  Future<void> openLyricSourceSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('player-lyric-source')));
    await tester.pump();
    await settleRealAsync(tester, ms: 40);
    await tester.pump(const Duration(milliseconds: 400));
    await settleRealAsync(tester);
    await tester.pump();
  }

  /// 长按拖动队列曲目行（移动端默认长按约 500ms 后进入拖动）。
  ///
  /// 松手后悬浮代理需先回位（250ms）才会回调 onReorder，随后 controller
  /// 通知重建；全程手动 pump（跑马灯 / 自动跟随等无限动画下禁用 settle）。
  Future<void> longPressDragQueueItem(
    WidgetTester tester,
    int fromIndex,
    Offset target,
  ) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(Key('player-queue-item-$fromIndex'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      find.byKey(const Key('player-queue-drag-proxy')),
      findsOneWidget,
      reason: '长按后应进入拖动状态并出现悬浮代理',
    );
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await pumpFrames(tester, count: 4);
  }

  testWidgets('无播放内容时显示空状态', (tester) async {
    await pumpPlayer(tester);

    expect(find.text('正在播放'), findsWidgets);
    expect(find.text('暂无播放内容'), findsOneWidget);
    expect(find.text('去作品详情页选择曲目开始播放'), findsOneWidget);
  });

  testWidgets('封面模式：单屏固定 / 真实比例封面 / 单句左对齐歌词与标题', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    expect(find.textContaining('雨夜咖啡馆'), findsWidgets);
    expect(find.text('Track1 第1轨'), findsWidgets);
    // 本轮已移除封面 CV 叠字与顶栏分享按钮；作品名剔除【】内容。
    expect(find.textContaining('CV：'), findsNothing);
    expect(find.byKey(const Key('player-share')), findsNothing);
    expect(find.textContaining('【'), findsNothing);
    // 封面页顶栏不再显示标题（标题行只属于歌词页）。
    expect(find.byKey(const Key('player-work-title-bar')), findsNothing);
    expect(find.byKey(const Key('player-playlist-title')), findsNothing);
    // 第五轮：标题区三行（曲目名 / 作品名 / 路径）各自独立且均左对齐。
    expect(find.byKey(const Key('player-track-title')), findsOneWidget);
    expect(find.byKey(const Key('player-work-title')), findsOneWidget);
    expect(find.byKey(const Key('player-path')), findsOneWidget);
    expect(find.textContaining('雨夜咖啡馆 · mp3'), findsNothing);

    for (final key in [
      'player-back',
      'player-more',
      'player-cover',
      'player-cover-box',
      'player-track-title',
      'player-work-title',
      'player-path',
      'player-lyrics-preview-area',
      'player-lyrics-preview',
      'player-bottom-controls',
      'player-sleep',
      'player-ab-loop',
      'player-favorite',
      'player-lyric-source',
      'player-work-detail',
      'player-seek',
      'player-queue',
      'player-previous',
      'player-next',
      'player-repeat',
      'player-play-pause',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: '缺少 Key: $key');
    }
    final coverBox = tester.widget<AspectRatio>(
      find.byKey(const Key('player-cover-box')),
    );
    expect(coverBox.aspectRatio, closeTo(4 / 3, 0.02));
    // 封面页仅显示当前一句歌词（不显示上下句），且标题与歌词均左对齐。
    expect(find.textContaining('夜里下起了小雨'), findsOneWidget);
    expect(find.textContaining('风铃轻轻响了一下'), findsNothing);
    final trackTitleText = tester.widget<Text>(
      find
          .descendant(
            of: find.byKey(const Key('player-track-title')),
            matching: find.byType(Text),
          )
          .first,
    );
    expect(trackTitleText.textAlign, TextAlign.left);
    final previewText = tester.widget<Text>(
      find
          .descendant(
            of: find.byKey(const Key('player-lyrics-preview')),
            matching: find.byType(Text),
          )
          .first,
    );
    expect(previewText.textAlign, TextAlign.left);
    expect(verticalScrollables(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('360x640 / 800x1280 封面与歌词模式均无 overflow', (tester) async {
    harness.playback.seedPlayingTrack();
    for (final size in const [Size(360, 640), Size(800, 1280)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(harness.app(PlayerPage(key: ValueKey(size))));
      await pumpFrames(tester, count: 6);
      await settleRealAsync(tester);
      await pumpFrames(tester, count: 4);
      await drainImageCacheTimers(tester);
      expect(tester.takeException(), isNull, reason: '封面模式 $size 异常');
      expect(find.byKey(const Key('player-cover')), findsOneWidget);
      expect(verticalScrollables(), findsNothing);

      await enterLyricsMode(tester);
      expect(tester.takeException(), isNull, reason: '歌词模式 $size 异常');
      expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
      expect(find.byType(ListView), findsOneWidget);
      expect(find.byKey(const Key('player-cover')), findsNothing);
    }
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });

  testWidgets('播放 / 暂停 / 上一首 / 下一首 / 循环交互', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-play-pause')));
    await tester.pump();
    expect(harness.playback.calls, contains('togglePlay'));

    await tester.tap(find.byKey(const Key('player-next')));
    await tester.pump();
    expect(harness.playback.calls, contains('next'));

    await tester.tap(find.byKey(const Key('player-previous')));
    await tester.pump();
    expect(harness.playback.calls, contains('previous'));

    await tester.tap(find.byKey(const Key('player-repeat')));
    await tester.pump();
    expect(
      harness.playback.calls.any((c) => c.startsWith('setRepeatMode:')),
      isTrue,
    );
  });

  testWidgets('进度条拖动 seek；封面滑动微调本轮已禁用（无 overlay / 不 seek）', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.drag(
      find.byKey(const Key('player-seek')),
      const Offset(80, 0),
    );
    await tester.pump();
    expect(harness.playback.calls.any((c) => c.startsWith('seek:')), isTrue);

    // 封面区滑动不再出现刻度遮罩，也不产生 seek。
    await harness.playback.seek(const Duration(seconds: 2));
    harness.playback.calls.clear();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-cover'))),
    );
    await gesture.moveBy(const Offset(70, 0));
    await tester.pump();
    expect(find.byKey(const Key('player-scrub-overlay')), findsNothing);
    await gesture.up();
    await tester.pump();
    expect(harness.playback.calls, isEmpty);
    expect(harness.playback.position, const Duration(seconds: 2));
  });

  testWidgets('「更多」菜单仅剩定时/倍速/音量/音质（无随机/选择字幕/A-B）', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-more')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('睡眠模式'), findsWidgets);
    expect(find.text('播放速度'), findsWidgets);
    expect(find.text('音量'), findsWidgets);
    expect(find.text('音质与缓存'), findsWidgets);
    expect(find.text('随机播放'), findsNothing);
    expect(find.text('选择字幕'), findsNothing);
    expect(find.text('A-B 循环'), findsNothing);

    // 关闭菜单，避免后续交互被遮挡。
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('播放模式按钮四态循环：列表循环→单次→循环→单曲→随机', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    // Fake 默认列表循环（repeat.all）：点击顺序 all → one → shuffle → once → all。
    expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-repeat')));
    await tester.pump();
    expect(harness.playback.calls, contains('setRepeatMode:one'));
    expect(find.byIcon(Icons.repeat_one_rounded), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-repeat')));
    await tester.pump();
    expect(find.byIcon(Icons.shuffle_rounded), findsOneWidget);
    expect(harness.playback.shuffleEnabled, isTrue);

    await tester.tap(find.byKey(const Key('player-repeat')));
    await tester.pump();
    expect(find.byIcon(Icons.playlist_play_rounded), findsOneWidget);
    expect(harness.playback.shuffleEnabled, isFalse);

    await tester.tap(find.byKey(const Key('player-repeat')));
    await tester.pump();
    expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
  });

  testWidgets('「作品详情」按钮关闭播放页，并在主框架内打开详情（保留底栏与迷你播放器）', (tester) async {
    harness.playback.seedPlayingTrack();
    await setPhoneSurface(tester);
    await drainImageCacheTimers(tester);
    await tester.pumpWidget(harness.app(const AppShell()));
    await pumpFrames(tester, count: 10);
    await settleRealAsync(tester, ms: 80);
    await pumpFrames(tester, count: 4);

    // 点迷你播放器进入播放页（压在根 Navigator 上，全屏无底栏）。
    await tester.tap(find.byKey(const Key('mini-player')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    expect(find.byType(PlayerPage), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-work-detail')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await pumpFrames(tester, count: 10);
    await settleRealAsync(tester, ms: 80);
    await drainImageCacheTimers(tester);

    // 回归：详情页必须回到 AppShell 内部 Navigator，而不是压在根 Navigator 上。
    expect(find.byType(PlayerPage), findsNothing);
    expect(find.byType(WorkDetailPage), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget, reason: '详情页应保留底部导航栏');
    expect(
      find.byKey(const Key('mini-player')),
      findsOneWidget,
      reason: '详情页应保留迷你播放器',
    );
  });

  testWidgets('次级行「字幕」按钮：选择字幕面板（含生成 ASR 入口）', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await openLyricSourceSheet(tester);

    expect(find.text('选择字幕'), findsWidgets);
    expect(find.byKey(const Key('lyric-source-subtitle')), findsOneWidget);
    expect(find.byKey(const Key('lyric-source-asr')), findsOneWidget);
    expect(find.byKey(const Key('lyric-source-none')), findsOneWidget);
    expect(find.byKey(const Key('lyric-source-close')), findsOneWidget);
    // 第五轮：菜单底部新增「生成 ASR 歌词」tile。
    expect(find.byKey(const Key('lyric-source-generate-asr')), findsOneWidget);

    final subtitleTile = tester.widget<ListTile>(
      find.byKey(const Key('lyric-source-subtitle')),
    );
    expect(subtitleTile.selected, isTrue);

    await tester.tap(find.byKey(const Key('lyric-source-none')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(harness.playback.calls, contains('selectLyricSource:none'));
    expect(harness.playback.lyricSource, LyricSource.none);
    // 关闭字幕后封面模式不再渲染歌词预览区。
    expect(find.byKey(const Key('player-lyrics-preview-area')), findsNothing);
    expect(find.byKey(const Key('player-lyrics-preview')), findsNothing);
  });

  testWidgets('选择字幕 →「生成 ASR 歌词」打开 ASR 面板', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await openLyricSourceSheet(tester);

    await tester.tap(find.byKey(const Key('lyric-source-generate-asr')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    expect(find.byType(AsrSheet), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AsrSheet), findsNothing);
  });

  testWidgets('选择字幕：ASR 译文来源与「翻译 ASR 歌词」动作', (tester) async {
    harness.playback.seedPlayingTrack();
    harness.playback.lyricSources = const [
      LyricSource.subtitle,
      LyricSource.asr,
      LyricSource.asrTranslated,
      LyricSource.none,
    ];
    harness.asr.translationTargetCode = () => 'zh';
    harness.asr.translationTargetLabel = () => '中文';
    harness.asr.lyricsTranslator = (lines) async => List<String>.from(lines);

    await pumpPlayer(tester);
    await openLyricSourceSheet(tester);

    expect(find.byKey(const Key('lyric-source-asr')), findsOneWidget);
    expect(find.byKey(const Key('lyric-source-asrTranslated')), findsOneWidget);
    expect(find.byKey(const Key('lyric-source-translate')), findsOneWidget);
    // 已存在 ASR 译文来源时，动作显示为「重新翻译」。
    expect(find.text('重新翻译 ASR 歌词'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lyric-source-asrTranslated')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(harness.playback.calls, contains('selectLyricSource:asrTranslated'));
    expect(harness.playback.lyricSource, LyricSource.asrTranslated);
    await drainImageCacheTimers(tester);
  });

  test('选择字幕来源语言标注文案', () {
    final meta = AsrLyricMeta(
      sourceCode: 'ja',
      sourceLabel: '日语',
      translations: const [AsrLyricTranslation(code: 'zh', label: '中文')],
    );
    expect(lyricSourceSheetLabel(LyricSource.subtitle, meta), '内嵌字幕');
    expect(lyricSourceSheetLabel(LyricSource.asr, meta), 'ASR 歌词（日语）');
    expect(
      lyricSourceSheetLabel(LyricSource.asrTranslated, meta),
      'ASR 译文（中文）',
    );
    expect(lyricSourceSheetLabel(LyricSource.none, meta), '关闭歌词');
  });

  test(
    'PlayerController：availableLyricSources 含 asrTranslated 且可切换加载译文',
    () async {
      final services = harness.services;
      final cache = services.lyricCache;
      final base = TestData.playbackTrack();
      final track = PlaybackTrack(
        workId: base.workId,
        workTitle: base.workTitle,
        workNo: base.workNo,
        trackKey: base.trackKey,
        trackTitle: base.trackTitle,
        url: base.url,
        duration: base.duration,
        index: base.index,
        trackCount: base.trackCount,
        groupPath: base.groupPath,
      );
      final original = SubtitleDocument.parse(
        'WEBVTT\n\n00:00:01.000 --> 00:00:03.000\n原文一句\n',
      );
      final translated = SubtitleDocument.parse(
        'WEBVTT\n\n00:00:01.000 --> 00:00:03.000\n译文一句\n',
      );
      final lyricKey = LyricKey.normalize(track.trackTitle);
      await cache.write(track.workId, lyricKey, original, asr: true);
      await cache.writeAsrVariant(track.workId, lyricKey, translated, 'zh');
      await cache.writeAsrMeta(
        track.workId,
        lyricKey,
        AsrLyricMeta(
          sourceCode: 'ja',
          sourceLabel: '日语',
          translations: const [AsrLyricTranslation(code: 'zh', label: '中文')],
        ),
      );
      // 先确认缓存层本身可读。
      expect(await cache.readAsr(track.workId, lyricKey), isNotNull);
      expect(await cache.readAsrTranslated(track.workId, lyricKey), isNotNull);
      expect(await cache.hasAsrTranslation(track.workId, lyricKey), isTrue);

      final controller = createPlaybackController(
        services,
        mediaResolver: harness.mediaResolver,
      );
      try {
        await controller.playQueue([track]);
        await controller.reloadLyric();
        final sources = await controller.availableLyricSources();
        expect(sources, contains(LyricSource.asr));
        expect(sources, contains(LyricSource.asrTranslated));
        // 无内嵌字幕时默认优先译文。
        expect(controller.lyricSource, LyricSource.asrTranslated);
        expect(controller.lyric!.cues.first.text, '译文一句');

        await controller.selectLyricSource(LyricSource.asr);
        expect(controller.lyricSource, LyricSource.asr);
        expect(controller.lyric!.cues.first.text, '原文一句');

        await controller.selectLyricSource(LyricSource.asrTranslated);
        expect(controller.lyricSource, LyricSource.asrTranslated);
        expect(controller.lyric!.cues.first.text, '译文一句');
      } finally {
        controller.dispose();
      }
    },
  );

  test('PlayerController：主文件名含点号时仍能加载 ASR 歌词（foo.bar.mp3 → foo.bar）', () async {
    final services = harness.services;
    final cache = services.lyricCache;
    final base = TestData.playbackTrack();
    // 播放页标题已去掉扩展名，但主文件名本身含点号。
    final track = PlaybackTrack(
      workId: base.workId,
      workTitle: base.workTitle,
      workNo: base.workNo,
      trackKey: base.trackKey,
      trackTitle: 'foo.bar',
      url: base.url,
      duration: base.duration,
      index: base.index,
      trackCount: base.trackCount,
      groupPath: base.groupPath,
    );
    final document = SubtitleDocument.parse(
      'WEBVTT\n\n00:00:01.000 --> 00:00:03.000\n点号主文件名歌词\n',
    );
    // ASR 侧按原始文件名（含扩展名）归属歌词，必须与播放页的 key 一致。
    final asrKey = LyricKey.normalize('foo.bar.mp3');
    expect(asrKey, 'foo.bar');
    await cache.write(track.workId, asrKey, document, asr: true);
    await cache.writeAsrMeta(
      track.workId,
      asrKey,
      AsrLyricMeta(sourceCode: 'ja', sourceLabel: '日语'),
    );

    final controller = createPlaybackController(
      services,
      mediaResolver: harness.mediaResolver,
    );
    try {
      await controller.playQueue([track]);
      await controller.reloadLyric();
      expect(
        await controller.availableLyricSources(),
        contains(LyricSource.asr),
      );
      expect(controller.lyricSource, LyricSource.asr);
      expect(controller.lyric!.cues.first.text, '点号主文件名歌词');
    } finally {
      controller.dispose();
    }
  });

  test(
    'PlayerController.move：ReorderableListView 索引语义（向下减 1），当前曲目不变',
    () async {
      final controller = createPlaybackController(
        harness.services,
        mediaResolver: harness.mediaResolver,
      );
      try {
        // 控制器构造时会异步恢复上次播放状态，先让这次恢复落定；全新测试
        // 目录下为空，不会覆盖下面构造的队列。
        await Future<void>.delayed(const Duration(milliseconds: 50));
        // 用 addToQueue 构造队列：不触发加载音频 / 记录持久播放列表等
        // 一次性异步，专注于 move 的索引语义。
        final tracks = TestData.playbackQueue();
        for (final track in tracks) {
          await controller.addToQueue(track);
        }
        expect(controller.queue.length, 3);
        expect(controller.current!.trackKey, tracks[0].trackKey);

        // 向下拖动：列表给出「移除前」的插入位 2，真实实现内部减 1 → index 1。
        await controller.move(0, 2);
        expect(controller.queue.map((track) => track.trackKey).toList(), [
          tracks[1].trackKey,
          tracks[0].trackKey,
          tracks[2].trackKey,
        ]);
        expect(controller.current!.trackKey, tracks[0].trackKey);
        expect(controller.currentIndex, 1);

        // 拖到队尾：newIndex == 队列长度 3 → 落点 index 2。
        await controller.move(1, 3);
        expect(controller.queue.map((track) => track.trackKey).toList(), [
          tracks[1].trackKey,
          tracks[2].trackKey,
          tracks[0].trackKey,
        ]);
        expect(controller.current!.trackKey, tracks[0].trackKey);
        expect(controller.currentIndex, 2);

        // 向上拖动：newIndex 即最终位置 0。
        await controller.move(2, 0);
        expect(controller.queue.map((track) => track.trackKey).toList(), [
          tracks[0].trackKey,
          tracks[1].trackKey,
          tracks[2].trackKey,
        ]);
        expect(controller.current!.trackKey, tracks[0].trackKey);
        expect(controller.currentIndex, 0);
      } finally {
        controller.dispose();
      }
    },
  );

  testWidgets('A-B 单击三态循环，并在进度条显示 A/B 标记', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-ab-loop')));
    await tester.pump();
    expect(harness.playback.abLoop.a, const Duration(seconds: 2));
    expect(find.byKey(const Key('progress-ab-a')), findsOneWidget);
    expect(find.byKey(const Key('progress-ab-b')), findsNothing);

    await harness.playback.seek(const Duration(seconds: 10));
    await tester.pump();
    await tester.tap(find.byKey(const Key('player-ab-loop')));
    await tester.pump();
    expect(harness.playback.abLoop.b, const Duration(seconds: 10));
    expect(harness.playback.abLoop.enabled, isTrue);
    expect(find.byKey(const Key('progress-ab-b')), findsOneWidget);
    expect(find.byKey(const Key('progress-ab-band')), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-ab-loop')));
    await tester.pump();
    expect(harness.playback.abLoop.a, isNull);
    expect(find.byKey(const Key('progress-ab-a')), findsNothing);
    expect(find.byKey(const Key('progress-ab-band')), findsNothing);
  });

  testWidgets('长按 A-B：标记管理面板 / 保存标记点 / 进度条标记', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.longPress(find.byKey(const Key('player-ab-loop')));
    await settleDialog(tester);
    expect(find.byKey(const Key('marker-panel')), findsOneWidget);
    expect(find.textContaining('暂无播放标记'), findsOneWidget);
    await tester.tap(find.byKey(const Key('marker-panel-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('marker-panel')), findsNothing);

    await tester.tap(find.byKey(const Key('player-ab-loop')));
    await tester.pump();
    await tester.longPress(find.byKey(const Key('player-ab-loop')));
    await settleDialog(tester);
    expect(find.text('保存标记点'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await settleDialog(tester);

    expect(harness.playback.markerStore.all.length, 1);
    expect(harness.playback.markerStore.all.single.kind, MarkerKind.point);
    expect(find.byKey(const Key('progress-marker-marker-1')), findsOneWidget);
  });

  testWidgets('长按 A-B：完整 A/B 后保存标记时间段', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-ab-loop'))); // A=2s
    await tester.pump();
    await harness.playback.seek(const Duration(seconds: 12));
    await tester.pump();
    await tester.tap(find.byKey(const Key('player-ab-loop'))); // B=12s
    await tester.pump();
    expect(harness.playback.abLoop.isComplete, isTrue);

    await tester.longPress(find.byKey(const Key('player-ab-loop')));
    await settleDialog(tester);
    expect(find.text('保存标记时间段'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await settleDialog(tester);

    expect(harness.playback.markerStore.all.length, 1);
    final marker = harness.playback.markerStore.all.single;
    expect(marker.kind, MarkerKind.segment);
    expect(marker.isSegment, isTrue);
    expect(marker.start, const Duration(seconds: 2));
    expect(marker.end, const Duration(seconds: 12));
  });

  testWidgets('点击歌词预览进入歌词模式；回到封面；点行 seek', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await enterLyricsMode(tester);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
    // 第六轮：歌词页顶栏仅保留 lyrics-close，取消来源 chip / 回封面按钮。
    expect(find.byKey(const Key('lyrics-close')), findsOneWidget);
    expect(find.byKey(const Key('lyrics-source')), findsNothing);
    expect(find.byKey(const Key('lyrics-back-to-cover')), findsNothing);
    // 歌词页顶部标题区：两行标题（作品名 / 文件名），不再有封面。
    expect(find.byKey(const Key('player-work-title-bar')), findsOneWidget);
    expect(find.byKey(const Key('lyrics-track-title')), findsOneWidget);
    expect(find.byKey(const Key('lyrics-heading-cover')), findsNothing);
    expect(find.byType(PlayerCoverThumb), findsNothing);
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byKey(const ValueKey('lyrics-line-0')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsNothing);
    expect(find.byKey(const Key('player-share')), findsNothing);
    expect(find.byKey(const Key('player-play-pause')), findsOneWidget);

    harness.playback.calls.clear();
    await tester.tap(find.byKey(const ValueKey('lyrics-line-1')));
    await tester.pump();
    expect(harness.playback.calls.any((c) => c.startsWith('seek:')), isTrue);
  });

  testWidgets('歌词模式 lyrics-close 直接退出播放页', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpLauncher(tester);
    await openPlayerFromLauncher(tester);
    expect(find.byType(PlayerPage), findsOneWidget);

    await enterLyricsMode(tester);
    await tester.tap(find.byKey(const Key('lyrics-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    await drainImageCacheTimers(tester);

    expect(find.byType(PlayerPage), findsNothing);
    expect(find.byKey(const Key('open-player')), findsOneWidget);
  });

  testWidgets('系统返回键先退出歌词模式，再退出播放页', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpLauncher(tester);
    await openPlayerFromLauncher(tester);
    await enterLyricsMode(tester);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    expect(find.byType(PlayerPage), findsOneWidget, reason: '第一次返回只关闭歌词');
    expect(find.byKey(const Key('lyrics-close')), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    await drainImageCacheTimers(tester);

    expect(find.byType(PlayerPage), findsNothing);
    expect(find.byKey(const Key('open-player')), findsOneWidget);
  });

  testWidgets('封面提供图片语义标签', (tester) async {
    final handle = tester.ensureSemantics();
    harness.playback.seedPlayingTrack();
    await pumpLauncher(tester);
    await openPlayerFromLauncher(tester);
    final semantics = tester.getSemantics(
      find.byKey(const Key('player-cover')),
    );
    expect(semantics.label, contains('播放封面'));
    handle.dispose();
  });

  testWidgets('封面模式下滑手势退出播放页', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpLauncher(tester);
    await openPlayerFromLauncher(tester);

    await tester.drag(
      find.byKey(const Key('player-cover')),
      const Offset(0, 260),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    await drainImageCacheTimers(tester);

    expect(find.byType(PlayerPage), findsNothing);
    expect(find.byKey(const Key('open-player')), findsOneWidget);
  });

  testWidgets('真实播放页路由下滑过程中下层界面保持渲染（非黑屏）', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpRouteLauncher(tester);
    await openPlayerFromRoute(tester);

    expect(find.byType(PlayerPage), findsOneWidget);
    // 播放页路由必须保持下层页面处于舞台中（非 opaque）。若路由 opaque，
    // Overlay 会把下层移出舞台，下滑时播放页下方只能看到黑色。
    expect(
      find.byKey(const Key('open-player-route')),
      findsOneWidget,
      reason: '播放页路由不应遮挡下层页面的渲染',
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-cover'))),
    );
    // 位移低于退出阈值（屏高 16%），松手后应回弹。
    await gesture.moveBy(const Offset(0, 100));
    await tester.pump();

    expect(find.byType(PlayerPage), findsOneWidget);
    expect(
      find.byKey(const Key('open-player-route')),
      findsOneWidget,
      reason: '下划过程中下层界面应保持可见',
    );

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    await drainImageCacheTimers(tester);

    expect(find.byType(PlayerPage), findsOneWidget);
    expect(find.byKey(const Key('open-player-route')), findsOneWidget);
  });

  testWidgets('无歌词封面模式：不渲染歌词预览区，标题行正常显示', (tester) async {
    harness.playback.seedPlayingTrack(withLyric: false);
    await pumpPlayer(tester);

    expect(find.byKey(const Key('player-lyrics-preview-area')), findsNothing);
    expect(find.byKey(const Key('player-lyrics-preview')), findsNothing);
    expect(find.byKey(const Key('player-lyrics-empty')), findsNothing);
    expect(find.textContaining('生成 ASR'), findsNothing);
    expect(find.text('暂无歌词'), findsNothing);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    // 无歌词时标题行（曲目名 / 作品名 / 路径）仍在。
    expect(find.byKey(const Key('player-track-title')), findsOneWidget);
    expect(find.byKey(const Key('player-work-title')), findsOneWidget);
  });

  testWidgets('歌词模式空态：选择关闭字幕后仅显示暂无歌词', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await enterLyricsMode(tester);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);

    await openLyricSourceSheet(tester);
    await tester.tap(find.byKey(const Key('lyric-source-none')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
    expect(find.text('暂无歌词'), findsOneWidget);
    expect(find.byKey(const Key('lyrics-empty-asr')), findsNothing);
    expect(find.byKey(const Key('lyrics-generate-asr')), findsNothing);
    expect(find.textContaining('生成 ASR'), findsNothing);
  });

  testWidgets('缓冲时播放键外围显示环形进度', (tester) async {
    harness.playback.seedPlayingTrack();
    harness.playback.seed(buffering: true);
    await pumpPlayer(tester);

    expect(
      find.descendant(
        of: find.byKey(const Key('player-play-pause')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
  });

  testWidgets('歌词模式默认跟随（不显示每行结束时间）', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await enterLyricsMode(tester);

    // 恢复跟随按钮已删除；跟随时不显示行末结束时间。
    expect(find.byKey(const Key('lyrics-follow-button')), findsNothing);
    expect(find.byKey(const ValueKey('lyrics-cue-time-0')), findsNothing);
    expect(find.byKey(const ValueKey('lyrics-line-0')), findsOneWidget);
  });

  testWidgets('睡眠模式面板可打开并选择播完当前', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-sleep')));
    await pumpFrames(tester, count: 6);
    expect(find.text('睡眠模式'), findsWidgets);
    expect(find.text('播完当前曲目'), findsWidgets);

    await tester.tap(find.text('播完当前曲目').last);
    await tester.pump();
    expect(harness.playback.calls.any((c) => c.contains('endOfTrack')), isTrue);
  });

  testWidgets('沉浸式播放列表显示队列曲目并可关闭', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-queue')));
    // 竖屏使用三页横向 PageView 平移过渡：过渡中途队列与封面并存，动画结束后仅留队列页。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const Key('player-portrait-pager')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 280));
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('player-sleep')), findsNothing);
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsNothing);
    // 播放列表页顶栏不再显示「播放列表」标题字样，仅保留收起按钮。
    expect(find.text('播放列表'), findsNothing);
    expect(find.textContaining('当前播放队列 · 3 首'), findsOneWidget);
    // 第 19 轮：删除「长按拖动排序」提示文案（长按拖动功能本身保留，
    // 由下方「队列长按拖动」用例覆盖）；标题「当前播放队列 · N 首」保留。
    expect(find.text('长按拖动排序'), findsNothing);
    expect(find.textContaining('长按拖动排序'), findsNothing);
    expect(find.text('Track2 第2轨'), findsWidgets);
    expect(find.text('Track3 第3轨'), findsWidgets);
    expect(find.byKey(const Key('player-queue-item-1')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-close')), findsOneWidget);
    // 第六轮：移除「最近播放」分区，每项之间有分割线。
    expect(find.textContaining('最近播放'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('player-queue-list')),
        matching: find.byType(Divider),
      ),
      findsNWidgets(2),
    );

    await tester.tap(find.byKey(const Key('player-queue-close')));
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('player-queue-list')), findsNothing);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
  });

  testWidgets('播放列表按钮高亮：同宽占位、切换过程平滑变色、前后控件不位移（深/浅双模式）', (tester) async {
    Future<void> verifyMode(ThemeMode themeMode) async {
      harness.playback.seedPlayingTrack();
      await pumpPlayer(tester, themeMode: themeMode);

      final queueFinder = find.byKey(const Key('player-queue'));
      final nextFinder = find.byKey(const Key('player-next'));
      final inactiveRect = tester.getRect(queueFinder);
      final nextRect = tester.getRect(nextFinder);
      final inactiveIcon = tester.widget<Icon>(
        find.descendant(of: queueFinder, matching: find.byType(Icon)),
      );

      await tester.tap(queueFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      // 切换过渡中途：底部播放列表按钮高亮圆呈中间透明度，平滑变色。
      final midCircle = tester
          .widgetList<Container>(
            find.descendant(of: queueFinder, matching: find.byType(Container)),
          )
          .where(
            (c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).shape == BoxShape.circle,
          )
          .single;
      final midColor = (midCircle.decoration! as BoxDecoration).color!;
      expect(midColor.a, greaterThan(0.05));
      expect(midColor.a, lessThan(0.99));

      await tester.pump(const Duration(milliseconds: 280));
      await pumpFrames(tester, count: 4);
      final activeQueueFinder = find.byKey(const Key('player-queue'));
      expect(tester.getRect(activeQueueFinder), inactiveRect);
      expect(tester.getRect(nextFinder), nextRect);
      final activeIcon = tester.widget<Icon>(
        find.descendant(of: activeQueueFinder, matching: find.byType(Icon)),
      );
      final activeContainer = tester
          .widgetList<Container>(
            find.descendant(
              of: activeQueueFinder,
              matching: find.byType(Container),
            ),
          )
          .where(
            (c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).shape == BoxShape.circle,
          )
          .single;
      final scheme = Theme.of(tester.element(activeQueueFinder)).colorScheme;
      final expectedActiveIcon = themeMode == ThemeMode.dark
          ? Colors.black
          : scheme.surface;
      final expectedActiveFill = themeMode == ThemeMode.dark
          ? Colors.white
          : scheme.onSurface;
      expect(
        (activeContainer.decoration! as BoxDecoration).color,
        expectedActiveFill,
      );
      expect(activeIcon.color, expectedActiveIcon);
      expect(inactiveIcon.color, isNot(expectedActiveIcon));

      await tester.tap(find.byKey(const Key('player-queue-close')));
      await settlePortraitSlide(tester);
      expect(
        tester.getRect(find.byKey(const Key('player-queue'))),
        inactiveRect,
      );
    }

    await verifyMode(ThemeMode.dark);
    await verifyMode(ThemeMode.light);
  });

  testWidgets('播放列表项菜单：下一首 / 上移 / 下移 / 从队列移除', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await toggleQueueAndSettle(tester);

    await tester.tap(find.byKey(const Key('player-queue-item-more-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('player-queue-menu-next')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-menu-up')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-menu-down')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-menu-remove')), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-queue-menu-remove')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.playback.calls, contains('removeAt:1'));
    expect(harness.playback.queue.length, 2);

    // 上移 / 下移。
    await tester.tap(find.byKey(const Key('player-queue-item-more-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('player-queue-menu-up')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.playback.calls, contains('move:1->0'));
  });

  testWidgets('队列长按拖动：向上拖动调整播放顺序，当前播放项与进度不变', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    final originalCurrent = harness.playback.current!;
    final originalPosition = harness.playback.position;
    await toggleQueueAndSettle(tester);

    // 把第 3 首拖到列表最上方：向上拖动时 newIndex 即最终位置 0。
    final dropAt = tester.getCenter(
      find.byKey(const Key('player-queue-item-0')),
    );
    await longPressDragQueueItem(tester, 2, dropAt);

    expect(harness.playback.calls, contains('move:2->0'));
    expect(harness.playback.queue.map((track) => track.trackTitle).toList(), [
      'Track3 第3轨',
      'Track1 第1轨',
      'Track2 第2轨',
    ]);
    // 正在播放的曲目不变，仅当前索引跟随队列位置移动。
    expect(harness.playback.current?.trackKey, originalCurrent.trackKey);
    expect(harness.playback.currentIndex, 1);
    expect(harness.playback.position, originalPosition);
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
  });

  testWidgets('队列页不再有「清空」入口；clearQueue API 保留且空态布局不变', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await toggleQueueAndSettle(tester);

    // 列表标题右侧按钮 / 菜单项 / 确认弹窗均已移除。
    expect(find.byKey(const Key('player-queue-clear')), findsNothing);
    expect(find.byKey(const Key('player-queue-clear-confirm')), findsNothing);
    expect(find.text('清空'), findsNothing);
    expect(find.text('清空播放队列'), findsNothing);

    // controller.clearQueue 仍保留（供其它逻辑使用）：清空后队列页空态照常，
    // 且空态下依然没有清空入口。
    await harness.playback.clearQueue();
    await pumpFrames(tester, count: 4);
    expect(harness.playback.queue, isEmpty);
    expect(find.textContaining('队列是空的'), findsOneWidget);
    expect(find.byKey(const Key('player-queue-clear')), findsNothing);
    expect(find.byKey(const Key('player-queue-close')), findsOneWidget);
  });

  testWidgets('竖屏三页横向平移无缝衔接：左播放列表 / 中封面 / 右歌词，拖动中两层并存', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    // 默认在中间封面页。
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-list')), findsNothing);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsNothing);

    // 从封面页左滑进入右侧歌词页（拖动中封面与歌词并存平移）。
    final toLyrics = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-cover'))),
    );
    await tester.pump();
    await toLyrics.moveBy(const Offset(-80, 0));
    await tester.pump();
    await toLyrics.moveBy(const Offset(-140, 0));
    await tester.pump();
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
    await toLyrics.up();
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsNothing);

    // 从右侧歌词页右滑回到中间封面页。
    final backToCover = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('lyrics-fullscreen'))),
    );
    await tester.pump();
    await backToCover.moveBy(const Offset(100, 0));
    await tester.pump();
    await backToCover.moveBy(const Offset(140, 0));
    await tester.pump();
    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    await backToCover.up();
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsNothing);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);

    // 从中间封面页右滑进入左侧播放列表页。
    final toQueue = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-cover'))),
    );
    await tester.pump();
    await toQueue.moveBy(const Offset(100, 0));
    await tester.pump();
    await toQueue.moveBy(const Offset(140, 0));
    await tester.pump();
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    await toQueue.up();
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsNothing);

    // 在队列曲目行上直接左滑可无缝滑回封面页（不被行左滑删除抢占）。
    final queueBack = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-queue-item-1'))),
    );
    await tester.pump();
    await queueBack.moveBy(const Offset(-100, 0));
    await tester.pump();
    await queueBack.moveBy(const Offset(-140, 0));
    await tester.pump();
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    await queueBack.up();
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-list')), findsNothing);
    expect(harness.playback.queue.length, 3);
  });

  testWidgets('三段布局：底部控制栏单实例、三页切换/滑动时位置不变', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    final pauseFinder = find.byKey(const Key('player-play-pause'));
    final bottomFinder = find.byKey(const Key('player-bottom-controls'));
    final pauseRect = tester.getRect(pauseFinder);
    final bottomRect = tester.getRect(bottomFinder);

    // 切到右侧歌词页：底部控制栏始终只有一份且位置不变。
    await enterLyricsMode(tester);
    expect(find.byKey(const Key('player-back')), findsNothing);
    expect(find.byKey(const Key('lyrics-close')), findsOneWidget);
    expect(bottomFinder, findsOneWidget);
    expect(pauseFinder, findsOneWidget);
    expect(find.byKey(const Key('player-queue')), findsOneWidget);
    expect(find.byKey(const Key('player-ab-loop')), findsOneWidget);
    expect(find.byKey(const Key('player-favorite')), findsOneWidget);
    expect(find.byKey(const Key('player-lyric-source')), findsOneWidget);
    expect(find.byKey(const Key('player-work-detail')), findsOneWidget);
    expect(tester.getRect(pauseFinder), pauseRect);
    expect(tester.getRect(bottomFinder), bottomRect);

    // 滑动返回封面过程中：仅中间内容层并存平移，底部控制栏仍单实例且位置不变。
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('lyrics-fullscreen'))),
    );
    await tester.pump();
    await gesture.moveBy(const Offset(100, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(140, 0));
    await tester.pump();
    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    expect(bottomFinder, findsOneWidget);
    expect(pauseFinder, findsOneWidget);
    expect(tester.getRect(pauseFinder), pauseRect);
    expect(tester.getRect(bottomFinder), bottomRect);

    await gesture.up();
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsNothing);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    expect(bottomFinder, findsOneWidget);
    expect(tester.getRect(pauseFinder), pauseRect);
    expect(tester.getRect(bottomFinder), bottomRect);

    // 切到左侧播放列表页：底部控制栏依旧单实例、位置不变。
    await toggleQueueAndSettle(tester);
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
    expect(bottomFinder, findsOneWidget);
    expect(tester.getRect(pauseFinder), pauseRect);
    expect(tester.getRect(bottomFinder), bottomRect);
  });

  testWidgets('标题/队列文本不截断；超长标题三尺寸无 overflow', (tester) async {
    final longTitle = '这是一个非常长的曲目标题用来验证不截断与跑马灯' * 3;
    harness.playback.seedPlayingTrack(
      track: TestData.playbackTrack(title: longTitle),
    );

    for (final size in [
      const Size(360, 640),
      const Size(393, 852),
      const Size(800, 1280),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(harness.app(PlayerPage(key: ValueKey(size))));
      await pumpFrames(tester, count: 8);
      await settleRealAsync(tester, ms: 40);
      await pumpFrames(tester, count: 4);
      expect(tester.takeException(), isNull, reason: '长标题 $size 异常');
      expect(find.byKey(const Key('player-track-title')), findsOneWidget);

      final trackTitle = tester.widget<Text>(
        find
            .descendant(
              of: find.byKey(const Key('player-track-title')),
              matching: find.byType(Text),
            )
            .first,
      );
      expect(trackTitle.maxLines, isNull);
      expect(trackTitle.overflow, isNot(TextOverflow.ellipsis));
      final workTitle = tester.widget<Text>(
        find
            .descendant(
              of: find.byKey(const Key('player-work-title')),
              matching: find.byType(Text),
            )
            .first,
      );
      expect(workTitle.maxLines, isNull);
      final pathText = tester.widget<Text>(
        find.byKey(const Key('player-path')),
      );
      expect(pathText.maxLines, isNull);
    }

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 队列项标题同样不截断。
    await tester.pumpWidget(harness.app(const PlayerPage()));
    await pumpFrames(tester, count: 8);
    await toggleQueueAndSettle(tester);
    final queueTitle = tester.widget<Text>(find.text(longTitle).first);
    expect(queueTitle.maxLines, isNull);
  });

  testWidgets('歌词单语言显示且无文字阴影', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    // 封面预览只显示当前歌词一句的文本（标点小句换行后合并还原一致），不再混合原文/译文。
    final previewTexts = tester.widgetList<Text>(
      find.descendant(
        of: find.byKey(const Key('player-lyrics-preview')),
        matching: find.byType(Text),
      ),
    );
    expect(previewTexts, hasLength(1));
    for (final text in previewTexts) {
      expect(text.data?.replaceAll('\n', ''), '夜里下起了小雨，街道安静得只剩下雨声。');
      expect(text.style?.shadows ?? const <Shadow>[], isEmpty);
      expect(text.maxLines, isNull);
      expect(text.overflow, isNot(TextOverflow.ellipsis));
    }

    // 小屏下预览经 FittedBox 自适应，不溢出。
    tester.view.physicalSize = const Size(360, 640);
    await pumpFrames(tester, count: 4);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(390, 844);
    await pumpFrames(tester, count: 4);

    await enterLyricsMode(tester);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);

    final fullscreenWidgets = find.byKey(const Key('lyrics-fullscreen'));
    final animatedStyles = tester.widgetList<AnimatedDefaultTextStyle>(
      find.descendant(
        of: fullscreenWidgets,
        matching: find.byType(AnimatedDefaultTextStyle),
      ),
    );
    expect(animatedStyles, isNotEmpty);
    for (final widget in animatedStyles) {
      expect(widget.style.shadows ?? const <Shadow>[], isEmpty);
      // 单语言：不再有译文下方的 13.5px 原文小字。
      expect(widget.style.fontSize, isNot(closeTo(13.5, 0.01)));
    }
    final activeStyle = tester
        .widget<AnimatedDefaultTextStyle>(
          find
              .descendant(
                of: find.byKey(const ValueKey('lyrics-line-0')),
                matching: find.byType(AnimatedDefaultTextStyle),
              )
              .first,
        )
        .style;
    expect(activeStyle.fontSize, 24);
    expect(activeStyle.fontWeight, FontWeight.w600);

    final fullscreenTexts = tester.widgetList<Text>(
      find.descendant(of: fullscreenWidgets, matching: find.byType(Text)),
    );
    for (final text in fullscreenTexts) {
      expect(text.style?.shadows ?? const <Shadow>[], isEmpty);
      expect(text.maxLines, isNull);
      expect(text.overflow, isNot(TextOverflow.ellipsis));
    }
  });

  testWidgets('播放列表名显示在歌词页顶部第一行标题（封面页顶栏不再显示标题）', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    // 封面页顶栏已去掉标题；标题只属于歌词页。
    expect(find.byKey(const Key('player-work-title-bar')), findsNothing);
    expect(find.byKey(const Key('player-playlist-title')), findsNothing);

    await enterLyricsMode(tester);
    expect(find.byKey(const Key('player-work-title-bar')), findsOneWidget);
    expect(find.byKey(const Key('player-playlist-title')), findsNothing);

    harness.playbackSource.setPlaylistName('我的播放列表');
    await tester.pump();
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('player-playlist-title')), findsOneWidget);
    expect(find.text('我的播放列表'), findsWidgets);
    expect(find.byKey(const Key('player-work-title-bar')), findsNothing);
    // 列表名同样不再跑马灯：普通可换行 Text。
    final playlistText = tester.widget<Text>(
      find.byKey(const Key('player-playlist-title')),
    );
    expect(playlistText.softWrap, isTrue);
    expect(playlistText.maxLines, isNull);
    expect(
      find.descendant(
        of: find.byKey(const Key('player-playlist-title')),
        matching: find.byType(MarqueeText),
      ),
      findsNothing,
    );

    // 长列表名完整换行（不截断、不横向滚动），标题区高度自适应。
    const longPlaylistName = '一个非常非常长的播放列表名称用来验证歌词页第一行可以完整换行显示';
    harness.playbackSource.setPlaylistName(longPlaylistName);
    await tester.pump();
    await pumpFrames(tester, count: 4);
    expect(
      tester.getRect(find.byKey(const Key('player-playlist-title'))).height,
      greaterThan(20),
    );
    expect(tester.takeException(), isNull);

    harness.playbackSource.clear();
    await tester.pump();
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('player-work-title-bar')), findsOneWidget);
  });
  testWidgets('收藏按钮：点击自动标记进度「在听」', (tester) async {
    harness.playback.seedPlayingTrack();
    await tester.runAsync(() => harness.auth.login('u', 'p'));
    await tester.pump();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-favorite')));
    await tester.pump();
    await pumpFrames(tester, count: 6);
    await flushTimers(tester);

    final work = harness.playback.currentWork!;
    expect(harness.api.putReviewCalls, isNotEmpty);
    expect(harness.api.putReviewCalls.last.progress, 'listening');
    expect(harness.userReviews.snapshotForWork(work).progress, 'listening');
  });

  testWidgets('播放错误显示提示', (tester) async {
    harness.playback.seedPlayingTrack();
    harness.playback.fail('网络连接失败');
    await pumpPlayer(tester);

    expect(find.textContaining('网络连接失败'), findsWidgets);
  });

  testWidgets('封面宽度有/无歌词一致（取较大的无歌词宽度），标题行间距符合预期', (tester) async {
    for (final size in [
      const Size(390, 844),
      const Size(360, 800),
      const Size(360, 640),
      const Size(375, 667),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      harness.playback.seedPlayingTrack();
      await tester.pumpWidget(
        harness.app(
          PlayerPage(
            key: ValueKey<String>('lyric-${size.width}x${size.height}'),
          ),
        ),
      );
      await pumpFrames(tester, count: 8);
      await settleRealAsync(tester, ms: 40);
      await pumpFrames(tester, count: 4);
      await drainImageCacheTimers(tester);
      final withLyricRect = tester.getRect(
        find.byKey(const Key('player-cover-box')),
      );
      final withLyric = withLyricRect.size;
      final lyricCoverBottom = withLyricRect.bottom;
      final lyricTitleTop = tester
          .getRect(find.byKey(const Key('player-track-title')))
          .top;
      final previewRect = tester.getRect(
        find.byKey(const Key('player-lyrics-preview-area')),
      );
      final coverToTitleGap = lyricTitleTop - lyricCoverBottom;
      // 有歌词：封面与标题行始终保持紧凑接近，高屏将「封面 + 标题」整体适当下移，
      // 避免单句歌词区过大过空。
      expect(
        coverToTitleGap,
        inInclusiveRange(6, 20),
        reason: '$size 有歌词时封面与标题行应紧密相邻（实测 $coverToTitleGap）',
      );
      if (size.height >= 800) {
        expect(
          previewRect.height,
          inInclusiveRange(80, 210),
          reason: '$size 高屏单句歌词区域应保持适度紧凑（实测 ${previewRect.height}）',
        );
      } else {
        expect(
          previewRect.height,
          greaterThanOrEqualTo(60),
          reason: '$size 小屏有歌词时应保留足够单句歌词高度（实测 ${previewRect.height}）',
        );
      }

      harness.playback.seedPlayingTrack(withLyric: false);
      await tester.pumpWidget(
        harness.app(
          PlayerPage(key: ValueKey<String>('no-${size.width}x${size.height}')),
        ),
      );
      await pumpFrames(tester, count: 8);
      await settleRealAsync(tester, ms: 40);
      await pumpFrames(tester, count: 4);
      await drainImageCacheTimers(tester);
      final withoutLyricRect = tester.getRect(
        find.byKey(const Key('player-cover-box')),
      );
      final withoutLyric = withoutLyricRect.size;

      expect(
        withLyric.width,
        closeTo(withoutLyric.width, 0.5),
        reason: '$size 有/无歌词封面宽度应一致',
      );
      expect(withLyric.height, closeTo(withoutLyric.height, 0.5));
      // 有歌词时封面顶缘应高于无歌词居中位置，同时在高屏不紧贴顶栏。
      expect(
        withLyricRect.top,
        lessThanOrEqualTo(withoutLyricRect.top + 0.5),
        reason: '$size 有歌词时封面位置应高于无歌词居中位置',
      );
      if (size.height >= 800) {
        final backBottom = tester
            .getRect(find.byKey(const Key('player-back')))
            .bottom;
        expect(
          withLyricRect.top - backBottom,
          greaterThan(20),
          reason: '$size 高屏有歌词时封面与标题应略微下移而非紧贴顶栏',
        );
      }
      // 取「无歌词时较大的宽度」：左右各 18 的页面 padding 之后占满。
      expect(withoutLyric.width, closeTo(size.width - 36, 0.5));

      // 无歌词：标题行上下留出接近的 padding。
      final coverBottom = tester
          .getRect(find.byKey(const Key('player-cover-box')))
          .bottom;
      final titleTop = tester
          .getRect(find.byKey(const Key('player-track-title')))
          .top;
      final pathBottom = tester
          .getRect(find.byKey(const Key('player-path')))
          .bottom;
      final secondaryTop = tester
          .getRect(find.byKey(const Key('player-sleep')))
          .top;
      final gapAbove = titleTop - coverBottom;
      final gapBelow = secondaryTop - pathBottom;
      expect(
        (gapBelow - gapAbove).abs(),
        lessThan(6),
        reason: '$size 无歌词时标题行上下 padding 应接近（$gapAbove vs $gapBelow）',
      );
      expect(tester.takeException(), isNull, reason: '$size 布局异常');
    }
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });

  testWidgets('封面页顶栏无标题；歌词页顶部两行标题（作品名在文件名上方）随歌词层移动', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    // 封面页顶栏只有返回/更多，不再显示标题；封面页也不受影响。
    expect(find.byKey(const Key('player-back')), findsOneWidget);
    expect(find.byKey(const Key('player-more')), findsOneWidget);
    expect(find.byKey(const Key('player-work-title-bar')), findsNothing);
    expect(find.byKey(const Key('lyrics-track-title')), findsNothing);
    expect(find.byType(PlayerCoverThumb), findsNothing);
    expect(find.byKey(const Key('lyrics-heading-cover')), findsNothing);

    await enterLyricsMode(tester);
    // 歌词页标题区不再有封面缩略图。
    expect(find.byType(PlayerCoverThumb), findsNothing);
    expect(find.byKey(const Key('lyrics-heading-cover')), findsNothing);
    final workFinder = find.byKey(const Key('player-work-title-bar'));
    final fileFinder = find.byKey(const Key('lyrics-track-title'));
    expect(workFinder, findsOneWidget);
    expect(fileFinder, findsOneWidget);
    // 作品名行不再跑马灯（可换行普通文本）。
    expect(
      find.descendant(of: workFinder, matching: find.byType(MarqueeText)),
      findsNothing,
    );
    // 作品名在文件名上方。
    final workRect = tester.getRect(workFinder);
    final fileRect = tester.getRect(fileFinder);
    expect(workRect.top, lessThan(fileRect.top));

    // 右滑返回封面：标题行属于歌词层，跟手一起移动。
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('lyrics-fullscreen'))),
    );
    await tester.pump();
    // 首个 move 只触发 drag start，后续 move 才产生跟手位移。
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    final movedRect = tester.getRect(fileFinder);
    expect(movedRect.left, greaterThan(fileRect.left + 60));
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('歌词页文件名：字号加大、完整换行不跑马灯；长名多行时歌词区下移且不溢出', (tester) async {
    // 长文件名（测试字体每个字符宽度 = 字号，43 字在手机宽度下必然换行）。
    const longName = '【简体中文版】雨夜咖啡馆～温柔的耳语与低语～第三轨完整版特别收录.mp3（追加特别篇）';
    harness.playback.seedPlayingTrack(
      track: TestData.playbackTrack(title: longName),
    );
    await pumpPlayer(tester);
    await enterLyricsMode(tester);

    final fileFinder = find.byKey(const Key('lyrics-track-title'));
    expect(fileFinder, findsOneWidget);
    // 第一行作品名第 20 轮起不再跑马灯：可换行普通文本（不截断、不横向滚动）。
    final workFinder = find.byKey(const Key('player-work-title-bar'));
    expect(
      find.descendant(of: workFinder, matching: find.byType(MarqueeText)),
      findsNothing,
    );
    final workText = tester.widget<Text>(
      find.descendant(of: workFinder, matching: find.byType(Text)).first,
    );
    expect(workText.softWrap, isTrue);
    expect(workText.maxLines, isNull);
    expect(workText.overflow, isNot(TextOverflow.ellipsis));
    // 作品名行仍在文件名上方（标题区不含封面）。
    expect(
      tester.getRect(workFinder).top,
      lessThan(tester.getRect(fileFinder).top),
    );
    expect(find.byType(PlayerCoverThumb), findsNothing);

    // 第二行文件名不再走跑马灯（无横向滚动动画），改为可换行文本。
    expect(
      find.descendant(of: fileFinder, matching: find.byType(MarqueeText)),
      findsNothing,
    );
    final fileText = tester.widget<Text>(
      find.descendant(of: fileFinder, matching: find.byType(Text)).first,
    );
    expect(fileText.data, longName);
    expect(fileText.softWrap, isTrue);
    expect(fileText.maxLines, isNull);
    expect(fileText.overflow, isNot(TextOverflow.ellipsis));
    // 字号大于原 titleSmall 的 14sp（本轮 16 / 17sp），且保持 w600。
    expect(fileText.style?.fontSize, greaterThanOrEqualTo(16));
    expect(fileText.style?.fontWeight, FontWeight.w600);

    final longRect = tester.getRect(fileFinder);
    final longLyricsRect = tester.getRect(
      find.byKey(const Key('lyrics-fullscreen')),
    );
    // 长文件名完整换行为多行：标题高度明显超过单行。
    expect(longRect.height, greaterThan(30));
    // 歌词区整体位于标题下方，不重叠、不遮挡。
    expect(longLyricsRect.top, greaterThanOrEqualTo(longRect.bottom));

    // 换回短文件名：标题区高度自适应收窄，歌词区相应平滑上移。
    harness.playback.seedPlayingTrack(track: TestData.playbackTrack());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await pumpFrames(tester, count: 4);
    final shortRect = tester.getRect(fileFinder);
    final shortLyricsRect = tester.getRect(
      find.byKey(const Key('lyrics-fullscreen')),
    );
    expect(shortRect.height, lessThan(longRect.height));
    expect(shortLyricsRect.top, lessThan(longLyricsRect.top));
    expect(tester.takeException(), isNull);

    // 小屏（360x640）+ 长文件名：多行标题不溢出，歌词区仍完整位于其下方。
    harness.playback.seedPlayingTrack(
      track: TestData.playbackTrack(title: longName),
    );
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(
      harness.app(
        const PlayerPage(key: ValueKey<String>('lyrics-heading-small')),
      ),
    );
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    await pumpFrames(tester, count: 4);
    await drainImageCacheTimers(tester);
    await enterLyricsMode(tester);
    expect(tester.takeException(), isNull);
    final smallRect = tester.getRect(fileFinder);
    final smallLyricsRect = tester.getRect(
      find.byKey(const Key('lyrics-fullscreen')),
    );
    expect(smallRect.height, greaterThan(30));
    expect(smallLyricsRect.top, greaterThanOrEqualTo(smallRect.bottom));
  });

  testWidgets('歌词页标题区：可换行作品名（无跑马灯、无封面、长名不溢出）', (tester) async {
    // 长作品名（清洗掉【】后仍足够长，在手机宽度下必然换行）。
    const longWorkTitle = '【简体中文版】雨夜咖啡馆～温柔的耳语与低语～第三轨完整版特别收录追加特别篇（含夜间限定特典）';
    harness.playback.seedPlayingTrack();
    harness.playback.seed(currentWork: TestData.work(0, title: longWorkTitle));
    await pumpPlayer(tester);
    // 封面页不渲染歌词页标题区（封面页逻辑不受影响）。
    expect(find.byType(PlayerCoverThumb), findsNothing);
    expect(find.byKey(const Key('lyrics-heading-cover')), findsNothing);

    await enterLyricsMode(tester);
    // 歌词页标题区不再有封面缩略图。
    expect(find.byType(PlayerCoverThumb), findsNothing);
    expect(find.byKey(const Key('lyrics-heading-cover')), findsNothing);

    final workFinder = find.byKey(const Key('player-work-title-bar'));
    final fileFinder = find.byKey(const Key('lyrics-track-title'));
    expect(workFinder, findsOneWidget);
    expect(fileFinder, findsOneWidget);
    // 作品名行：不再跑马灯，普通可换行文本（softWrap、不限行、不截断）。
    expect(find.byType(MarqueeText), findsNothing);
    final workText = tester.widget<Text>(
      find.descendant(of: workFinder, matching: find.byType(Text)).first,
    );
    expect(workText.data, contains('雨夜咖啡馆'));
    expect(workText.data, isNot(contains('【')));
    expect(workText.softWrap, isTrue);
    expect(workText.maxLines, isNull);
    expect(workText.overflow, isNot(TextOverflow.ellipsis));
    // 长作品名完整换行为多行（labelSmall 11sp * 1.3 ≈ 14.3 单行）。
    final workRect = tester.getRect(workFinder);
    expect(workRect.height, greaterThan(20));
    // 作品名在文件名上方；歌词区完整位于标题区下方。
    final fileRect = tester.getRect(fileFinder);
    expect(workRect.top, lessThan(fileRect.top));
    expect(
      tester.getRect(find.byKey(const Key('lyrics-fullscreen'))).top,
      greaterThanOrEqualTo(fileRect.bottom),
    );
    expect(tester.takeException(), isNull);

    // 小屏（360x640，compact）：长作品名多行仍不溢出、歌词区不被遮挡。
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(
      harness.app(
        const PlayerPage(key: ValueKey<String>('long-work-title-small')),
      ),
    );
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    await pumpFrames(tester, count: 4);
    await drainImageCacheTimers(tester);
    await enterLyricsMode(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(PlayerCoverThumb), findsNothing);
    final smallWorkRect = tester.getRect(workFinder);
    expect(smallWorkRect.height, greaterThan(20));
    expect(
      tester.getRect(find.byKey(const Key('lyrics-fullscreen'))).top,
      greaterThanOrEqualTo(tester.getRect(fileFinder).bottom),
    );
    expect(find.byType(MarqueeText), findsNothing);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });

  testWidgets('更多菜单：无全屏遮罩，菜单自身毛玻璃（降级回落不透明），小图标左对齐文字居中', (tester) async {
    AppEffects.glassEnabled = true;
    addTearDown(() => AppEffects.glassEnabled = true);

    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    await tester.tap(find.byKey(const Key('player-more')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    final menu = find.byKey(const Key('player-more-menu'));
    expect(menu, findsOneWidget);

    // 无半透明全屏遮罩：仅菜单自身包含 BackdropFilter，无全屏 BackdropFilter。
    expect(
      find.descendant(of: menu, matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: menu, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    final barriers = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .where((b) => b.color != null && b.color!.a > 0)
        .toList();
    expect(barriers, isEmpty);

    // 前置小图标左对齐、文字在图标右侧区域内居中对齐且无多余右侧大空白。
    final menuRect = tester.getRect(menu);
    final sleepIconRect = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('player-more-sleep')),
        matching: find.byType(Icon),
      ),
    );
    final volumeIconRect = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('player-more-volume')),
        matching: find.byType(Icon),
      ),
    );
    expect(sleepIconRect.left, closeTo(volumeIconRect.left, 0.5));

    final sleepTextRect = tester.getRect(find.text('睡眠模式'));
    final volumeTextRect = tester.getRect(find.text('音量'));
    final qualityTextRect = tester.getRect(find.text('音质与缓存'));
    expect(sleepTextRect.center.dx, closeTo(qualityTextRect.center.dx, 1.0));
    expect(volumeTextRect.center.dx, closeTo(qualityTextRect.center.dx, 1.0));
    expect(menuRect.right - qualityTextRect.right, lessThanOrEqualTo(18.0));

    // 降级关闭毛玻璃：菜单移除 BackdropFilter，背景回落不透明。
    AppEffects.glassEnabled = false;
    await tester.pump();
    expect(
      find.descendant(of: menu, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    final decorated = tester.widget<DecoratedBox>(
      find.descendant(of: menu, matching: find.byType(DecoratedBox)).first,
    );
    final boxColor = (decorated.decoration as BoxDecoration).color!;
    expect(boxColor.a, equals(1.0));

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('队列全部来自同一作品时不重复显示作品名；混合作品时保留', (tester) async {
    // 默认队列 3 首均来自 workId=1707990。
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await toggleQueueAndSettle(tester);

    final queueList = find.byKey(const Key('player-queue-list'));
    for (var i = 0; i < 3; i++) {
      expect(
        find.byKey(Key('player-queue-work-title-$i')),
        findsNothing,
        reason: '同作品队列不应逐行重复作品名',
      );
      final tile = tester.widget<ListTile>(
        find.byKey(Key('player-queue-item-$i')),
      );
      expect(tile.subtitle, isNull);
    }
    await tester.tap(find.byKey(const Key('player-queue-close')));
    await settlePortraitSlide(tester);

    // 混合作品：保留每条作品名。
    final otherWorkTrack = PlaybackTrack(
      workId: 1800000,
      workTitle: '另一部作品',
      workNo: 'RJ01800000',
      trackKey: '1800000/2001',
      trackTitle: '另一作品的曲目',
      url: 'https://example.com/other.mp3',
      duration: const Duration(minutes: 3),
      index: 0,
      trackCount: 1,
    );
    harness.playback.seed(
      queue: [TestData.playbackTrack(), otherWorkTrack],
      currentIndex: 0,
    );
    await tester.pump();
    await toggleQueueAndSettle(tester);
    expect(
      find.descendant(
        of: queueList,
        matching: find.byKey(const Key('player-queue-work-title-0')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: queueList,
        matching: find.byKey(const Key('player-queue-work-title-1')),
      ),
      findsOneWidget,
    );
    expect(find.text('另一部作品'), findsWidgets);
  });

  testWidgets('歌词自由滚动后 4 秒无操作自动恢复跟随（恢复按钮已删除）', (tester) async {
    harness.playback.seedPlayingTrack(lyric: TestData.longLyric());
    await pumpPlayer(tester);
    await enterLyricsMode(tester);

    expect(find.byKey(const Key('lyrics-follow-button')), findsNothing);
    // 跟随时不显示每行末尾的结束时间（非跟随状态才会出现，作为跟随状态探针）。
    final cueTimes = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'lyrics-cue-time-',
          ),
    );
    expect(cueTimes, findsNothing);

    // 自由滚动 → 停止跟随（行末时间出现）。
    await tester.fling(
      find.byType(ListView).first,
      const Offset(0, -600),
      1200,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    expect(find.byKey(const Key('lyrics-follow-button')), findsNothing);
    expect(cueTimes, findsWidgets);

    // 3.5 秒未到 4 秒：仍不跟随。
    await tester.pump(const Duration(milliseconds: 3500));
    expect(cueTimes, findsWidgets);

    // 超过 4 秒无操作：自动恢复跟随，时间戳平滑收起后移除。
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 280));
    await pumpFrames(tester, count: 6);
    expect(cueTimes, findsNothing);
    // 等待恢复跟随的滚动动画结束。
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('下滑手势只更新位移通知器，不重建整页与 PlayerBackground', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);
    await drainImageCacheTimers(tester);

    final bgBefore = tester.widget<PlayerBackground>(
      find.byType(PlayerBackground),
    );
    expect(
      find.ancestor(
        of: find.byType(PlayerBackground),
        matching: find.byType(RepaintBoundary),
      ),
      findsWidgets,
    );

    final slideBefore = tester.widget<AnimatedSlide>(
      find.byType(AnimatedSlide),
    );
    expect(slideBefore.offset, Offset.zero);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-cover'))),
    );
    await tester.pump();
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 80));
    await tester.pump();

    final slideDuring = tester.widget<AnimatedSlide>(
      find.byType(AnimatedSlide),
    );
    expect(slideDuring.offset.dy, greaterThan(0));
    final bgDuring = tester.widget<PlayerBackground>(
      find.byType(PlayerBackground),
    );
    expect(identical(bgBefore, bgDuring), isTrue);

    await gesture.up();
    await pumpFrames(tester, count: 6);
    await drainImageCacheTimers(tester);
  });

  testWidgets('1.8x 字体缩放下播放页进度时间行不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    harness.playback.seedPlayingTrack();
    await tester.pumpWidget(
      harness.app(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: const PlayerPage(),
          ),
        ),
      ),
    );
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    await pumpFrames(tester, count: 4);
    await drainImageCacheTimers(tester);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('player-seek')), findsOneWidget);
  });

  testWidgets('合并声道：右上角三点菜单开启后才出现在次级行，点击直接关闭且无徽标与SnackBar', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    final secondaryButton = find.byKey(const Key('player-mono-channel'));
    expect(harness.playback.monoChannelEnabled, isFalse);
    expect(secondaryButton, findsNothing);

    await tester.tap(find.byKey(const Key('player-more')));
    await pumpFrames(tester, count: 6);
    final menuItem = find.byKey(const Key('player-more-mono'));
    expect(menuItem, findsOneWidget);
    expect(find.text('合并声道'), findsOneWidget);

    await tester.tap(menuItem);
    await pumpFrames(tester, count: 6);
    expect(harness.playback.monoChannelEnabled, isTrue);
    expect(harness.playback.calls, contains('setMonoChannelEnabled:true'));
    expect(secondaryButton, findsOneWidget);
    expect(find.text('单'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(secondaryButton);
    await pumpFrames(tester, count: 4);
    expect(harness.playback.monoChannelEnabled, isFalse);
    expect(harness.playback.calls, contains('setMonoChannelEnabled:false'));
    expect(secondaryButton, findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('窄屏（320px）下包含合并声道按钮的次级控件行不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    harness.playback.seedPlayingTrack();
    await harness.playback.setMonoChannelEnabled(true);
    await pumpPlayer(tester);

    expect(find.byKey(const Key('player-mono-channel')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('播放页浅色与深色模式自适应配色、模糊渐变背景、歌词与更多菜单毛玻璃及降级', (tester) async {
    Future<void> verifyMode(ThemeMode mode) async {
      final isDark = mode == ThemeMode.dark;
      harness.playback.seedPlayingTrack();
      await pumpPlayer(tester, themeMode: mode);

      final backFinder = find.byKey(const Key('player-back'));
      final backContext = tester.element(backFinder);
      final theme = Theme.of(backContext);
      expect(theme.brightness, isDark ? Brightness.dark : Brightness.light);
      final colors = PlayerColors.of(backContext);

      final scaffold = tester.widget<Scaffold>(
        find.ancestor(of: backFinder, matching: find.byType(Scaffold)).first,
      );
      expect(scaffold.backgroundColor, colors.scaffoldBackground);

      final gradientBox = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(PlayerBackground),
          matching: find.byType(DecoratedBox),
        ),
      );
      final gradient =
          (gradientBox.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors, colors.backgroundGradientColors);

      final titleText = tester.widget<Text>(
        find
            .descendant(
              of: find.byKey(const Key('player-track-title')),
              matching: find.byType(Text),
            )
            .first,
      );
      expect(titleText.style?.color, colors.foreground);

      final playCircle = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byKey(const Key('player-play-pause')),
              matching: find.byType(Container),
            ),
          )
          .where(
            (c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).shape == BoxShape.circle,
          )
          .single;
      expect(
        (playCircle.decoration! as BoxDecoration).color,
        colors.playButtonFill,
      );
      final playIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('player-play-pause')),
          matching: find.byType(Icon),
        ),
      );
      expect(playIcon.color, colors.playButtonIcon);

      // 更多菜单响应深/浅毛玻璃与关闭毛玻璃降级。
      AppEffects.glassEnabled = true;
      addTearDown(() => AppEffects.glassEnabled = true);
      await tester.tap(find.byKey(const Key('player-more')));
      await pumpFrames(tester, count: 6);

      final menuFinder = find.byKey(const Key('player-more-menu'));
      final glass = tester.widget<GlassContainer>(menuFinder);
      expect(glass.tint, colors.moreMenuTint);
      expect(glass.fallbackTint, colors.moreMenuFallback);
      expect(
        find.descendant(of: menuFinder, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );

      AppEffects.glassEnabled = false;
      await pumpFrames(tester, count: 4);
      expect(
        find.descendant(of: menuFinder, matching: find.byType(BackdropFilter)),
        findsNothing,
      );

      // 关闭更多菜单，再进入歌词模式验证前景色随明暗模式切换。
      Navigator.of(tester.element(menuFinder)).pop();
      await pumpFrames(tester, count: 6);
      AppEffects.glassEnabled = true;

      await enterLyricsMode(tester);
      expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
      final lyricsBack = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('lyrics-close')),
          matching: find.byType(Icon),
        ),
      );
      expect(lyricsBack.color, colors.foreground);
      await tester.pumpWidget(const SizedBox.shrink());
    }

    await verifyMode(ThemeMode.light);
    await verifyMode(ThemeMode.dark);
  });

  testWidgets('浅色模式下从播放页打开选择字幕 / 睡眠模式 / 播放标记均使用浅色毛玻璃弹层', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester, themeMode: ThemeMode.light);

    await openLyricSourceSheet(tester);
    final lyricClose = find.byKey(const Key('lyric-source-close'));
    expect(lyricClose, findsOneWidget);
    expect(Theme.of(tester.element(lyricClose)).brightness, Brightness.light);
    await tester.tap(lyricClose);
    await pumpFrames(tester, count: 6);

    await tester.tap(find.byKey(const Key('player-sleep')));
    await settleDialog(tester);
    final sleepClose = find.byKey(const Key('sleep-timer-close'));
    expect(sleepClose, findsOneWidget);
    expect(Theme.of(tester.element(sleepClose)).brightness, Brightness.light);
    await tester.tap(sleepClose);
    await pumpFrames(tester, count: 6);

    await tester.longPress(find.byKey(const Key('player-ab-loop')));
    await settleDialog(tester);
    final markerClose = find.byKey(const Key('marker-panel-close'));
    expect(markerClose, findsOneWidget);
    expect(Theme.of(tester.element(markerClose)).brightness, Brightness.light);
    await tester.tap(markerClose);
    await pumpFrames(tester, count: 6);
  });

  testWidgets(
    '横屏无歌词分栏布局（640×360 / 844×390 / 1024×768）：左封面左底控制区、右栏顶部左对齐标题与三点同行且无溢出',
    (tester) async {
      harness.playback.seedPlayingTrack(withLyric: false);
      const sizes = <(double, double, ThemeMode)>[
        (640, 360, ThemeMode.light),
        (844, 390, ThemeMode.dark),
        (1024, 768, ThemeMode.light),
      ];
      for (final (width, height, mode) in sizes) {
        await pumpPlayer(tester, width: width, height: height, themeMode: mode);
        expect(
          tester.takeException(),
          isNull,
          reason: '${width}x$height $mode',
        );
        expect(find.byKey(const Key('player-back')), findsNothing);
        expect(find.byKey(const Key('player-more')), findsOneWidget);
        expect(find.byKey(const Key('player-lyrics-preview')), findsNothing);
        expect(find.byKey(const Key('lyrics-fullscreen')), findsNothing);

        final coverRect = tester.getRect(find.byKey(const Key('player-cover')));
        final titleRect = tester.getRect(
          find.byKey(const Key('player-track-title')),
        );
        final controlsRect = tester.getRect(
          find.byKey(const Key('player-bottom-controls')),
        );
        final moreRect = tester.getRect(find.byKey(const Key('player-more')));
        final sleepRect = tester.getRect(find.byKey(const Key('player-sleep')));
        final abRect = tester.getRect(find.byKey(const Key('player-ab-loop')));
        final favoriteRect = tester.getRect(
          find.byKey(const Key('player-favorite')),
        );
        final lyricSourceRect = tester.getRect(
          find.byKey(const Key('player-lyric-source')),
        );
        final workDetailRect = tester.getRect(
          find.byKey(const Key('player-work-detail')),
        );
        final titleWidget = tester.widget<Text>(
          find
              .descendant(
                of: find.byKey(const Key('player-track-title')),
                matching: find.byType(Text),
              )
              .first,
        );
        expect(titleWidget.textAlign, TextAlign.left);
        expect(titleRect.left, greaterThanOrEqualTo(coverRect.right));
        expect(moreRect.left, greaterThanOrEqualTo(titleRect.right - 1));
        expect((moreRect.top - titleRect.top).abs(), lessThanOrEqualTo(12));
        expect(controlsRect.top, greaterThanOrEqualTo(coverRect.bottom - 1));
        expect(controlsRect.right, lessThanOrEqualTo(titleRect.left));
        // 功能按钮竖排放在右下，与三点按钮在同一列。
        expect(
          (moreRect.center.dx - sleepRect.center.dx).abs(),
          lessThanOrEqualTo(1),
        );
        expect(
          (sleepRect.center.dx - workDetailRect.center.dx).abs(),
          lessThanOrEqualTo(1),
        );
        expect(moreRect.bottom, lessThan(sleepRect.top));
        expect(sleepRect.bottom, lessThan(abRect.top));
        expect(abRect.bottom, lessThan(favoriteRect.top));
        expect(favoriteRect.bottom, lessThan(lyricSourceRect.top));
        expect(lyricSourceRect.bottom, lessThan(workDetailRect.top));
        expect(workDetailRect.left, greaterThanOrEqualTo(titleRect.right - 1));
      }
    },
  );

  testWidgets(
    '横屏有歌词分栏布局（640×360 / 844×390 / 1280×800）：左封面左底控制区、右顶部左对齐标题与三点同行、右下方全屏歌词且支持挖孔R角避让',
    (tester) async {
      harness.playback.seedPlayingTrack();
      for (final (width, height) in const [
        (640.0, 360.0),
        (844.0, 390.0),
        (1280.0, 800.0),
      ]) {
        await pumpPlayer(
          tester,
          width: width,
          height: height,
          themeMode: ThemeMode.light,
        );
        expect(tester.takeException(), isNull, reason: '${width}x$height');
        expect(find.byKey(const Key('player-back')), findsNothing);
        expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
        expect(find.byKey(const Key('player-lyrics-preview')), findsNothing);

        final coverRect = tester.getRect(find.byKey(const Key('player-cover')));
        final titleRect = tester.getRect(
          find.byKey(const Key('player-track-title')),
        );
        final lyricsRect = tester.getRect(
          find.byKey(const Key('lyrics-fullscreen')),
        );
        final firstLyricTextRect = tester.getRect(
          find
              .descendant(
                of: find.byKey(const Key('lyrics-line-0')),
                matching: find.byType(Text),
              )
              .first,
        );
        final controlsRect = tester.getRect(
          find.byKey(const Key('player-bottom-controls')),
        );
        final moreRect = tester.getRect(find.byKey(const Key('player-more')));
        final sleepRect = tester.getRect(find.byKey(const Key('player-sleep')));
        final workDetailRect = tester.getRect(
          find.byKey(const Key('player-work-detail')),
        );
        expect(titleRect.left, greaterThan(coverRect.right));
        expect(
          (titleRect.left - firstLyricTextRect.left).abs(),
          lessThanOrEqualTo(1.5),
        );
        expect(moreRect.left, greaterThanOrEqualTo(titleRect.right - 1));
        expect((moreRect.top - titleRect.top).abs(), lessThanOrEqualTo(12));
        expect(lyricsRect.left, greaterThan(coverRect.right));
        expect(lyricsRect.top, greaterThanOrEqualTo(titleRect.bottom - 1));
        expect(controlsRect.top, greaterThanOrEqualTo(coverRect.bottom - 1));
        expect(controlsRect.right, lessThanOrEqualTo(lyricsRect.left));
        expect(
          (moreRect.center.dx - sleepRect.center.dx).abs(),
          lessThanOrEqualTo(1),
        );
        expect(sleepRect.bottom, lessThan(workDetailRect.top));
        expect(workDetailRect.left, greaterThanOrEqualTo(lyricsRect.right - 1));
      }

      // 模拟左侧摄像头挖孔与全面屏 R 角死区避让（844×390）。
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        harness.app(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(padding: const EdgeInsets.only(left: 42)),
              child: const PlayerPage(),
            ),
          ),
          themeMode: ThemeMode.light,
        ),
      );
      await pumpFrames(tester, count: 8);
      await settleRealAsync(tester, ms: 60);
      await drainImageCacheTimers(tester);
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byKey(const Key('player-cover'))).left,
        greaterThanOrEqualTo(42),
      );
      expect(
        tester.getRect(find.byKey(const Key('player-more'))).right,
        lessThanOrEqualTo(844 - 28),
      );

      // 交互检查：在 844×390 点击歌词行可跳转；关闭字幕后实时切换为无歌词右栏。
      await pumpPlayer(
        tester,
        width: 844,
        height: 390,
        themeMode: ThemeMode.light,
      );
      harness.playback.calls.clear();
      await tester.tap(find.byKey(const Key('lyrics-line-1')));
      await pumpFrames(tester, count: 4);
      expect(harness.playback.calls.any((c) => c.startsWith('seek:')), isTrue);

      await openLyricSourceSheet(tester);
      await tester.tap(find.byKey(const Key('lyric-source-none')));
      await pumpFrames(tester, count: 16);
      expect(find.byKey(const Key('lyrics-fullscreen')), findsNothing);
      final coverRect = tester.getRect(find.byKey(const Key('player-cover')));
      final titleRect = tester.getRect(
        find.byKey(const Key('player-track-title')),
      );
      expect(titleRect.left, greaterThanOrEqualTo(coverRect.right));
    },
  );

  testWidgets('横屏播放列表（640×360 / 844×390）保持左封面与控制区、右顶标题/三点不变，仅替换右栏歌词', (
    tester,
  ) async {
    for (final (width, height) in const [(640.0, 360.0), (844.0, 390.0)]) {
      harness.playback.seedPlayingTrack();
      await pumpPlayer(
        tester,
        width: width,
        height: height,
        themeMode: ThemeMode.light,
      );

      final coverBefore = tester.getRect(find.byKey(const Key('player-cover')));
      final controlsBefore = tester.getRect(
        find.byKey(const Key('player-bottom-controls')),
      );
      final titleBefore = tester.getRect(
        find.byKey(const Key('player-track-title')),
      );
      final moreBefore = tester.getRect(find.byKey(const Key('player-more')));
      final sleepBefore = tester.getRect(find.byKey(const Key('player-sleep')));

      await tester.tap(find.byKey(const Key('player-queue')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      await pumpFrames(tester, count: 4);
      expect(tester.takeException(), isNull, reason: '${width}x$height queue');

      // 左封面与左底控制区、右顶部标题/三点与右底竖排功能按钮保持不变；右侧标题下方替换为播放列表。
      expect(
        tester.getRect(find.byKey(const Key('player-cover'))),
        coverBefore,
      );
      expect(
        tester.getRect(find.byKey(const Key('player-bottom-controls'))),
        controlsBefore,
      );
      expect(
        tester.getRect(find.byKey(const Key('player-track-title'))),
        titleBefore,
      );
      expect(tester.getRect(find.byKey(const Key('player-more'))), moreBefore);
      expect(
        tester.getRect(find.byKey(const Key('player-sleep'))),
        sleepBefore,
      );
      expect(find.byKey(const Key('lyrics-fullscreen')), findsNothing);
      expect(find.byKey(const Key('player-queue-list')), findsOneWidget);
      expect(find.textContaining('当前播放队列 · 3 首'), findsOneWidget);
      expect(find.byKey(const Key('player-queue-mode')), findsOneWidget);

      final queueRect = tester.getRect(
        find.byKey(const Key('player-queue-list')),
      );
      expect(queueRect.left, greaterThan(coverBefore.right));
      expect(queueRect.top, greaterThanOrEqualTo(titleBefore.bottom - 1));

      await tester.tap(find.byKey(const Key('player-queue-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      await pumpFrames(tester, count: 4);
      expect(find.byKey(const Key('player-queue-list')), findsNothing);
      expect(find.byKey(const Key('lyrics-fullscreen')), findsOneWidget);
      expect(find.byKey(const Key('player-bottom-controls')), findsOneWidget);
    }

    // 无歌词状态下进入队列同样保留左封面与右顶标题、右侧显示列表；清空后左右均正常显示空态。
    harness.playback.seedPlayingTrack(withLyric: false);
    await pumpPlayer(
      tester,
      width: 640,
      height: 360,
      themeMode: ThemeMode.light,
    );
    await tester.tap(find.byKey(const Key('player-queue')));
    await pumpFrames(tester, count: 8);
    expect(find.byKey(const Key('player-cover')), findsOneWidget);
    expect(find.byKey(const Key('player-track-title')), findsOneWidget);
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);

    await harness.playback.clearQueue();
    await pumpFrames(tester, count: 6);
    expect(find.text('暂无播放内容'), findsOneWidget);
    expect(find.textContaining('队列是空的'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('极端横屏（480×320 + 1.8x 字号 + 合并声道 + 长标题）及横屏弹层均无溢出', (tester) async {
    tester.view.physicalSize = const Size(480, 320);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    harness.playback.seedPlayingTrack(
      track: TestData.playbackTrack(
        title: '01 超长音轨文件标题测试用于验证极端窄矮横屏双栏布局下不发生任何文本与控件溢出.flac',
      ),
    );
    harness.playback.seed(
      currentWork: TestData.work(
        0,
        title: '【极致音质】超长作品名称在极端窄矮横屏且 1.8 倍大字号下的自适应换行表现测试',
      ),
    );
    await harness.playback.setMonoChannelEnabled(true);
    await tester.pumpWidget(
      harness.app(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: const PlayerPage(),
          ),
        ),
        themeMode: ThemeMode.light,
      ),
    );
    await pumpFrames(tester, count: 8);
    await settleRealAsync(tester, ms: 60);
    await pumpFrames(tester, count: 4);
    await drainImageCacheTimers(tester);

    expect(find.byKey(const Key('player-mono-channel')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 640×360 横屏下验证「更多 → 倍速」浅色毛玻璃弹层与「音质与缓存」弹窗可滚动无溢出。
    await pumpPlayer(
      tester,
      width: 640,
      height: 360,
      themeMode: ThemeMode.light,
    );
    await tester.tap(find.byKey(const Key('player-more')));
    await pumpFrames(tester, count: 6);
    await tester.tap(find.byKey(const Key('player-more-speed')));
    await settleDialog(tester);
    final speedClose = find.byKey(const Key('player-speed-close'));
    expect(speedClose, findsOneWidget);
    expect(Theme.of(tester.element(speedClose)).brightness, Brightness.light);
    final speedOption = find.text('1.5x');
    await tester.ensureVisible(speedOption);
    await tester.tap(speedOption);
    await pumpFrames(tester, count: 6);
    expect(harness.playback.speed, closeTo(1.5, 0.01));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('player-more')));
    await pumpFrames(tester, count: 6);
    await tester.tap(find.byKey(const Key('player-more-quality')));
    await settleDialog(tester);
    expect(find.text('音质与缓存'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await pumpFrames(tester, count: 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('横屏下系统返回先收起播放列表再直接退出播放页；垂直下滑可关闭播放页', (tester) async {
    harness.playback.seedPlayingTrack();
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      harness.app(const _PlayerLauncher(), themeMode: ThemeMode.light),
    );
    await pumpFrames(tester, count: 4);
    await openPlayerFromLauncher(tester);
    expect(find.byType(PlayerPage), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-queue')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('player-queue-list')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('player-queue-list')), findsNothing);
    expect(find.byType(PlayerPage), findsOneWidget);

    // 横屏有歌词时不存在二级歌词层，再次系统返回应直接关闭播放页。
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 4);
    expect(find.byType(PlayerPage), findsNothing);
    expect(find.byKey(const Key('open-player')), findsOneWidget);

    // 真实路由在横屏下也支持垂直下滑关闭并透出下层页面。
    await tester.pumpWidget(
      harness.app(const _PlayerRouteLauncher(), themeMode: ThemeMode.light),
    );
    await pumpFrames(tester, count: 4);
    await openPlayerFromRoute(tester);
    expect(find.byType(PlayerPage), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-cover'))),
    );
    await gesture.moveBy(const Offset(0, 180));
    await tester.pump();
    expect(find.byKey(const Key('open-player-route')), findsOneWidget);
    await gesture.up();
    await pumpFrames(tester, count: 10);
    await drainImageCacheTimers(tester);
    expect(find.byType(PlayerPage), findsNothing);
    expect(find.byKey(const Key('open-player-route')), findsOneWidget);
  });

  testWidgets('播放页横屏自动隐藏状态栏与导航栏，切回竖屏或退出播放页时恢复', (tester) async {
    final calls = <bool>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      PlayerSystemUi.channel,
      (call) async {
        if (call.method == 'setImmersiveSystemBars') {
          final args = call.arguments as Map<dynamic, dynamic>;
          calls.add(args['immersive'] as bool);
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        PlayerSystemUi.channel,
        null,
      );
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    harness.playback.seedPlayingTrack();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(harness.app(const _PlayerLauncher()));
    await pumpFrames(tester, count: 4);
    await openPlayerFromLauncher(tester);
    // 竖屏打开播放页：不启用沉浸式隐藏。
    expect(calls, isEmpty);

    // 旋转至横屏：自动请求隐藏状态栏与系统导航栏。
    tester.view.physicalSize = const Size(844, 390);
    await pumpFrames(tester, count: 6);
    expect(calls, [true]);

    // 旋转回竖屏：自动恢复系统栏。
    tester.view.physicalSize = const Size(390, 844);
    await pumpFrames(tester, count: 6);
    expect(calls, [true, false]);

    // 再次进入横屏后垂直下滑退出播放页：立即恢复系统栏，不影响首页/详情。
    tester.view.physicalSize = const Size(844, 390);
    await pumpFrames(tester, count: 6);
    expect(calls, [true, false, true]);
    expect(find.byKey(const Key('player-back')), findsNothing);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('player-cover'))),
    );
    await gesture.moveBy(const Offset(0, 180));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    await drainImageCacheTimers(tester);
    expect(find.byType(PlayerPage), findsNothing);
    expect(calls, [true, false, true, false]);

    // 直接在横屏下打开播放页，系统返回退出时同样恢复系统栏。
    await openPlayerFromLauncher(tester);
    expect(calls, [true, false, true, false, true]);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 4);
    expect(find.byType(PlayerPage), findsNothing);
    expect(calls, [true, false, true, false, true, false]);
  });

  testWidgets('竖屏 360×800（1080×2400 @ 3x）标准手机尺寸下主控件行无 14px 右侧溢出', (
    tester,
  ) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester, width: 360, height: 800);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byKey(const Key('player-repeat'))).right,
      lessThanOrEqualTo(360),
    );

    await pumpPlayer(tester, width: 320, height: 720);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byKey(const Key('player-repeat'))).right,
      lessThanOrEqualTo(320),
    );
  });

  testWidgets('三点菜单支持切换「横屏模式 / 竖屏模式」，退出播放页时恢复系统方向', (tester) async {
    final orientationCalls = <List<String>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          orientationCalls.add(
            (call.arguments as List<dynamic>).cast<String>(),
          );
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    harness.playback.seedPlayingTrack();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(harness.app(const _PlayerLauncher()));
    await pumpFrames(tester, count: 4);
    await openPlayerFromLauncher(tester);

    // 竖屏时三点菜单显示「横屏模式」。
    await tester.tap(find.byKey(const Key('player-more')));
    await pumpFrames(tester, count: 6);
    expect(find.text('横屏模式'), findsOneWidget);
    expect(find.text('竖屏模式'), findsNothing);
    await tester.tap(find.byKey(const Key('player-more-orientation')));
    await pumpFrames(tester, count: 6);
    expect(orientationCalls, [
      <String>[
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ],
    ]);

    // 模拟设备旋转到横屏后，三点菜单显示「竖屏模式」，点击请求切回竖屏。
    tester.view.physicalSize = const Size(844, 390);
    await pumpFrames(tester, count: 6);
    await tester.tap(find.byKey(const Key('player-more')));
    await pumpFrames(tester, count: 6);
    expect(find.text('竖屏模式'), findsOneWidget);
    expect(find.text('横屏模式'), findsNothing);
    await tester.tap(find.byKey(const Key('player-more-orientation')));
    await pumpFrames(tester, count: 6);
    expect(orientationCalls, [
      <String>[
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ],
      <String>['DeviceOrientation.portraitUp'],
    ]);

    // 退出播放页后自动清空方向锁定，恢复跟随系统旋转。
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 4);
    expect(find.byType(PlayerPage), findsNothing);
    expect(orientationCalls.last, isEmpty);
  });

  testWidgets('封面页单句歌词切换过渡动画可开关（含 3D 上仰翻与毛玻璃渐模糊），且标题与歌词左缘对齐、上下居中、大号加粗', (
    tester,
  ) async {
    final prevGlass = AppEffects.glassEnabled;
    addTearDown(() => AppEffects.glassEnabled = prevGlass);
    harness.playback.seedPlayingTrack();
    harness.settings.coverLyricTransition = true;
    harness.settings.enableGlassEffects = true;
    await pumpPlayer(tester);

    final titleRect = tester.getRect(
      find.byKey(const Key('player-track-title')),
    );
    final workRect = tester.getRect(find.byKey(const Key('player-work-title')));
    final previewAreaRect = tester.getRect(
      find.byKey(const Key('player-lyrics-preview-area')),
    );
    final lyricTextFinder = find
        .descendant(
          of: find.byKey(const Key('player-lyrics-preview-current')),
          matching: find.byType(Text),
        )
        .first;
    final lyricRect = tester.getRect(lyricTextFinder);
    final lyricText = tester.widget<Text>(lyricTextFinder);
    expect((titleRect.left - workRect.left).abs(), lessThanOrEqualTo(1.0));
    expect((titleRect.left - lyricRect.left).abs(), lessThanOrEqualTo(1.0));
    // 封面页歌词上下居中，字号与字重与歌词页当前行一致（19sp / w700）。
    expect(
      (lyricRect.center.dy - previewAreaRect.center.dy).abs(),
      lessThanOrEqualTo(2.0),
    );
    expect(lyricText.style?.fontSize, 19);
    expect(lyricText.style?.fontWeight, FontWeight.w700);
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing')),
      findsNothing,
    );

    // 开启动画且允许毛玻璃时向上切句：淡出层带 3D 向上仰翻透视矩阵，且随进度逐渐加深模糊。
    await harness.playback.seek(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('player-lyrics-preview-current')),
      findsOneWidget,
    );
    final earlyTilt = tester
        .widget<Transform>(
          find.byKey(const Key('player-lyrics-preview-outgoing-tilt')),
        )
        .transform;
    final earlyBlur = tester
        .widget<ImageFiltered>(
          find.byKey(const Key('player-lyrics-preview-outgoing-blur')),
        )
        .imageFilter;
    // 透视系数 > 0 且绕 X 轴负向旋转（M[2,1] = sin(tiltX) * scale < 0）：上缘后仰收缩。
    expect(earlyTilt.entry(3, 2), greaterThan(0));
    expect(earlyTilt.entry(2, 1), lessThan(0));
    final earlyOpacity = tester
        .widget<Opacity>(
          find.descendant(
            of: find.byKey(const Key('player-lyrics-preview-outgoing')),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    expect(earlyOpacity, lessThan(0.6));

    await tester.pump(const Duration(milliseconds: 140));
    final lateTilt = tester
        .widget<Transform>(
          find.byKey(const Key('player-lyrics-preview-outgoing-tilt')),
        )
        .transform;
    final lateBlur = tester
        .widget<ImageFiltered>(
          find.byKey(const Key('player-lyrics-preview-outgoing-blur')),
        )
        .imageFilter;
    final lateOpacity = tester
        .widget<Opacity>(
          find.descendant(
            of: find.byKey(const Key('player-lyrics-preview-outgoing')),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    // 随淡出上移推进，旧歌词较快淡化，同时 3D 仰翻角度与模糊半径同步增大。
    expect(lateOpacity, lessThan(0.1));
    expect(
      lateTilt.entry(2, 1).abs(),
      greaterThan(earlyTilt.entry(2, 1).abs()),
    );
    expect(lateBlur, isNot(equals(earlyBlur)));

    await tester.pump(const Duration(milliseconds: 220));
    await pumpFrames(tester, count: 4);
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing-blur')),
      findsNothing,
    );
    expect(find.textContaining('风铃轻轻响了一下'), findsOneWidget);

    // 关闭毛玻璃效果后切句：仍保留 3D 向上仰翻效果，但不再施加模糊滤镜。
    harness.settings.enableGlassEffects = false;
    await tester.pump();
    await harness.playback.seek(const Duration(seconds: 9));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing')),
      findsOneWidget,
    );
    final noGlassTilt = tester
        .widget<Transform>(
          find.byKey(const Key('player-lyrics-preview-outgoing-tilt')),
        )
        .transform;
    expect(noGlassTilt.entry(3, 2), greaterThan(0));
    expect(noGlassTilt.entry(2, 1), lessThan(0));
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing-blur')),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await pumpFrames(tester, count: 4);
    expect(find.textContaining('欢迎光临'), findsOneWidget);

    // 关闭切句动画后切句：立即切换，不产生 outgoing 过渡层与 3D/模糊效果。
    harness.settings.enableGlassEffects = true;
    harness.settings.coverLyricTransition = false;
    await tester.pump();
    await harness.playback.seek(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing-tilt')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing-blur')),
      findsNothing,
    );
    expect(find.textContaining('夜里下起了小雨'), findsOneWidget);
    await flushTimers(tester);
  });

  testWidgets('歌词页左缘与标题行一致；按最大字号标点小句换行在切换激活态时不改变折行', (tester) async {
    final doc = SubtitleDocument.parse('''WEBVTT

00:00:01.000 --> 00:00:05.000
夜里下起了小雨，街道安静得只剩下雨声。

00:00:05.000 --> 00:00:10.000
你推门进来的时候，风铃轻轻响了一下。
''');
    harness.playback.seedPlayingTrack(lyric: doc);
    await pumpPlayer(tester, width: 360, height: 800);
    await enterLyricsMode(tester);

    final headingRect = tester.getRect(
      find.byKey(const Key('lyrics-track-title')),
    );
    final workBarRect = tester.getRect(
      find.byKey(const Key('player-work-title-bar')),
    );
    final firstRowFinder = find.byKey(
      const ValueKey<String>('lyrics-line-0-row-0'),
    );
    expect(firstRowFinder, findsOneWidget);
    final firstRowRect = tester.getRect(firstRowFinder);
    expect((headingRect.left - workBarRect.left).abs(), lessThanOrEqualTo(1.0));
    expect(
      (headingRect.left - firstRowRect.left).abs(),
      lessThanOrEqualTo(1.0),
    );

    List<String> rowsOfCue(int cueIndex) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(ValueKey<String>('lyrics-line-$cueIndex')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data ?? '')
        .toList();

    // 在 360dp 宽下（可用宽 324dp，默认激活字号 24sp）：小句在逗号处整句换行，而非从中截断。
    final cue0WhileActive = rowsOfCue(0);
    final cue1WhileInactive = rowsOfCue(1);
    expect(cue0WhileActive, ['夜里下起了小雨，', '街道安静得只剩下雨声。']);
    expect(cue1WhileInactive, ['你推门进来的时候，', '风铃轻轻响了一下。']);

    // 默认字重：当前歌词 w600，非当前歌词 w500，且切换激活态时不改变折行。
    final activeStyle = tester
        .widget<AnimatedDefaultTextStyle>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('lyrics-line-0')),
            matching: find.byType(AnimatedDefaultTextStyle),
          ),
        )
        .style;
    final inactiveStyle = tester
        .widget<AnimatedDefaultTextStyle>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('lyrics-line-1')),
            matching: find.byType(AnimatedDefaultTextStyle),
          ),
        )
        .style;
    expect(activeStyle.fontWeight, FontWeight.w600);
    expect(inactiveStyle.fontWeight, FontWeight.w500);

    // 切换到第 2 句激活后：第 1 句变小字、第 2 句变大字，双方换行位置保持完全一致。
    await harness.playback.seek(const Duration(seconds: 6));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await pumpFrames(tester, count: 4);
    expect(rowsOfCue(0), cue0WhileActive);
    expect(rowsOfCue(1), cue1WhileInactive);
  });

  testWidgets('歌词区域上下边界按单句整体缩小与淡化，不使用 ShaderMask', (tester) async {
    final doc = SubtitleDocument.parse('''WEBVTT

${[for (var i = 0; i < 30; i++) '${FormatUtils.duration(Duration(seconds: i * 3))}.000 --> ${FormatUtils.duration(Duration(seconds: (i + 1) * 3))}.000\n第$i句前半段长歌词，第$i句后半段自动换行测试内容。'].join('\n\n')}
''');
    harness.playback.seedPlayingTrack(lyric: doc);
    await pumpPlayer(tester, width: 360, height: 800);
    await enterLyricsMode(tester);

    expect(
      find.descendant(
        of: find.byKey(const Key('lyrics-fullscreen')),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );

    // 向下滚动到中间段，让上下边界同时存在未展示内容。
    final listFinder = find.descendant(
      of: find.byKey(const Key('lyrics-fullscreen')),
      matching: find.byType(ListView),
    );
    final scrollState = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)),
    );
    scrollState.position.jumpTo(420);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 多行折行歌词每句仅对应 1 个 RenderLyricEdgeLine，而非每视觉行拆开过渡。
    for (var i = 0; i < 30; i++) {
      final cueFinder = find.byKey(ValueKey<String>('lyrics-line-$i'));
      if (cueFinder.evaluate().isEmpty) continue;
      final cueEdges = tester.renderObjectList<RenderLyricEdgeLine>(
        find.descendant(
          of: cueFinder,
          matching: find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_LyricEdgeLineRenderWidget',
          ),
        ),
      );
      expect(cueEdges.length, 1, reason: '第 $i 句多行歌词应共享单一整句边界过渡渲染节点');
    }

    final edgeRenderObjects = tester
        .renderObjectList<RenderLyricEdgeLine>(
          find.descendant(
            of: find.byKey(const Key('lyrics-fullscreen')),
            matching: find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_LyricEdgeLineRenderWidget',
            ),
          ),
        )
        .toList();
    expect(edgeRenderObjects, isNotEmpty);
    final interior = edgeRenderObjects.where(
      (r) => r.debugScale == 1.0 && r.debugOpacity == 1.0,
    );
    final edgeFaded = edgeRenderObjects.where(
      (r) => r.debugScale < 0.99 && r.debugOpacity < 0.99,
    );
    expect(interior, isNotEmpty, reason: '视口中部的整句歌词应保持原字号与满不透明度');
    expect(edgeFaded, isNotEmpty, reason: '贴近上下边界的整句歌词应统一缩小并淡化');
  });

  testWidgets('歌词自由滑动时时间戳浮放于对应句上方且不改变行高与手指相对位置', (tester) async {
    harness.playback.seedPlayingTrack(lyric: TestData.longLyric(cues: 25));
    await pumpPlayer(tester, width: 390, height: 844);
    await enterLyricsMode(tester);

    final listFinder = find.descendant(
      of: find.byKey(const Key('lyrics-fullscreen')),
      matching: find.byType(ListView),
    );
    final line2Row0 = find.byKey(const ValueKey<String>('lyrics-line-2-row-0'));
    final line2HeightBefore = tester
        .getRect(find.byKey(const ValueKey<String>('lyrics-line-2')))
        .height;

    // 自由滑动停止跟随：拖动结束后时间戳渐显过程中，歌词行纵坐标与词条高度完全不发生跳变。
    final drag = await tester.startGesture(tester.getCenter(listFinder));
    await tester.pump();
    await drag.moveBy(const Offset(0, -40));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 16));
    final topEarly = tester.getRect(line2Row0).top;
    await tester.pump(const Duration(milliseconds: 90));
    final topMid = tester.getRect(line2Row0).top;
    await tester.pump(const Duration(milliseconds: 220));
    final topEnd = tester.getRect(line2Row0).top;
    expect(
      (topMid - topEarly).abs(),
      lessThan(0.5),
      reason: '时间戳不参与行间距计算，过渡期歌词不应推挤位移',
    );
    expect((topEnd - topEarly).abs(), lessThan(0.5));
    expect(
      tester
          .getRect(find.byKey(const ValueKey<String>('lyrics-line-2')))
          .height,
      closeTo(line2HeightBefore, 0.5),
    );

    final time2Finder = find.byKey(const ValueKey<String>('lyrics-cue-time-2'));
    expect(time2Finder, findsOneWidget);
    final time2Rect = tester.getRect(time2Finder);
    final line2Rect = tester.getRect(line2Row0);
    // 对应时间位于歌词句文本正上方且左缘对齐。
    expect(time2Rect.bottom, lessThanOrEqualTo(line2Rect.top + 1.0));
    expect((time2Rect.left - line2Rect.left).abs(), lessThanOrEqualTo(1.0));
    expect(tester.widget<Text>(time2Finder).data, '00:06');

    // 等待 4 秒自动恢复跟随并淡出时间戳，避免挂起 timer。
    await tester.pump(const Duration(milliseconds: 4200));
    await tester.pump(const Duration(milliseconds: 280));
    await pumpFrames(tester, count: 4);
    expect(time2Finder, findsNothing);
  });

  testWidgets('从自由滚动切回自动滚动时当前句严格遵守垂直锚点', (tester) async {
    harness.playback.seedPlayingTrack(lyric: TestData.longLyric(cues: 36));
    await harness.playback.seek(const Duration(seconds: 30));
    await pumpPlayer(tester, width: 390, height: 844);
    await enterLyricsMode(tester);

    final listFinder = find.descendant(
      of: find.byKey(const Key('lyrics-fullscreen')),
      matching: find.byType(ListView),
    );
    final cue10Finder = find.byKey(const ValueKey<String>('lyrics-line-10'));
    expect(cue10Finder, findsOneWidget);

    void expectCue10AtAnchor(double anchor, String reason) {
      final viewport = tester.getRect(listFinder);
      final cueRect = tester.getRect(cue10Finder);
      final expectedPointY = viewport.top + viewport.height * anchor;
      final actualPointY = cueRect.top + cueRect.height * anchor;
      expect(
        (actualPointY - expectedPointY).abs(),
        lessThanOrEqualTo(3.5),
        reason: '$reason (expected $expectedPointY, actual $actualPointY)',
      );
    }

    expectCue10AtAnchor(0.44, '初始定位应落在默认 0.44 锚点');

    // 1. 仍在视口内但被拖偏后，4 秒自动恢复跟随应精确回到 0.44 锚点。
    await tester.drag(listFinder, const Offset(0, 120));
    await tester.pump(const Duration(milliseconds: 4200));
    // postFrameCallback 在帧末启动 Ticker，需先泵一帧作为 t=0 再推进动画时长。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    expectCue10AtAnchor(0.44, '视口内恢复自动跟随应遵守 0.44 锚点');

    // 2. 调整自定义垂直锚点为 0.28，并拖到远端使当前句移出视口后等待恢复，同样严格命中新锚点。
    harness.settings.lyricRenderParams = LyricRenderParams.defaults.copyWith(
      followAlignment: 0.28,
    );
    await pumpFrames(tester, count: 4);
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 4);
    expectCue10AtAnchor(0.28, '更改自定义锚点后应即时对齐 0.28');

    final scrollState = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)),
    );
    final drag = await tester.startGesture(tester.getCenter(listFinder));
    await tester.pump();
    await drag.moveBy(const Offset(0, -180));
    await tester.pump();
    await drag.up();
    scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
    await tester.pump();
    expect(cue10Finder, findsNothing);

    await tester.pump(const Duration(milliseconds: 4200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await pumpFrames(tester, count: 6);
    expect(cue10Finder, findsOneWidget);
    expectCue10AtAnchor(0.28, '远距离跨屏从自由滚动切回自动跟随时应严格遵守 0.28 锚点');
  });

  testWidgets('播放器控制按钮不使用 Material 涟漪动画', (tester) async {
    harness.playback.seedPlayingTrack();
    await pumpPlayer(tester);

    // 播放页主题自身禁用 Material splashFactory。
    final playerTheme = Theme.of(
      tester.element(find.byKey(const Key('player-back'))),
    );
    expect(playerTheme.splashFactory, NoSplash.splashFactory);

    const buttonKeys = <Key>[
      Key('player-back'),
      Key('player-more'),
      Key('player-sleep'),
      Key('player-ab-loop'),
      Key('player-favorite'),
      Key('player-lyric-source'),
      Key('player-work-detail'),
      Key('player-queue'),
      Key('player-previous'),
      Key('player-play-pause'),
      Key('player-next'),
      Key('player-repeat'),
    ];
    for (final key in buttonKeys) {
      final finder = find.byKey(key);
      expect(finder, findsOneWidget, reason: '缺少控制按钮 $key');
      expect(
        find.descendant(of: finder, matching: find.byType(IconButton)),
        findsNothing,
        reason: '$key 不应使用带 Material 涟漪的 IconButton',
      );
      expect(
        find.descendant(of: finder, matching: find.byType(InkResponse)),
        findsNothing,
        reason: '$key 不应使用 InkResponse 涟漪',
      );
      expect(
        find.descendant(of: finder, matching: find.byType(InkWell)),
        findsNothing,
        reason: '$key 不应使用 InkWell 涟漪',
      );
    }

    // 歌词行点击跳转也不使用 InkWell 涟漪。
    await enterLyricsMode(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('lyrics-fullscreen')),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
  });

  testWidgets('从封面页切回歌词页时歌词直接定位到当前行，不出现抽动回弹', (tester) async {
    harness.playback.seedPlayingTrack(lyric: TestData.longLyric(cues: 40));
    await harness.playback.seek(const Duration(seconds: 60));
    await pumpPlayer(tester, width: 390, height: 844);

    // 首次进入歌词页：快速无动画收敛到第 20 行附近（不出现 220ms+320ms 抽动）。
    await tester.tap(find.byKey(const Key('player-lyrics-preview')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    await tester.pump(const Duration(milliseconds: 32));
    final listFinder = find.descendant(
      of: find.byKey(const Key('lyrics-fullscreen')),
      matching: find.byType(ListView),
    );
    ScrollPosition lyricsPosition() => tester
        .state<ScrollableState>(
          find.descendant(of: listFinder, matching: find.byType(Scrollable)),
        )
        .position;
    final firstEntryEarly = lyricsPosition().pixels;
    await tester.pump(const Duration(milliseconds: 320));
    await pumpFrames(tester, count: 4);
    final settled = lyricsPosition().pixels;
    expect(settled, greaterThan(300));
    expect(
      (firstEntryEarly - settled).abs(),
      lessThan(2.0),
      reason: '首次切入歌词页在最初两帧内就应瞬时到位（$firstEntryEarly vs $settled）',
    );
    expect(
      find.byKey(const ValueKey<String>('lyrics-line-20')),
      findsOneWidget,
    );

    // 滑回封面页（卸载 FullLyricsView）。
    await tester.drag(
      find.byKey(const Key('lyrics-fullscreen')),
      const Offset(240, 0),
    );
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('lyrics-fullscreen')), findsNothing);

    // 再次从封面页切回歌词页：首帧即处于上次精确偏移，全程零抽动。
    await tester.tap(find.byKey(const Key('player-lyrics-preview')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 24));
    final reEntryFrame1 = lyricsPosition().pixels;
    expect(
      (reEntryFrame1 - settled).abs(),
      lessThan(1.0),
      reason: '切回歌词页首帧应直接落在正确偏移（$reEntryFrame1 vs $settled）',
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect((lyricsPosition().pixels - settled).abs(), lessThan(1.0));
    await tester.pump(const Duration(milliseconds: 260));
    expect((lyricsPosition().pixels - settled).abs(), lessThan(1.0));

    // 在封面页停留期间曲目推进 2 句后再切回歌词页：同样在滑入初瞬时落位，滑入完成后不再抽动。
    await tester.drag(
      find.byKey(const Key('lyrics-fullscreen')),
      const Offset(240, 0),
    );
    await settlePortraitSlide(tester);
    await harness.playback.seek(const Duration(seconds: 66));
    await tester.pump();

    await tester.tap(find.byKey(const Key('player-lyrics-preview')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    await tester.pump(const Duration(milliseconds: 32));
    final advancedEarly = lyricsPosition().pixels;
    await tester.pump(const Duration(milliseconds: 320));
    await pumpFrames(tester, count: 4);
    final advancedSettled = lyricsPosition().pixels;
    expect(advancedSettled, greaterThan(settled));
    expect(
      (advancedEarly - advancedSettled).abs(),
      lessThan(2.0),
      reason: '切句后切回歌词页不应在滑入后抽动（$advancedEarly vs $advancedSettled）',
    );
    expect(
      find.byKey(const ValueKey<String>('lyrics-line-22')),
      findsOneWidget,
    );
  });

  testWidgets('设置开启入口后可在歌词页弹出可拖动调参小窗口并持久保留修改后的参数', (tester) async {
    addTearDown(LyricDebugTuner.instance.reset);
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map?)?['text'] as String?;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final doc = SubtitleDocument.parse('''WEBVTT

00:00:01.000 --> 00:00:05.000
夜里下起了小雨，街道安静得只剩下雨声。

00:00:05.000 --> 00:00:10.000
你推门进来的时候，风铃轻轻响了一下。
''');
    harness.playback.seedPlayingTrack(lyric: doc);
    await pumpPlayer(tester, width: 390, height: 844);

    // 默认未在设置打开入口：封面页与歌词页都不显示调参按钮。
    final toggleFinder = find.byKey(const Key('lyrics-debug-tune-toggle'));
    expect(toggleFinder, findsNothing);
    await enterLyricsMode(tester);
    expect(toggleFinder, findsNothing);

    // 在设置中开启「封面与歌词参数入口」：歌词页直接显示入口。
    harness.settings.lyricTunerEnabled = true;
    await pumpFrames(tester, count: 4);
    expect(toggleFinder, findsOneWidget);

    await tester.tap(toggleFinder);
    await pumpFrames(tester, count: 4);
    final panelFinder = find.byKey(const Key('lyrics-debug-tuner-panel'));
    expect(panelFinder, findsOneWidget);

    // 1. 排版 Tab：调整当前句字号、切换非当前句字重、切换标点小句换行开关，并写入 AppSettings。
    final activeSlider = tester.widget<Slider>(
      find.byKey(const Key('lyrics-debug-ctrl-activeFontSize')),
    );
    activeSlider.onChanged!(26.0);
    await pumpFrames(tester, count: 4);
    expect(harness.settings.lyricRenderParams.activeFontSize, 26.0);
    final updatedActiveStyle = tester
        .widget<AnimatedDefaultTextStyle>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('lyrics-line-0')),
            matching: find.byType(AnimatedDefaultTextStyle),
          ),
        )
        .style;
    expect(updatedActiveStyle.fontSize, 26.0);

    await tester.tap(
      find.byKey(const Key('lyrics-debug-ctrl-inactiveFontWeight-400')),
    );
    await pumpFrames(tester, count: 4);
    final updatedInactiveStyle = tester
        .widget<AnimatedDefaultTextStyle>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('lyrics-line-1')),
            matching: find.byType(AnimatedDefaultTextStyle),
          ),
        )
        .style;
    expect(updatedInactiveStyle.fontWeight, FontWeight.w400);

    final clauseFinder = find.byKey(
      const Key('lyrics-debug-ctrl-useClauseWrapping'),
    );
    await tester.ensureVisible(clauseFinder);
    await tester.tap(clauseFinder);
    await pumpFrames(tester, count: 4);
    expect(harness.settings.lyricRenderParams.useClauseWrapping, isFalse);

    // 2. 间距边界 Tab：调整标题与歌词间距，验证实际空白高度变化。
    await tester.tap(find.byKey(const Key('lyrics-debug-tab-1')));
    await pumpFrames(tester, count: 4);
    final beforeLyricsTop = tester
        .getRect(find.byKey(const Key('lyrics-fullscreen')))
        .top;
    final gapFinder = find.byKey(
      const Key('lyrics-debug-ctrl-headingGapOverride'),
    );
    await tester.ensureVisible(gapFinder);
    final gapSlider = tester.widget<Slider>(gapFinder);
    gapSlider.onChanged!(22.0);
    await pumpFrames(tester, count: 4);
    final afterLyricsTop = tester
        .getRect(find.byKey(const Key('lyrics-fullscreen')))
        .top;
    expect(afterLyricsTop - beforeLyricsTop, greaterThan(10.0));

    // 3. 透明时间 Tab：开启锁定显示滑动时间戳开关。
    await tester.tap(find.byKey(const Key('lyrics-debug-tab-2')));
    await pumpFrames(tester, count: 4);
    await tester.tap(
      find.byKey(const Key('lyrics-debug-ctrl-previewTimestamps')),
    );
    await tester.pump(const Duration(milliseconds: 260));
    await pumpFrames(tester, count: 4);
    expect(
      find.byKey(const ValueKey<String>('lyrics-cue-time-0')),
      findsOneWidget,
    );

    // 4. 动画进度 Tab：关闭当前句细进度条并持久化到设置。
    await tester.tap(find.byKey(const Key('lyrics-debug-tab-3')));
    await pumpFrames(tester, count: 4);
    await tester.tap(
      find.byKey(const Key('lyrics-debug-ctrl-showCueProgress')),
    );
    await tester.pump(const Duration(milliseconds: 260));
    await pumpFrames(tester, count: 4);
    expect(harness.settings.lyricRenderParams.showCueProgress, isFalse);

    // 关闭入口后仍保留已调整的参数（如 26sp 字号），再次打开入口后可继续查看/恢复。
    harness.settings.lyricTunerEnabled = false;
    await pumpFrames(tester, count: 4);
    expect(toggleFinder, findsNothing);
    expect(panelFinder, findsNothing);
    expect(harness.settings.lyricRenderParams.activeFontSize, 26.0);
    harness.settings.lyricTunerEnabled = true;
    await pumpFrames(tester, count: 4);

    // 拖动标题栏移动小窗口 + 复制参数 + 恢复默认 + 折叠 + 关闭。
    final beforeRect = tester.getRect(panelFinder);
    await tester.drag(
      find.byKey(const Key('lyrics-debug-tuner-drag')),
      const Offset(0, -80),
    );
    await pumpFrames(tester, count: 4);
    expect(tester.getRect(panelFinder).top, lessThan(beforeRect.top));

    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-copy')));
    await pumpFrames(tester, count: 2);
    expect(copiedText, contains('Kikoe 歌词渲染参数'));
    expect(copiedText, contains('activeFontSize: 26.0 sp'));

    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-reset')));
    await pumpFrames(tester, count: 4);
    expect(harness.settings.lyricRenderParams, LyricRenderParams.defaults);
    expect(LyricDebugTuner.instance.previewTimestamps, isFalse);

    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-minimize')));
    await pumpFrames(tester, count: 4);
    expect(tester.getRect(panelFinder).height, lessThan(50));

    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-close')));
    await pumpFrames(tester, count: 4);
    expect(panelFinder, findsNothing);

    // 切到横屏（含 480×320 紧屏幕）再打开调参小窗口：同样无溢出。
    await pumpPlayer(tester, width: 480, height: 320);
    await tester.tap(find.byKey(const Key('lyrics-debug-tune-toggle')));
    await pumpFrames(tester, count: 4);
    expect(panelFinder, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
    await pumpFrames(tester, count: 4);
    await flushTimers(tester);
  });

  testWidgets('设置开启入口后可在封面页调整布局、标题与单句歌词动效参数并联动切换作用域', (tester) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map?)?['text'] as String?;
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final doc = SubtitleDocument.parse('''WEBVTT

00:00:01.000 --> 00:00:05.000
夜里下起了小雨。

00:00:05.000 --> 00:00:10.000
风铃轻轻响了一下。
''');
    harness.playback.seedPlayingTrack(lyric: doc);
    harness.settings.lyricTunerEnabled = true;
    await pumpPlayer(tester, width: 390, height: 844);

    // 封面页右上角显示调参入口；点击后默认打开「封面页」作用域标签。
    final toggleFinder = find.byKey(const Key('lyrics-debug-tune-toggle'));
    expect(toggleFinder, findsOneWidget);
    await tester.tap(toggleFinder);
    await pumpFrames(tester, count: 4);

    final panelFinder = find.byKey(const Key('lyrics-debug-tuner-panel'));
    expect(panelFinder, findsOneWidget);
    expect(find.byKey(const Key('cover-debug-tab-0')), findsOneWidget);
    expect(find.byKey(const Key('cover-debug-tab-1')), findsOneWidget);
    expect(find.byKey(const Key('cover-debug-tab-2')), findsOneWidget);

    // 1. 布局封面 Tab：调整左右边距、封面圆角与封面↔标题间距并即时生效。
    final beforeCoverBox = tester.getRect(
      find.byKey(const Key('player-cover-box')),
    );
    final padSlider = tester.widget<Slider>(
      find.byKey(const Key('lyrics-debug-ctrl-coverHorizontalPadding')),
    );
    padSlider.onChanged!(30.0);
    await pumpFrames(tester, count: 4);
    final afterCoverBox = tester.getRect(
      find.byKey(const Key('player-cover-box')),
    );
    expect(beforeCoverBox.width - afterCoverBox.width, closeTo(24.0, 0.5));

    final radiusSlider = tester.widget<Slider>(
      find.byKey(const Key('lyrics-debug-ctrl-coverCornerRadius')),
    );
    radiusSlider.onChanged!(20.0);
    await pumpFrames(tester, count: 4);
    final clipRect = tester.widget<ClipRRect>(
      find.descendant(
        of: find.byKey(const Key('player-cover-box')),
        matching: find.byType(ClipRRect),
      ),
    );
    expect(clipRect.borderRadius, BorderRadius.circular(20));

    final beforeGap =
        tester.getRect(find.byKey(const Key('player-track-title'))).top -
        tester.getRect(find.byKey(const Key('player-cover-box'))).bottom;
    final gapFinder = find.byKey(
      const Key('lyrics-debug-ctrl-coverHeadingGapOverride'),
    );
    await tester.ensureVisible(gapFinder);
    tester.widget<Slider>(gapFinder).onChanged!(28.0);
    await pumpFrames(tester, count: 4);
    final afterGap =
        tester.getRect(find.byKey(const Key('player-track-title'))).top -
        tester.getRect(find.byKey(const Key('player-cover-box'))).bottom;
    expect(afterGap, closeTo(28.0, 1.5));
    expect(afterGap - beforeGap, greaterThanOrEqualTo(9.0));

    // 2. 标题歌词 Tab：调整曲目名字号、封面歌词字号/字重与水平居中。
    await tester.tap(find.byKey(const Key('cover-debug-tab-1')));
    await pumpFrames(tester, count: 4);
    tester
        .widget<Slider>(
          find.byKey(
            const Key('lyrics-debug-ctrl-coverTrackTitleFontSizeOverride'),
          ),
        )
        .onChanged!(26.0);
    final coverLyricSizeFinder = find.byKey(
      const Key('lyrics-debug-ctrl-coverLyricFontSize'),
    );
    await tester.ensureVisible(coverLyricSizeFinder);
    tester.widget<Slider>(coverLyricSizeFinder).onChanged!(23.0);
    final coverLyricWeightFinder = find.byKey(
      const Key('lyrics-debug-ctrl-coverLyricFontWeight-500'),
    );
    await tester.ensureVisible(coverLyricWeightFinder);
    await tester.tap(coverLyricWeightFinder);
    final coverLyricCenterFinder = find.byKey(
      const Key('lyrics-debug-ctrl-coverLyricCenter'),
    );
    await tester.ensureVisible(coverLyricCenterFinder);
    await tester.tap(coverLyricCenterFinder);
    await pumpFrames(tester, count: 4);

    final trackTitleText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('player-track-title')),
        matching: find.byType(Text),
      ),
    );
    expect(trackTitleText.style?.fontSize, 26.0);
    final previewTextFinder = find
        .descendant(
          of: find.byKey(const Key('player-lyrics-preview-current')),
          matching: find.byType(Text),
        )
        .first;
    final previewTextWidget = tester.widget<Text>(previewTextFinder);
    expect(previewTextWidget.style?.fontSize, 23.0);
    expect(previewTextWidget.style?.fontWeight, FontWeight.w500);
    expect(previewTextWidget.textAlign, TextAlign.center);
    final previewAreaRect = tester.getRect(
      find.byKey(const Key('player-lyrics-preview-area')),
    );
    final previewTextRect = tester.getRect(previewTextFinder);
    expect(
      (previewTextRect.center.dx - previewAreaRect.center.dx).abs(),
      lessThanOrEqualTo(2.0),
    );

    // 3. 切句动效 Tab：调大总时长与模糊强度后切句，验证过渡层正常渲染并完结。
    await tester.tap(find.byKey(const Key('cover-debug-tab-2')));
    await pumpFrames(tester, count: 4);
    tester
        .widget<Slider>(
          find.byKey(const Key('lyrics-debug-ctrl-coverTransitionDurationMs')),
        )
        .onChanged!(500.0);
    final blurFinder = find.byKey(
      const Key('lyrics-debug-ctrl-coverOutgoingBlurSigma'),
    );
    await tester.ensureVisible(blurFinder);
    tester.widget<Slider>(blurFinder).onChanged!(5.0);
    await pumpFrames(tester, count: 4);

    await harness.playback.seek(const Duration(seconds: 6));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.byKey(const Key('player-lyrics-preview-outgoing')),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 450));
    await pumpFrames(tester, count: 4);
    expect(tester.takeException(), isNull);

    // 4. 复制参数报告包含封面页变更；切到歌词页自动跟随切换作用域，也可手动切换回封面页。
    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-copy')));
    await pumpFrames(tester, count: 2);
    expect(copiedText, contains('[封面页参数]'));
    expect(copiedText, contains('coverHorizontalPadding: 30 dp'));
    expect(copiedText, contains('coverCornerRadius: 20 dp'));
    expect(copiedText, contains('coverLyricCenter: 开'));

    // 将调参窗拖到顶栏上方避免遮挡单句歌词点击区，再点击单句歌词进入歌词页。
    await tester.drag(
      find.byKey(const Key('lyrics-debug-tuner-drag')),
      const Offset(0, -320),
    );
    await pumpFrames(tester, count: 4);
    await tester.tap(find.byKey(const Key('player-lyrics-preview')));
    await settlePortraitSlide(tester);
    expect(find.byKey(const Key('lyrics-debug-tab-0')), findsOneWidget);
    expect(find.byKey(const Key('cover-debug-tab-0')), findsNothing);

    await tester.tap(find.byKey(const Key('lyrics-debug-scope-cover')));
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('cover-debug-tab-0')), findsOneWidget);

    // 恢复默认后全部封面与歌词参数清零，且无歌词横屏紧屏（480×320）默认打开横屏布局调参无溢出。
    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-reset')));
    await pumpFrames(tester, count: 4);
    expect(harness.settings.lyricRenderParams, LyricRenderParams.defaults);
    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-close')));
    await pumpFrames(tester, count: 4);
    expect(panelFinder, findsNothing);

    harness.playback.seedPlayingTrack(withLyric: false);
    await pumpPlayer(tester, width: 480, height: 320);
    expect(find.byKey(const Key('lyrics-debug-tune-toggle')), findsOneWidget);
    await tester.tap(find.byKey(const Key('lyrics-debug-tune-toggle')));
    await pumpFrames(tester, count: 4);
    expect(panelFinder, findsOneWidget);
    expect(find.byKey(const Key('landscape-layout-tab-0')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 2));
    await pumpFrames(tester, count: 4);
    await flushTimers(tester);
  });

  testWidgets('横屏模式下可独立调整横屏布局与横屏歌词参数，且与竖屏参数互不影响', (tester) async {
    final doc = SubtitleDocument.parse('''WEBVTT

00:00:01.000 --> 00:00:05.000
夜里下起了小雨，街道安静得只剩下雨声。

00:00:05.000 --> 00:00:10.000
你推门进来的时候，风铃轻轻响了一下。
''');
    harness.playback.seedPlayingTrack(lyric: doc);
    harness.settings.lyricTunerEnabled = true;

    // 1. 先在竖屏将竖屏当前句字号改为 26.0 sp。
    await pumpPlayer(tester, width: 390, height: 844);
    await enterLyricsMode(tester);
    await tester.tap(find.byKey(const Key('lyrics-debug-tune-toggle')));
    await pumpFrames(tester, count: 4);
    tester
        .widget<Slider>(
          find.byKey(const Key('lyrics-debug-ctrl-activeFontSize')),
        )
        .onChanged!(26.0);
    await pumpFrames(tester, count: 4);
    expect(
      harness.settings.lyricRenderParams.portraitLyrics.activeFontSize,
      26.0,
    );
    await tester.tap(find.byKey(const Key('lyrics-debug-tuner-close')));
    await pumpFrames(tester, count: 4);

    // 2. 切到横屏（844×390）打开调参：自动定位到「横屏歌词」，且横屏字号保持独立默认 24.0 sp。
    await pumpPlayer(tester, width: 844, height: 390);
    await tester.tap(find.byKey(const Key('lyrics-debug-tune-toggle')));
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('landscape-lyrics-tab-0')), findsOneWidget);
    final beforeLandscapeStyle = tester
        .widget<AnimatedDefaultTextStyle>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('lyrics-line-0')),
            matching: find.byType(AnimatedDefaultTextStyle),
          ),
        )
        .style;
    expect(beforeLandscapeStyle.fontSize, 24.0);

    // 修改横屏歌词当前句字号为 18.0 sp，不影响竖屏歌词参数。
    tester
        .widget<Slider>(
          find.byKey(const Key('lyrics-debug-ctrl-activeFontSize')),
        )
        .onChanged!(18.0);
    await pumpFrames(tester, count: 4);
    final afterLandscapeStyle = tester
        .widget<AnimatedDefaultTextStyle>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('lyrics-line-0')),
            matching: find.byType(AnimatedDefaultTextStyle),
          ),
        )
        .style;
    expect(afterLandscapeStyle.fontSize, 18.0);
    expect(
      harness.settings.lyricRenderParams.landscapeLyrics.activeFontSize,
      18.0,
    );
    expect(
      harness.settings.lyricRenderParams.portraitLyrics.activeFontSize,
      26.0,
    );

    // 支持一键从竖屏歌词复制参数到横屏歌词。
    await tester.tap(find.byKey(const Key('landscape-lyrics-copy-portrait')));
    await pumpFrames(tester, count: 4);
    expect(
      harness.settings.lyricRenderParams.landscapeLyrics.activeFontSize,
      26.0,
    );

    // 3. 切换到「横屏布局」作用域：调整左栏占比、中缝间距与横屏标题字号。
    await tester.tap(
      find.byKey(const Key('lyrics-debug-scope-landscape-layout')),
    );
    await pumpFrames(tester, count: 4);
    expect(find.byKey(const Key('landscape-layout-tab-0')), findsOneWidget);

    final beforeCoverWidth = tester
        .getRect(find.byKey(const Key('player-cover')))
        .width;
    final beforeControlsRight = tester
        .getRect(find.byKey(const Key('player-bottom-controls')))
        .right;
    final beforeLyricsLeft = tester
        .getRect(find.byKey(const Key('lyrics-fullscreen')))
        .left;

    tester
        .widget<Slider>(
          find.byKey(const Key('lyrics-debug-ctrl-landscapeLeftRatio')),
        )
        .onChanged!(0.34);
    tester
        .widget<Slider>(
          find.byKey(const Key('lyrics-debug-ctrl-landscapeColumnGapOverride')),
        )
        .onChanged!(52.0);
    await pumpFrames(tester, count: 4);

    final afterCoverWidth = tester
        .getRect(find.byKey(const Key('player-cover')))
        .width;
    final afterControlsRight = tester
        .getRect(find.byKey(const Key('player-bottom-controls')))
        .right;
    final afterLyricsLeft = tester
        .getRect(find.byKey(const Key('lyrics-fullscreen')))
        .left;
    expect(afterCoverWidth, lessThan(beforeCoverWidth));
    expect(
      afterLyricsLeft - afterControlsRight,
      greaterThan(beforeLyricsLeft - beforeControlsRight + 10.0),
    );

    await tester.tap(find.byKey(const Key('landscape-layout-tab-1')));
    await pumpFrames(tester, count: 4);
    final landscapeTitleFinder = find.byKey(
      const Key('lyrics-debug-ctrl-landscapeTrackTitleFontSizeOverride'),
    );
    await tester.ensureVisible(landscapeTitleFinder);
    tester.widget<Slider>(landscapeTitleFinder).onChanged!(23.0);
    await pumpFrames(tester, count: 4);
    final landscapeTitleText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('player-track-title')),
        matching: find.byType(Text),
      ),
    );
    expect(landscapeTitleText.style?.fontSize, 23.0);
    expect(
      harness.settings.lyricRenderParams.coverTrackTitleFontSizeOverride,
      isNull,
    );

    // 4. 在 480×320 极端窄矮横屏下依次切换四个作用域，全部无溢出。
    await pumpPlayer(tester, width: 480, height: 320);
    for (final scopeKey in const [
      Key('lyrics-debug-scope-lyrics'),
      Key('lyrics-debug-scope-cover'),
      Key('lyrics-debug-scope-landscape-layout'),
      Key('lyrics-debug-scope-landscape-lyrics'),
    ]) {
      await tester.tap(find.byKey(scopeKey));
      await pumpFrames(tester, count: 4);
      expect(tester.takeException(), isNull);
    }

    await tester.pump(const Duration(seconds: 2));
    await pumpFrames(tester, count: 4);
    await flushTimers(tester);
  });

  testWidgets('横屏窄垂直视口下歌词边界过渡使用更宽容的默认参数与居中判定且保底当前句', (tester) async {
    final doc = SubtitleDocument.parse('''WEBVTT

${[for (var i = 0; i < 24; i++) '${FormatUtils.duration(Duration(seconds: i * 4))}.000 --> ${FormatUtils.duration(Duration(seconds: (i + 1) * 4))}.000\n第$i句横屏长句测试前半段，第$i句在短屏高度下换行并测试宽容边界过渡表现。'].join('\n\n')}
''');
    harness.playback.seedPlayingTrack(lyric: doc);
    await pumpPlayer(tester, width: 844, height: 390);

    final edgeRenderObjects = tester
        .renderObjectList<RenderLyricEdgeLine>(
          find.descendant(
            of: find.byKey(const Key('lyrics-fullscreen')),
            matching: find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_LyricEdgeLineRenderWidget',
            ),
          ),
        )
        .toList();
    expect(edgeRenderObjects, isNotEmpty);

    // 横屏自动采用更宽容的默认参数（0.10 / 36dp / minScale 0.95 / minOpacity 0.25）与 tolerant 判定。
    final listFinder = find.descendant(
      of: find.byKey(const Key('lyrics-fullscreen')),
      matching: find.byType(ListView),
    );
    final scrollState = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)),
    );
    scrollState.position.jumpTo(320);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final scrolledEdges = tester
        .renderObjectList<RenderLyricEdgeLine>(
          find.descendant(
            of: find.byKey(const Key('lyrics-fullscreen')),
            matching: find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_LyricEdgeLineRenderWidget',
            ),
          ),
        )
        .toList();
    for (final r in scrolledEdges) {
      expect(r.debugOpacity, greaterThanOrEqualTo(0.249));
      expect(r.debugScale, greaterThanOrEqualTo(0.949));
    }

    // 切回自动跟随后切换到第 6 句，验证当前句在紧凑横屏视口内仍保底高可读（>= 0.85）。
    await pumpPlayer(tester, width: 480, height: 320);
    await harness.playback.seek(const Duration(seconds: 25));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await pumpFrames(tester, count: 6);
    final activeEdgeFinder = find.descendant(
      of: find.byKey(const ValueKey<String>('lyrics-line-6')),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_LyricEdgeLineRenderWidget',
      ),
    );
    if (activeEdgeFinder.evaluate().isNotEmpty) {
      final activeEdge = tester.renderObject<RenderLyricEdgeLine>(
        activeEdgeFinder,
      );
      expect(activeEdge.debugEdgeFactor, greaterThanOrEqualTo(0.85));
      expect(activeEdge.debugOpacity, greaterThanOrEqualTo(0.90));
    }
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
    await pumpFrames(tester, count: 4);
    await flushTimers(tester);
  });
}
