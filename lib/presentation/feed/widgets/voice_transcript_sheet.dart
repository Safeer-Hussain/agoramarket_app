import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/app_feedback.dart';
import '../../../domain/entities/video_pitch.dart';
import '../../../domain/entities/voice_transcript.dart';
import '../video_feed_provider.dart';
import 'waveform_scrubber_bar.dart';

class VoiceTranscriptSheet extends StatefulWidget {
  final VideoPitch pitch;

  const VoiceTranscriptSheet({super.key, required this.pitch});

  static Future<void> show(BuildContext context, VideoPitch pitch) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => VoiceTranscriptSheet(pitch: pitch),
    );
  }

  @override
  State<VoiceTranscriptSheet> createState() => _VoiceTranscriptSheetState();
}

class _VoiceTranscriptSheetState extends State<VoiceTranscriptSheet> {
  bool _highlightsOnly = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.of(context).size.height;
    final isCompactHeight = screenHeight < 520;

    return Consumer<VideoFeedProvider>(
      builder: (context, feedProvider, _) {
        final pitch = feedProvider.pitches.firstWhere(
          (p) => p.id == widget.pitch.id,
          orElse: () => widget.pitch,
        );
        final telemetry = feedProvider.getTelemetryForPitch(pitch);
        final activeSegment = feedProvider.getActiveSegmentForPitch(pitch);
        final positionLabel = feedProvider.getFormattedPosition(pitch);

        final visibleSegments = _highlightsOnly
            ? telemetry.segments.where((s) => s.isTechnicalHighlight).toList()
            : telemetry.segments;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: screenHeight * 0.88),
            child: Container(
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: isCompactHeight
                  ? SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildTopControls(
                            context,
                            colorScheme,
                            feedProvider,
                            pitch,
                            telemetry,
                            positionLabel,
                          ),
                          const SizedBox(height: 10),
                          if (visibleSegments.isEmpty)
                            _buildEmptyHighlights(colorScheme)
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: visibleSegments.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) =>
                                  _buildSegmentTile(
                                    context,
                                    colorScheme,
                                    feedProvider,
                                    pitch,
                                    visibleSegments[index],
                                    activeSegment?.id ==
                                        visibleSegments[index].id,
                                  ),
                            ),
                        ],
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildTopControls(
                            context,
                            colorScheme,
                            feedProvider,
                            pitch,
                            telemetry,
                            positionLabel,
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: visibleSegments.isEmpty
                                ? _buildEmptyHighlights(colorScheme)
                                : ListView.separated(
                                    physics: const ClampingScrollPhysics(),
                                    itemCount: visibleSegments.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (context, index) =>
                                        _buildSegmentTile(
                                          context,
                                          colorScheme,
                                          feedProvider,
                                          pitch,
                                          visibleSegments[index],
                                          activeSegment?.id ==
                                              visibleSegments[index].id,
                                        ),
                                  ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopControls(
    BuildContext context,
    ColorScheme colorScheme,
    VideoFeedProvider feedProvider,
    VideoPitch pitch,
    VoiceTelemetrySnapshot telemetry,
    String positionLabel,
  ) {
    final highlightCount = telemetry.segments
        .where((s) => s.isTechnicalHighlight)
        .length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Title bar
        Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: colorScheme.surfaceContainerHighest,
              backgroundImage: AssetImage(pitch.creatorAvatar),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Voice Pitch & Speech Telemetry',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${pitch.creatorName} - ${pitch.role}',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copy full transcript',
              onPressed: () {
                final text = telemetry.segments
                    .map((s) => '[${s.formattedStartTime}] ${s.text}')
                    .join('\n');
                Clipboard.setData(ClipboardData(text: text));
                AppFeedback.showSuccess(
                  context,
                  'Synchronized transcript copied to clipboard.',
                );
              },
              icon: Icon(
                Icons.copy_all_rounded,
                size: 20,
                color: colorScheme.primary,
              ),
            ),
            IconButton(
              tooltip: 'Close transcript viewer',
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(
                Icons.close_rounded,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Telemetry KPI Chips
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _MetricBadge(
              icon: Icons.speed_rounded,
              label: '${telemetry.averageWpm.toStringAsFixed(0)} WPM',
              colorScheme: colorScheme,
            ),
            _MetricBadge(
              icon: Icons.verified_outlined,
              label: '${telemetry.clarityScore.toStringAsFixed(1)}% Clarity',
              colorScheme: colorScheme,
            ),
            _MetricBadge(
              icon: Icons.graphic_eq_rounded,
              label: '${telemetry.pitchModulationHz.toStringAsFixed(0)} Hz',
              colorScheme: colorScheme,
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Interactive Audio Deck & Waveform Scrubber
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WaveformScrubberBar(
                waveformEnvelope: telemetry.waveformEnvelope,
                progress: feedProvider.playbackProgress,
                isPlaying: feedProvider.isPlaying,
                isMuted: feedProvider.isMuted,
                height: 38,
                onSeek: (next) => feedProvider.setPlaybackProgress(next),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    tooltip: feedProvider.isPlaying
                        ? 'Pause synthesizer playback'
                        : 'Resume synthesizer playback',
                    onPressed: () => feedProvider.togglePlayPause(),
                    icon: Icon(
                      feedProvider.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(44, 32),
                    ),
                    onPressed: () => feedProvider.cyclePlaybackSpeed(),
                    child: Text(
                      '${feedProvider.playbackSpeed}x',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: feedProvider.isMuted ? 'Unmute' : 'Mute',
                    onPressed: () => feedProvider.toggleMute(),
                    icon: Icon(
                      feedProvider.isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      positionLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Filter chips (Wrap prevents horizontal overflow on narrow widths)
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text('All Segments (${telemetry.segments.length})'),
              selected: !_highlightsOnly,
              onSelected: (_) => setState(() => _highlightsOnly = false),
            ),
            ChoiceChip(
              label: Text('Key Highlights ($highlightCount)'),
              selected: _highlightsOnly,
              onSelected: (_) => setState(() => _highlightsOnly = true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyHighlights(ColorScheme colorScheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'No highlighted technical segments matched this filter.',
        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
      ),
    );
  }

  Widget _buildSegmentTile(
    BuildContext context,
    ColorScheme colorScheme,
    VideoFeedProvider feedProvider,
    VideoPitch pitch,
    TranscriptSegment segment,
    bool isActive,
  ) {
    return Semantics(
      button: true,
      selected: isActive,
      label: 'Jump to ${segment.formattedStartTime}: ${segment.text}',
      child: InkWell(
        onTap: () => feedProvider.seekToSegment(pitch, segment),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isActive
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive
                  ? colorScheme.primary
                  : colorScheme.outlineVariant,
              width: isActive ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? colorScheme.primary
                          : colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      segment.formattedStartTime,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isActive
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${segment.speechRateWpm.toStringAsFixed(0)} WPM',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (segment.isTechnicalHighlight)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Tech Highlight',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  if (isActive) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.graphic_eq_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                segment.text,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: colorScheme.onSurface,
                ),
              ),
              if (segment.matchedKeywords.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: segment.matchedKeywords.map((kw) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        kw,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final ColorScheme colorScheme;

  const _MetricBadge({
    required this.icon,
    required this.label,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colorScheme.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
