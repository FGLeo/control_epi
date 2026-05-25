import 'dart:ui';

import 'epi_status.dart';

enum ZonaCorporal {
  superior,
  media,
  inferior,
  completa,
}

enum EstadoRevisionEpi {
  cumple,
  incumple,
  ambiguo,
  sinEvidencia,
}

extension EstadoRevisionEpiX on EstadoRevisionEpi {
  String get label {
    switch (this) {
      case EstadoRevisionEpi.cumple:
        return 'Cumple';
      case EstadoRevisionEpi.incumple:
        return 'Incumple';
      case EstadoRevisionEpi.ambiguo:
        return 'Ambiguo';
      case EstadoRevisionEpi.sinEvidencia:
        return 'Sin evidencia';
    }
  }
}

class ZonasCorporalesPersona {
  const ZonasCorporalesPersona({
    required this.completa,
    required this.superior,
    required this.media,
    required this.inferior,
  });

  final Rect completa;
  final Rect superior;
  final Rect media;
  final Rect inferior;

  Rect deZona(ZonaCorporal zonaCorporal) {
    switch (zonaCorporal) {
      case ZonaCorporal.superior:
        return superior;
      case ZonaCorporal.media:
        return media;
      case ZonaCorporal.inferior:
        return inferior;
      case ZonaCorporal.completa:
        return completa;
    }
  }
}

class DeteccionAsociada {
  const DeteccionAsociada({
    required this.className,
    required this.confidence,
    required this.normalizedBox,
    required this.zonaCorporal,
    required this.esEvidenciaNegativa,
  });

  final String className;
  final double confidence;
  final Rect normalizedBox;
  final ZonaCorporal zonaCorporal;
  final bool esEvidenciaNegativa;
}

class EvaluacionElementoEpi {
  const EvaluacionElementoEpi({
    required this.etiqueta,
    required this.zonaCorporal,
    required this.estado,
    required this.confianzaPositivaMaxima,
    required this.confianzaNegativaMaxima,
    required this.totalDeteccionesPositivas,
    required this.totalDeteccionesNegativas,
  });

  final String etiqueta;
  final ZonaCorporal zonaCorporal;
  final EstadoRevisionEpi estado;
  final double? confianzaPositivaMaxima;
  final double? confianzaNegativaMaxima;
  final int totalDeteccionesPositivas;
  final int totalDeteccionesNegativas;
}

class EstadoPersonaEpi {
  const EstadoPersonaEpi({
    required this.indicePersona,
    required this.personBox,
    required this.zonasCorporales,
    required this.detectedItems,
    required this.missingItems,
    required this.ambiguousItems,
    required this.insufficientEvidenceItems,
    required this.alertMessage,
    required this.status,
    required this.evaluaciones,
    required this.deteccionesAsociadas,
  });

  final int indicePersona;
  final Rect personBox;
  final ZonasCorporalesPersona zonasCorporales;
  final List<String> detectedItems;
  final List<String> missingItems;
  final List<String> ambiguousItems;
  final List<String> insufficientEvidenceItems;
  final String alertMessage;
  final EpiStatus status;
  final List<EvaluacionElementoEpi> evaluaciones;
  final List<DeteccionAsociada> deteccionesAsociadas;

  bool get tieneAlerta => status == EpiStatus.alerta;
  bool get esAmbiguo => status == EpiStatus.ambiguo;

  EstadoPersonaEpi copyWith({
    List<String>? detectedItems,
    List<String>? missingItems,
    List<String>? ambiguousItems,
    List<String>? insufficientEvidenceItems,
    String? alertMessage,
    EpiStatus? status,
    List<EvaluacionElementoEpi>? evaluaciones,
  }) {
    return EstadoPersonaEpi(
      indicePersona: indicePersona,
      personBox: personBox,
      zonasCorporales: zonasCorporales,
      detectedItems: detectedItems ?? this.detectedItems,
      missingItems: missingItems ?? this.missingItems,
      ambiguousItems: ambiguousItems ?? this.ambiguousItems,
      insufficientEvidenceItems: insufficientEvidenceItems ?? this.insufficientEvidenceItems,
      alertMessage: alertMessage ?? this.alertMessage,
      status: status ?? this.status,
      evaluaciones: evaluaciones ?? this.evaluaciones,
      deteccionesAsociadas: deteccionesAsociadas,
    );
  }
}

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
    required this.ambiguousItems,
    required this.insufficientEvidenceItems,
    required this.alertMessage,
    required this.status,
    required this.timestamp,
    required this.detections,
    required this.confidenceThreshold,
    this.personStates = const <EstadoPersonaEpi>[],
  });

  factory DetectionResult.empty({required double confidenceThreshold}) {
    return DetectionResult(
      personCount: 0,
      detectedItems: const <String>[],
      missingItems: const <String>[],
      ambiguousItems: const <String>[],
      insufficientEvidenceItems: const <String>[],
      alertMessage: 'Sin datos de deteccion',
      status: EpiStatus.modeloPendiente,
      timestamp: DateTime.now(),
      detections: const <DetectionSnapshot>[],
      confidenceThreshold: confidenceThreshold,
      personStates: const <EstadoPersonaEpi>[],
    );
  }

  final int personCount;
  final List<String> detectedItems;
  final List<String> missingItems;
  final List<String> ambiguousItems;
  final List<String> insufficientEvidenceItems;
  final String alertMessage;
  final EpiStatus status;
  final DateTime timestamp;
  final List<DetectionSnapshot> detections;
  final double confidenceThreshold;
  final List<EstadoPersonaEpi> personStates;

  bool get isComplete => status == EpiStatus.correcto;
  bool get hasAlerts => status == EpiStatus.alerta;

  String get summary {
    if (status == EpiStatus.alerta) {
      final List<String> pendientes = <String>[
        ...missingItems,
        ...insufficientEvidenceItems,
      ];
      return pendientes.join(', ');
    }
    if (status == EpiStatus.ambiguo) {
      return ambiguousItems.join(', ');
    }
    return alertMessage;
  }

  DetectionResult copyWith({
    int? personCount,
    List<String>? detectedItems,
    List<String>? missingItems,
    List<String>? ambiguousItems,
    List<String>? insufficientEvidenceItems,
    String? alertMessage,
    EpiStatus? status,
    DateTime? timestamp,
    List<DetectionSnapshot>? detections,
    double? confidenceThreshold,
    List<EstadoPersonaEpi>? personStates,
  }) {
    return DetectionResult(
      personCount: personCount ?? this.personCount,
      detectedItems: detectedItems ?? this.detectedItems,
      missingItems: missingItems ?? this.missingItems,
      ambiguousItems: ambiguousItems ?? this.ambiguousItems,
      insufficientEvidenceItems: insufficientEvidenceItems ?? this.insufficientEvidenceItems,
      alertMessage: alertMessage ?? this.alertMessage,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      detections: detections ?? this.detections,
      confidenceThreshold: confidenceThreshold ?? this.confidenceThreshold,
      personStates: personStates ?? this.personStates,
    );
  }
}
