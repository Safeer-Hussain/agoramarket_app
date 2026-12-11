import 'package:agora_market_app/core/performance/render_latency_monitor.dart';
import 'package:agora_market_app/core/theme/app_theme.dart';
import 'package:agora_market_app/core/theme/theme_provider.dart';
import 'package:agora_market_app/presentation/feed/video_feed_provider.dart';
import 'package:agora_market_app/presentation/feed/video_feed_view.dart';
import 'package:agora_market_app/presentation/feed/widgets/live_caption_pill.dart';
import 'package:agora_market_app/presentation/feed/widgets/voice_transcript_sheet.dart';
import 'package:agora_market_app/presentation/feed/widgets/waveform_scrubber_bar.dart';
import 'package:agora_market_app/presentation/profile/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mocks/mock_repositories.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Widget> buildTestHarness({
    required VideoFeedProvider feedProvider,
    bool darkTheme = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final mockMarketplace = feedProvider.repository;
    final mockProfile = MockProfileRepository();

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider(prefs: prefs)),
        ChangeNotifierProvider(create: (_) => RenderLatencyMonitor()),
        ChangeNotifierProvider.value(value: feedProvider),
        ChangeNotifierProvider(
          create: (_) => ProfileProvider(
            profileRepository: mockProfile,
            marketplaceRepository: mockMarketplace,
            prefs: prefs,
          ),
        ),
      ],
      child: MaterialApp(
        theme: darkTheme ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: const VideoFeedView(),
      ),
    );
  }

  group('Sprint 31 Voice Pitch Synthesizer & Transcript HUD Tests', () {
    testWidgets(
      'Renders LiveCaptionPill and interactive WaveformScrubberBar in portrait mode',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockRepo = MockMarketplaceRepository();
        final feedProvider = VideoFeedProvider(repository: mockRepo);
        await feedProvider.loadPitches();

        await tester.pumpWidget(
          await buildTestHarness(feedProvider: feedProvider),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiveCaptionPill), findsOneWidget);
        expect(find.byType(WaveformScrubberBar), findsOneWidget);
        expect(find.text('SYNC TRANSCRIPT'), findsOneWidget);

        // Toggle subtitles button hides LiveCaptionPill and shows compact restore chip
        final toggleFinder = find.bySemanticsLabel(
          'Hide synchronized transcript captions',
        );
        expect(toggleFinder, findsOneWidget);
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();

        expect(feedProvider.showTranscriptHud, isFalse);
        expect(find.byType(LiveCaptionPill), findsNothing);
        expect(find.text('Transcript & Audio'), findsOneWidget);
      },
    );

    testWidgets(
      'Dragging WaveformScrubberBar updates playback progress and transcript viewer seeks segments',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockRepo = MockMarketplaceRepository();
        final feedProvider = VideoFeedProvider(repository: mockRepo);
        await feedProvider.loadPitches();
        feedProvider.setPlaybackProgress(0.1);

        await tester.pumpWidget(
          await buildTestHarness(feedProvider: feedProvider, darkTheme: false),
        );
        await tester.pumpAndSettle();

        // Drag across waveform scrubber
        final scrubber = find.byType(WaveformScrubberBar).first;
        await tester.drag(scrubber, const Offset(120, 0));
        await tester.pumpAndSettle();

        expect(feedProvider.playbackProgress, greaterThan(0.1));

        // Open VoiceTranscriptSheet by tapping SYNC TRANSCRIPT
        await tester.tap(find.text('SYNC TRANSCRIPT'));
        await tester.pumpAndSettle();

        expect(find.byType(VoiceTranscriptSheet), findsOneWidget);
        expect(find.text('Voice Pitch & Speech Telemetry'), findsOneWidget);
        expect(find.textContaining('WPM'), findsWidgets);

        // Tap segment inside sheet using descendant finder
        final targetPitch = feedProvider.currentPitch!;
        final targetSegments = feedProvider
            .getTelemetryForPitch(targetPitch)
            .segments;
        if (targetSegments.isNotEmpty) {
          final segFinder = find.descendant(
            of: find.byType(VoiceTranscriptSheet),
            matching: find.text(targetSegments.first.text),
          );
          await tester.ensureVisible(segFinder.first);
          await tester.tap(segFinder.first);
          await tester.pumpAndSettle();
          expect(
            feedProvider.getActiveSegmentForPitch(targetPitch)?.id,
            targetSegments.first.id,
          );
        }

        // Toggle Key Highlights filter inside sheet
        final highlightsChip = find.descendant(
          of: find.byType(VoiceTranscriptSheet),
          matching: find.textContaining('Key Highlights'),
        );
        await tester.tap(highlightsChip.first);
        await tester.pumpAndSettle();

        // Verify copy transcript action shows feedback
        await tester.tap(find.byTooltip('Copy full transcript'));
        await tester.pumpAndSettle();
        expect(
          find.text('Synchronized transcript copied to clipboard.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Zero RenderFlex overflow on 800x360 landscape viewport including transcript sheet',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockRepo = MockMarketplaceRepository();
        final feedProvider = VideoFeedProvider(repository: mockRepo);
        await feedProvider.loadPitches();

        await tester.pumpWidget(
          await buildTestHarness(feedProvider: feedProvider),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiveCaptionPill), findsOneWidget);
        expect(find.byType(WaveformScrubberBar), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Scroll right pane into view and open transcript modal sheet on 800x360
        final btnFinder = find.byTooltip(
          'Voice pitch transcript and telemetry',
        );
        await tester.ensureVisible(btnFinder);
        await tester.pumpAndSettle();
        await tester.tap(btnFinder);
        await tester.pumpAndSettle();

        expect(find.byType(VoiceTranscriptSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
