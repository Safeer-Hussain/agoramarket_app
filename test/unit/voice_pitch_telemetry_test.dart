import 'package:agora_market_app/core/utils/voice_pitch_synthesizer.dart';
import 'package:agora_market_app/domain/entities/video_pitch.dart';
import 'package:agora_market_app/presentation/feed/video_feed_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mocks/mock_repositories.dart';

void main() {
  group('VoicePitchSynthesizer Unit Tests', () {
    const samplePitch = VideoPitch(
      id: 'pitch_voice_01',
      title: '120FPS Flutter Shader Pipeline',
      creatorName: 'Safeer Hussain',
      creatorAvatar: 'assets/images/avatar_safeer.png',
      role: 'Principal Flutter Architect',
      hourlyRate: 95.0,
      currency: 'USD',
      locationName: 'Gulberg III, Lahore',
      latitude: 31.5204,
      longitude: 74.3587,
      category: 'Freelancer',
      videoAsset: 'assets/images/thumb_mobile_arch.png',
      thumbnailAsset: 'assets/images/thumb_mobile_arch.png',
      likesCount: 100,
      bookmarksCount: 25,
      isLiked: false,
      isBookmarked: false,
      pitchScript: 'Welcome to our sub-8ms architecture showcase. We optimize Flutter rendering with custom canvas telemetry. Every Dart frame stays deterministic under load.',
      skills: ['Flutter', 'Dart', 'Custom Canvas'],
      createdAt: '2026-12-11T00:00:00Z',
    );

    test(
      'synthesizes contiguous timed segments and bounded waveform envelope',
      () {
        final snapshot = VoicePitchSynthesizer.synthesizeFromPitch(samplePitch);

        expect(snapshot.pitchId, 'pitch_voice_01');
        expect(snapshot.totalDurationMs, greaterThanOrEqualTo(18000));
        expect(snapshot.waveformEnvelope.length, 48);
        for (final bar in snapshot.waveformEnvelope) {
          expect(bar, greaterThanOrEqualTo(0.12));
          expect(bar, lessThanOrEqualTo(1.0));
        }

        expect(snapshot.segments.length, greaterThanOrEqualTo(3));
        expect(snapshot.segments.first.startMs, 0);
        expect(snapshot.segments.last.endMs, snapshot.totalDurationMs);

        for (int i = 1; i < snapshot.segments.length; i++) {
          expect(
            snapshot.segments[i].startMs,
            equals(snapshot.segments[i - 1].endMs),
          );
        }
      },
    );

    test('detects skill keywords as technical highlight segments', () {
      final snapshot = VoicePitchSynthesizer.synthesizeFromPitch(samplePitch);

      final highlights = snapshot.segments
          .where((s) => s.isTechnicalHighlight)
          .toList();
      expect(highlights, isNotEmpty);
      expect(
        highlights.any((s) => s.matchedKeywords.contains('Flutter')),
        isTrue,
      );
      expect(highlights.any((s) => s.matchedKeywords.contains('Dart')), isTrue);
    });

    test('maps playback progress to matching active segment cleanly', () {
      final snapshot = VoicePitchSynthesizer.synthesizeFromPitch(samplePitch);

      final firstSeg = snapshot.segments.first;
      final lastSeg = snapshot.segments.last;

      final atStart = snapshot.activeSegmentAt(0.0);
      expect(atStart?.id, firstSeg.id);

      final atEnd = snapshot.activeSegmentAt(0.99);
      expect(atEnd?.id, lastSeg.id);
    });

    test('synthesizes clean fallback script when pitchScript is blank', () {
      final emptyScriptPitch = samplePitch.copyWith(pitchScript: '   ');
      final snapshot = VoicePitchSynthesizer.synthesizeFromPitch(
        emptyScriptPitch,
        sampleCount: 24,
      );

      expect(snapshot.waveformEnvelope.length, 24);
      expect(snapshot.segments, isNotEmpty);
      expect(snapshot.segments.first.text, contains('120FPS Flutter'));
    });
  });

  group('VideoFeedProvider Speech Telemetry Tests', () {
    late MockMarketplaceRepository mockRepo;
    late VideoFeedProvider provider;

    setUp(() {
      mockRepo = MockMarketplaceRepository();
      provider = VideoFeedProvider(repository: mockRepo);
    });

    test(
      'caches voice telemetry and seeks accurately to chosen segment',
      () async {
        await provider.loadPitches();
        final pitch = provider.currentPitch!;
        final telemetry = provider.getTelemetryForPitch(pitch);
        expect(telemetry.segments, isNotEmpty);

        final targetSegment = telemetry.segments.last;
        provider.seekToSegment(pitch, targetSegment);

        final activeAfterSeek = provider.getActiveSegmentForPitch(pitch);
        expect(activeAfterSeek?.id, targetSegment.id);
        expect(
          provider.getFormattedPosition(pitch),
          contains(' / ${telemetry.segments.last.formattedEndTime}'),
        );
      },
    );

    test(
      'advancePlayback steps forward proportionally to speed when playing',
      () async {
        await provider.loadPitches();
        provider.setPlaybackProgress(0.0);
        expect(provider.isPlaying, isTrue);

        provider.advancePlayback(2.0);
        final progressAt1x = provider.playbackProgress;
        expect(progressAt1x, greaterThan(0.0));

        // Double speed doubles advancement delta
        provider.cyclePlaybackSpeed(); // 1.5x
        provider.cyclePlaybackSpeed(); // 2.0x
        provider.setPlaybackProgress(0.0);
        provider.advancePlayback(2.0);
        final progressAt2x = provider.playbackProgress;
        expect(progressAt2x, closeTo(progressAt1x * 2.0, 0.0001));

        // Paused playback does not advance
        provider.togglePlayPause();
        provider.advancePlayback(5.0);
        expect(provider.playbackProgress, closeTo(progressAt2x, 0.0001));
      },
    );

    test('toggleTranscriptHud flips HUD caption overlay state', () async {
      await provider.loadPitches();
      expect(provider.showTranscriptHud, isTrue);
      provider.toggleTranscriptHud();
      expect(provider.showTranscriptHud, isFalse);
      provider.toggleTranscriptHud();
      expect(provider.showTranscriptHud, isTrue);
    });
  });
}
