import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../core/constants/class_names.dart';
import '../models/detection_result.dart';

class DetectionOverlay extends StatelessWidget {
  const DetectionOverlay({
    super.key,
    required this.detections,
  });

  final List<DetectionSnapshot> detections;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _DetectionOverlayPainter(detections),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _DetectionOverlayPainter extends CustomPainter {
  _DetectionOverlayPainter(this.detections);

  final List<DetectionSnapshot> detections;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = AppColors.tertiary;

    final Paint dangerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = AppColors.danger;

    for (final DetectionSnapshot detection in detections) {
      final bool isMissing = normalizeClassName(detection.className).startsWith('sin_') ||
          normalizeClassName(detection.className).startsWith('no_');
      final Rect rect = Rect.fromLTWH(
        detection.normalizedBox.left * size.width,
        detection.normalizedBox.top * size.height,
        detection.normalizedBox.width * size.width,
        detection.normalizedBox.height * size.height,
      );

      canvas.drawRect(rect, isMissing ? dangerPaint : outlinePaint);

      final TextSpan span = TextSpan(
        text: '${friendlyClassName(detection.className)} ${(detection.confidence * 100).toStringAsFixed(1)}%',
        style: const TextStyle(
          color: AppColors.onPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      );
      final TextPainter textPainter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: size.width * 0.8);

      final Rect labelRect = Rect.fromLTWH(
        rect.left,
        (rect.top - 24).clamp(0, size.height - 24),
        textPainter.width + 12,
        22,
      );
      final RRect labelRRect = RRect.fromRectAndRadius(labelRect, const Radius.circular(8));
      final Paint labelPaint = Paint()
        ..color = isMissing ? AppColors.danger : AppColors.tertiary;
      canvas.drawRRect(labelRRect, labelPaint);
      textPainter.paint(canvas, Offset(labelRect.left + 6, labelRect.top + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _DetectionOverlayPainter oldDelegate) {
    return oldDelegate.detections != detections;
  }
}
