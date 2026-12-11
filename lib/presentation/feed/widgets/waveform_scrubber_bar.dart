import 'package:flutter/material.dart';

class WaveformScrubberBar extends StatelessWidget {
  final List<double> waveformEnvelope;
  final double progress;
  final bool isPlaying;
  final bool isMuted;
  final double height;
  final ValueChanged<double> onSeek;

  const WaveformScrubberBar({
    super.key,
    required this.waveformEnvelope,
    required this.progress,
    required this.isPlaying,
    required this.isMuted,
    required this.onSeek,
    this.height = 36.0,
  });

  void _handleLocalDx(double localDx, double maxWidth) {
    if (maxWidth <= 0) return;
    final next = (localDx / maxWidth).clamp(0.0, 1.0);
    onSeek(next);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final clampedProgress = progress.clamp(0.0, 1.0);

    return Semantics(
      slider: true,
      label: 'Voice pitch waveform audio scrubber',
      value: '${(clampedProgress * 100).round()}%',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 240.0;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) =>
                _handleLocalDx(details.localPosition.dx, width),
            onHorizontalDragStart: (details) =>
                _handleLocalDx(details.localPosition.dx, width),
            onHorizontalDragUpdate: (details) =>
                _handleLocalDx(details.localPosition.dx, width),
            child: SizedBox(
              width: width,
              height: height,
              child: CustomPaint(
                painter: _WaveformBarPainter(
                  envelope: waveformEnvelope,
                  progress: clampedProgress,
                  isPlaying: isPlaying,
                  isMuted: isMuted,
                  activeColor: colorScheme.primary,
                  inactiveColor: colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.32,
                  ),
                  needleColor: colorScheme.secondary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WaveformBarPainter extends CustomPainter {
  final List<double> envelope;
  final double progress;
  final bool isPlaying;
  final bool isMuted;
  final Color activeColor;
  final Color inactiveColor;
  final Color needleColor;

  _WaveformBarPainter({
    required this.envelope,
    required this.progress,
    required this.isPlaying,
    required this.isMuted,
    required this.activeColor,
    required this.inactiveColor,
    required this.needleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (envelope.isEmpty || size.width <= 0 || size.height <= 0) return;

    final barCount = envelope.length;
    final slotWidth = size.width / barCount;
    final barWidth = (slotWidth * 0.58).clamp(2.0, 6.0);
    final midY = size.height / 2;
    final maxBarHeight = size.height * 0.82;

    final playedPaint = Paint()
      ..color = isMuted ? inactiveColor.withValues(alpha: 0.65) : activeColor
      ..style = PaintingStyle.fill;

    final unplayedPaint = Paint()
      ..color = inactiveColor
      ..style = PaintingStyle.fill;

    for (int i = 0; i < barCount; i++) {
      final barCenterRatio = (i + 0.5) / barCount;
      final isPlayed = barCenterRatio <= progress;
      final rawAmp = envelope[i].clamp(0.12, 1.0);
      final attenuatedAmp = isMuted ? (0.18 + rawAmp * 0.25) : rawAmp;
      final barHeight = (attenuatedAmp * maxBarHeight).clamp(4.0, maxBarHeight);

      final x = (i * slotWidth) + ((slotWidth - barWidth) / 2);
      final top = midY - (barHeight / 2);

      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, top, barWidth, barHeight),
        Radius.circular(barWidth / 2),
      );
      canvas.drawRRect(rrect, isPlayed ? playedPaint : unplayedPaint);
    }

    // Draw interactive playhead cursor line
    final needleX = (progress * size.width).clamp(1.5, size.width - 1.5);
    final needlePaint = Paint()
      ..color = needleColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(needleX, 2.0),
      Offset(needleX, size.height - 2.0),
      needlePaint,
    );

    if (isPlaying && !isMuted) {
      final dotPaint = Paint()
        ..color = needleColor
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(needleX, 3.0), 3.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformBarPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.isMuted != isMuted ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.envelope != envelope;
  }
}
