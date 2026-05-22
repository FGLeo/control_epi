import 'dart:ui';

import 'epi_status.dart';

class DetectionSnapshot {
  const DetectionSnapshot({
    required this.className,
    required this.confidence,
    required this.normalizedBox,
  });

  final String className;
  final double confidence;
  final Rect normalizedBox;
}

class DetectionResult {
  const DetectionResult({
    required this.personCount,
    required this.detectedItems,
    required this.missingItems,
    required this.alertMessage,
    required this.status,
    required this.timestamp,
    required this.detections,
    required this.confidenceThreshold,
  });

  factory DetectionResult.empty({required double confidenceThreshold}) {
    return DetectionResult(
      personCount: 0,
      detectedItems: const <String>[],
      missingItems: const <String>[],
      alertMessage: 'Sin datos de deteccion',
      status: EpiStatus.modeloPendiente,
      timestamp: DateTime.now(),
      detections: const <DetectionSnapshot>[],
      confidenceThreshold: confidenceThreshold,
    );
  }

  final int personCount;
  final List<String> detectedItems;
  final List<String> missingItems;
  final String alertMessage;
  final EpiStatus status;
  final DateTime timestamp;
  final List<DetectionSnapshot> detections;
  final double confidenceThreshold;

  bool get isComplete => status == EpiStatus.correcto;
  bool get hasAlerts => status == EpiStatus.alerta;

  String get summary {
    if (status == EpiStatus.alerta) {
      return missingItems.join(', ');
    }
    return alertMessage;
  }
}
