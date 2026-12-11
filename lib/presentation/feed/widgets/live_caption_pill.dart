import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/video_pitch.dart';
import '../video_feed_provider.dart';
import 'voice_transcript_sheet.dart';
import 'waveform_scrubber_bar.dart';

class LiveCaptionPill extends StatelessWidget {
  final VideoPitch pitch;
  final bool showMetricsRow;

  const LiveCaptionPill({
    super.key,
    required this.pitch,
    this.showMetricsRow = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final feedProvider = Provider.of<VideoFeedProvider>(context);
    final telemetry = feedProvider.getTelemetryForPitch(pitch);
    final activeSegment = feedProvider.getActiveSegmentForPitch(pitch);
    final timestampLabel = feedProvider.getFormattedPosition(pitch);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (activeSegment?.isTechnicalHighlight ?? false)
              ? colorScheme.primary.withValues(alpha: 0.75)
              : colorScheme.outlineVariant,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label:
                'Open synchronized voice transcript and speech telemetry for ${pitch.title}',
            child: InkWell(
              onTap: () => VoiceTranscriptSheet.show(context, pitch),
              borderRadius: BorderRadius.circular(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.graphic_eq_rounded,
                        size: 13,
                        color: feedProvider.isMuted
                            ? colorScheme.outline
                            : colorScheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'SYNC TRANSCRIPT',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        timestampLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.open_in_full_rounded,
                        size: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    activeSegment?.text ?? pitch.pitchScript,
                    maxLines: showMetricsRow ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          WaveformScrubberBar(
            waveformEnvelope: telemetry.waveformEnvelope,
            progress: feedProvider.playbackProgress,
            isPlaying: feedProvider.isPlaying,
            isMuted: feedProvider.isMuted,
            height: showMetricsRow ? 30.0 : 22.0,
            onSeek: (next) => feedProvider.setPlaybackProgress(next),
          ),
          if (showMetricsRow) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _MiniTelemetryTag(
                  label: '${telemetry.averageWpm.toStringAsFixed(0)} WPM',
                  colorScheme: colorScheme,
                ),
                _MiniTelemetryTag(
                  label:
                      '${telemetry.clarityScore.toStringAsFixed(0)}% Clarity',
                  colorScheme: colorScheme,
                ),
                _MiniTelemetryTag(
                  label: '${telemetry.pitchModulationHz.toStringAsFixed(0)} Hz',
                  colorScheme: colorScheme,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniTelemetryTag extends StatelessWidget {
  final String label;
  final ColorScheme colorScheme;

  const _MiniTelemetryTag({required this.label, required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
