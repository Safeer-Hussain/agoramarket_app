import 'dart:math' as math;

import '../../domain/entities/video_pitch.dart';
import '../../domain/entities/voice_transcript.dart';

class VoicePitchSynthesizer {
  static const int defaultWaveformSamples = 48;

  /// Synthesizes deterministic speech telemetry, timed transcript segments,
  /// and an acoustic waveform envelope from a pitch's metadata and script.
  static VoiceTelemetrySnapshot synthesizeFromPitch(
    VideoPitch pitch, {
    int sampleCount = defaultWaveformSamples,
  }) {
    final safeSampleCount = sampleCount.clamp(12, 128);
    final rawScript = pitch.pitchScript.trim().isNotEmpty
        ? pitch.pitchScript.trim()
        : 'Delivering ${pitch.title} as ${pitch.role} using ${pitch.skills.join(', ')}.';

    final chunks = _splitIntoSpeechClauses(rawScript);
    final seed = _stableHash(pitch.id);

    // Target realistic speaking rate around 148 to 168 WPM
    final averageWpm = 148.0 + ((seed % 21).toDouble());
    final clarityScore = 94.5 + (((seed >> 4) % 50) / 10.0);
    final pitchModulationHz = 118.0 + (((seed >> 8) % 38).toDouble());

    // Compute duration proportionally per word with a natural floor
    final wordCounts = chunks.map(_countWords).toList();
    final totalWords = wordCounts
        .fold<int>(0, (sum, c) => sum + c)
        .clamp(1, 500);
    final computedDurationMs = ((totalWords / averageWpm) * 60000).round();
    final totalDurationMs = computedDurationMs.clamp(18000, 48000);

    final segments = <TranscriptSegment>[];
    int cursorMs = 0;

    for (int i = 0; i < chunks.length; i++) {
      final chunk = chunks[i];
      final words = wordCounts[i];
      final isLast = i == chunks.length - 1;
      final segDurationMs = isLast
          ? (totalDurationMs - cursorMs).clamp(1500, totalDurationMs)
          : ((totalDurationMs * (words / totalWords)).round()).clamp(
              1800,
              totalDurationMs - cursorMs,
            );

      final endMs = isLast
          ? totalDurationMs
          : (cursorMs + segDurationMs).clamp(cursorMs + 1, totalDurationMs);

      final matchedSkills = _extractMatchedKeywords(chunk, pitch.skills);
      final isHighlight =
          matchedSkills.isNotEmpty ||
          chunk.toLowerCase().contains('architecture') ||
          chunk.toLowerCase().contains('latency') ||
          chunk.toLowerCase().contains('zero') ||
          chunk.toLowerCase().contains('scale');

      final phase = ((seed % 17) + (i * 1.37));
      final basePeak = isHighlight ? 0.84 : 0.62;
      final peakAmplitude = (basePeak + (math.sin(phase).abs() * 0.14)).clamp(
        0.35,
        1.0,
      );
      final segmentWpm = (averageWpm + (math.cos(phase) * 9.0)).clamp(
        125.0,
        190.0,
      );

      segments.add(
        TranscriptSegment(
          id: '${pitch.id}_seg_$i',
          startMs: cursorMs,
          endMs: endMs,
          text: chunk,
          peakAmplitude: peakAmplitude,
          speechRateWpm: double.parse(segmentWpm.toStringAsFixed(1)),
          isTechnicalHighlight: isHighlight,
          matchedKeywords: matchedSkills,
        ),
      );

      cursorMs = endMs;
    }

    final envelope = _buildWaveformEnvelope(
      segments: segments,
      totalDurationMs: totalDurationMs,
      sampleCount: safeSampleCount,
      seed: seed,
    );

    return VoiceTelemetrySnapshot(
      pitchId: pitch.id,
      totalDurationMs: totalDurationMs,
      averageWpm: double.parse(averageWpm.toStringAsFixed(1)),
      clarityScore: double.parse(clarityScore.toStringAsFixed(1)),
      pitchModulationHz: double.parse(pitchModulationHz.toStringAsFixed(1)),
      waveformEnvelope: envelope,
      segments: segments,
    );
  }

  static double progressForSegment(
    TranscriptSegment segment,
    int totalDurationMs,
  ) {
    if (totalDurationMs <= 0) return 0.0;
    return ((segment.startMs + 250) / totalDurationMs).clamp(0.0, 0.98);
  }

  static List<String> _splitIntoSpeechClauses(String script) {
    final sentenceParts = script
        .split(RegExp(r'(?<=[.!?])\s+|\s*;\s*'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final clauses = <String>[];
    for (final sentence in sentenceParts) {
      final words = sentence.split(RegExp(r'\s+'));
      if (words.length <= 10) {
        clauses.add(sentence);
      } else {
        // Group long sentences cleanly on commas or 8-word spans
        final commaParts = sentence
            .split(RegExp(r'(?<=,)\s+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();

        for (final part in commaParts) {
          final partWords = part.split(RegExp(r'\s+'));
          if (partWords.length <= 10) {
            clauses.add(part);
          } else {
            for (int start = 0; start < partWords.length; start += 8) {
              final end = math.min(start + 8, partWords.length);
              clauses.add(partWords.sublist(start, end).join(' '));
            }
          }
        }
      }
    }

    if (clauses.isEmpty) {
      return [script];
    }

    // Merge tiny trailing fragment (<= 3 words) into previous clause if present
    if (clauses.length > 1 && _countWords(clauses.last) <= 3) {
      final tail = clauses.removeLast();
      clauses[clauses.length - 1] = '${clauses.last} $tail';
    }

    return clauses;
  }

  static int _countWords(String text) {
    return text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length
        .clamp(1, 500);
  }

  static List<String> _extractMatchedKeywords(
    String clause,
    List<String> skills,
  ) {
    final lowerClause = clause.toLowerCase();
    final matched = <String>[];
    for (final skill in skills) {
      final trimmed = skill.trim();
      if (trimmed.isNotEmpty && lowerClause.contains(trimmed.toLowerCase())) {
        matched.add(trimmed);
      }
    }
    return matched;
  }

  static List<double> _buildWaveformEnvelope({
    required List<TranscriptSegment> segments,
    required int totalDurationMs,
    required int sampleCount,
    required int seed,
  }) {
    final bars = <double>[];
    for (int i = 0; i < sampleCount; i++) {
      final progress = i / (sampleCount - 1);
      final posMs = (progress * totalDurationMs).round();

      double energy = 0.55;
      bool nearBoundary = false;
      for (final seg in segments) {
        if (posMs >= seg.startMs && posMs <= seg.endMs) {
          energy = seg.peakAmplitude;
          if ((posMs - seg.startMs).abs() < 450 ||
              (seg.endMs - posMs).abs() < 450) {
            nearBoundary = true;
          }
          break;
        }
      }

      final harmonic =
          math.sin((i * 0.72) + (seed % 11)).abs() * 0.42 +
          math.cos((i * 1.45) - (seed % 7)).abs() * 0.25;
      final cadenceDrop = nearBoundary ? 0.48 : 1.0;
      final amplitude = (0.16 + (energy * harmonic * cadenceDrop)).clamp(
        0.14,
        1.0,
      );
      bars.add(double.parse(amplitude.toStringAsFixed(3)));
    }
    return bars;
  }

  static int _stableHash(String input) {
    int hash = 5381;
    for (int i = 0; i < input.length; i++) {
      hash = ((hash << 5) + hash + input.codeUnitAt(i)) & 0x7fffffff;
    }
    return hash;
  }
}
