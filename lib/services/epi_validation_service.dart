import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import '../core/constants/class_names.dart';
import '../models/detection_result.dart';
import '../models/epi_status.dart';

class EpiValidationService {
  EpiValidationService._();

  static final EpiValidationService instance = EpiValidationService._();

  DetectionResult validate(List<YOLOResult> results, double confidenceThreshold) {
    final List<YOLOResult> filtered = results
        .where((YOLOResult result) => result.confidence >= confidenceThreshold)
        .toList();

    final int personCount = filtered.where((YOLOResult result) {
      return personAliases.contains(normalizeClassName(result.className));
    }).length;

    final Set<String> detectedItems = <String>{};
    final Set<String> missingItems = <String>{};

    for (final YOLOResult result in filtered) {
      final String className = normalizeClassName(result.className);

      if (helmetAliases.contains(className)) {
        detectedItems.add('Casco');
      }
      if (vestAliases.contains(className)) {
        detectedItems.add('Chaleco reflectante');
      }
      if (bootsAliases.contains(className)) {
        detectedItems.add('Botas de seguridad');
      }
      if (missingHelmetAliases.contains(className)) {
        missingItems.add('Casco');
      }
      if (missingVestAliases.contains(className)) {
        missingItems.add('Chaleco reflectante');
      }
      if (missingBootsAliases.contains(className)) {
        missingItems.add('Botas de seguridad');
      }
    }

    if (personCount > 0 && missingItems.isEmpty) {
      if (!detectedItems.contains('Casco')) {
        missingItems.add('Casco');
      }
      if (!detectedItems.contains('Chaleco reflectante')) {
        missingItems.add('Chaleco reflectante');
      }
      if (!detectedItems.contains('Botas de seguridad')) {
        missingItems.add('Botas de seguridad');
      }
    }

    EpiStatus status;
    String message;

    if (personCount == 0) {
      status = EpiStatus.sinPersonas;
      message = 'Sin personas detectadas';
    } else if (missingItems.isEmpty) {
      status = EpiStatus.correcto;
      message = 'Equipo completo';
    } else if (missingItems.length > 1) {
      status = EpiStatus.alerta;
      message = 'EPI incompleto';
    } else {
      status = EpiStatus.alerta;
      final String item = missingItems.first;
      if (item == 'Casco') {
        message = 'Falta casco';
      } else if (item == 'Chaleco reflectante') {
        message = 'Falta chaleco';
      } else {
        message = 'Faltan botas';
      }
    }

    return DetectionResult(
      personCount: personCount,
      detectedItems: detectedItems.toList()..sort(),
      missingItems: missingItems.toList()..sort(),
      alertMessage: message,
      status: status,
      timestamp: DateTime.now(),
      detections: filtered
          .map(
            (YOLOResult result) => DetectionSnapshot(
              className: result.className,
              confidence: result.confidence,
              normalizedBox: result.normalizedBox,
            ),
          )
          .toList(),
      confidenceThreshold: confidenceThreshold,
    );
  }
}
