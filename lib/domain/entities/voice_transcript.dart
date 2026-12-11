class TranscriptSegment {
  final String id;
  final int startMs;
  final int endMs;
  final String text;
  final double peakAmplitude;
  final double speechRateWpm;
  final bool isTechnicalHighlight;
  final List<String> matchedKeywords;

  const TranscriptSegment({
    required this.id,
    required this.startMs,
    required this.endMs,
    required this.text,
    required this.peakAmplitude,
    required this.speechRateWpm,
    this.isTechnicalHighlight = false,
    this.matchedKeywords = const [],
  });

  int get durationMs => (endMs - startMs).clamp(1, 3600000);

  bool containsPosition(int positionMs) {
    return positionMs >= startMs && positionMs < endMs;
  }

  double progressWithinSegment(int positionMs) {
    if (positionMs <= startMs) return 0.0;
    if (positionMs >= endMs) return 1.0;
    return ((positionMs - startMs) / durationMs).clamp(0.0, 1.0);
  }

  String get formattedStartTime => _formatMs(startMs);
  String get formattedEndTime => _formatMs(endMs);

  static String _formatMs(int ms) {
    final totalSeconds = (ms / 1000).floor().clamp(0, 3599);
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

class VoiceTelemetrySnapshot {
  final String pitchId;
  final int totalDurationMs;
  final double averageWpm;
  final double clarityScore;
  final double pitchModulationHz;
  final List<double> waveformEnvelope;
  final List<TranscriptSegment> segments;

  const VoiceTelemetrySnapshot({
    required this.pitchId,
    required this.totalDurationMs,
    required this.averageWpm,
    required this.clarityScore,
    required this.pitchModulationHz,
    required this.waveformEnvelope,
    required this.segments,
  });

  int positionMsFromProgress(double progress) {
    final clamped = progress.clamp(0.0, 1.0);
    return (clamped * totalDurationMs).round().clamp(0, totalDurationMs);
  }

  TranscriptSegment? activeSegmentAt(double progress) {
    if (segments.isEmpty) return null;
    final posMs = positionMsFromProgress(progress);
    for (final segment in segments) {
      if (segment.containsPosition(posMs)) {
        return segment;
      }
    }
    return segments.last;
  }

  String formatTimestampAt(double progress) {
    final posMs = positionMsFromProgress(progress);
    return '${TranscriptSegment._formatMs(posMs)} / ${TranscriptSegment._formatMs(totalDurationMs)}';
  }
}
