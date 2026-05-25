import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../core/constants/class_names.dart';
import '../models/detection_result.dart';

class DetectionOverlay extends StatelessWidget {
  const DetectionOverlay({
    super.key,
    required this.detections,
    this.personStates = const <EstadoPersonaEpi>[],
  });

  final List<DetectionSnapshot> detections;
  final List<EstadoPersonaEpi> personStates;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _DetectionOverlayPainter(
          detections: detections,
          personStates: personStates,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _DetectionOverlayPainter extends CustomPainter {
  _DetectionOverlayPainter({
    required this.detections,
    required this.personStates,
  });

  final List<DetectionSnapshot> detections;
  final List<EstadoPersonaEpi> personStates;

  @override
  void paint(Canvas canvas, Size size) {
    _drawPersons(canvas, size);

    for (final DetectionSnapshot detection in detections) {
      final String normalized = normalizeClassName(detection.className);
      if (personAliases.contains(normalized)) {
        continue;
      }

      final bool isMissing = normalizeClassName(detection.className).startsWith('sin_') ||
          normalizeClassName(detection.className).startsWith('no_');
      final Rect rect = Rect.fromLTWH(
        detection.normalizedBox.left * size.width,
        detection.normalizedBox.top * size.height,
        detection.normalizedBox.width * size.width,
        detection.normalizedBox.height * size.height,
      );

      final Color accent = _colorForDetection(normalized, isMissing);
      final Paint outlinePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = accent;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        outlinePaint,
      );

      final TextSpan span = TextSpan(
        text: friendlyClassName(detection.className),
        style: const TextStyle(
          color: AppColors.onPrimary,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      );
      final TextPainter textPainter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: size.width * 0.8);

      final Rect labelRect = Rect.fromLTWH(rect.left, (rect.top - 22).clamp(0, size.height - 22), textPainter.width + 12, 20);
      final RRect labelRRect = RRect.fromRectAndRadius(labelRect, const Radius.circular(8));
      final Paint labelPaint = Paint()..color = accent;
      canvas.drawRRect(labelRRect, labelPaint);
      textPainter.paint(canvas, Offset(labelRect.left + 6, labelRect.top + 3));
    }
  }

  void _drawPersons(Canvas canvas, Size size) {
    for (final EstadoPersonaEpi personState in personStates) {
      final Rect completa = _scaleRect(personState.zonasCorporales.completa, size);
      final Color accent = personState.tieneAlerta
          ? AppColors.danger
          : personState.esAmbiguo
          ? AppColors.tertiary
          : AppColors.success;
      final Paint borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = accent;

      canvas.drawRRect(
        RRect.fromRectAndRadius(completa, const Radius.circular(12)),
        borderPaint,
      );

      final TextPainter tituloPainter = TextPainter(
        text: TextSpan(
          text: 'Persona ${personState.indicePersona}',
          style: const TextStyle(
            color: AppColors.onPrimary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: size.width * 0.45);

      final Rect labelRect = Rect.fromLTWH(
        completa.left,
        (completa.top + 4).clamp(0, size.height - 22),
        tituloPainter.width + 12,
        20,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(labelRect, const Radius.circular(8)),
        Paint()..color = accent.withValues(alpha: 0.92),
      );
      tituloPainter.paint(canvas, Offset(labelRect.left + 6, labelRect.top + 3));

      final String resumen = _summaryForPerson(personState);
      if (resumen.isNotEmpty) {
        final TextPainter resumenPainter = TextPainter(
          text: TextSpan(
            text: resumen,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '...',
        )..layout(maxWidth: completa.width - 12);

        final Rect resumenRect = Rect.fromLTWH(
          completa.left + 4,
          (completa.bottom - 24).clamp(0, size.height - 20),
          resumenPainter.width + 12,
          20,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(resumenRect, const Radius.circular(8)),
          Paint()..color = AppColors.neutral.withValues(alpha: 0.70),
        );
        resumenPainter.paint(canvas, Offset(resumenRect.left + 6, resumenRect.top + 3));
      }
    }
  }

  Color _colorForDetection(String normalized, bool isMissing) {
    if (isMissing) {
      return AppColors.danger;
    }
    if (helmetAliases.contains(normalized)) {
      return AppColors.tertiary;
    }
    if (vestAliases.contains(normalized)) {
      return AppColors.success;
    }
    if (bootsAliases.contains(normalized)) {
      return AppColors.secondary;
    }
    return AppColors.primary;
  }

  String _summaryForPerson(EstadoPersonaEpi personState) {
    if (personState.missingItems.isNotEmpty) {
      return personState.missingItems.first;
    }
    if (personState.ambiguousItems.isNotEmpty) {
      return 'Revisando ${personState.ambiguousItems.first.toLowerCase()}';
    }
    if (personState.detectedItems.isNotEmpty) {
      return personState.detectedItems.join(' · ');
    }
    if (personState.insufficientEvidenceItems.isNotEmpty) {
      return 'Sin evidencia';
    }
    return '';
  }

  Rect _scaleRect(Rect rect, Size size) {
    return Rect.fromLTWH(
      rect.left * size.width,
      rect.top * size.height,
      rect.width * size.width,
      rect.height * size.height,
    );
  }

  @override
  bool shouldRepaint(covariant _DetectionOverlayPainter oldDelegate) {
    return oldDelegate.detections != detections || oldDelegate.personStates != personStates;
  }
}
