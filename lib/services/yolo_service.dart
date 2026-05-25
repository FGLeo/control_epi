import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import '../core/constants/class_names.dart';
import '../models/detection_result.dart';

class YoloService {
  YoloService._();

  static final YoloService instance = YoloService._();

  static const String modelPath = 'assets/models/ppt.tflite';

  final ValueNotifier<String> modelStatusNotifier = ValueNotifier<String>('Modelo pendiente');
  final ValueNotifier<bool> modelReadyNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<DetectionResult?> latestDetectionNotifier = ValueNotifier<DetectionResult?>(null);
  final ValueNotifier<List<String>> expectedClassesNotifier =
      ValueNotifier<List<String>>(fallbackExpectedClassNames);

  YOLO? _predictor;

  List<String> get expectedClasses => expectedClassesNotifier.value;

  Future<void> refreshModelState() async {
    expectedClassesNotifier.value = await loadExpectedClassNames();

    try {
      final ByteData data = await rootBundle.load(modelPath);
      if (data.lengthInBytes <= 32) {
        modelStatusNotifier.value = 'Modelo pendiente: verifica que $modelPath sea un TFLite valido';
        modelReadyNotifier.value = false;
        return;
      }

      final Map<String, dynamic> info = await YOLO.inspectModel(modelPath);
      final Object? task = info['task'];
      modelStatusNotifier.value =
          'Modelo cargado (${task ?? 'detect'}) · ${expectedClassesNotifier.value.length} clases';
      modelReadyNotifier.value = true;
    } catch (_) {
      modelStatusNotifier.value = 'Modelo pendiente: no se pudo cargar $modelPath';
      modelReadyNotifier.value = false;
    }
  }

  Future<YOLO> getPredictor({bool useGpu = false}) async {
    if (_predictor != null && _predictor!.isInitialized) {
      return _predictor!;
    }

    _predictor = YOLO(
      modelPath: modelPath,
      task: YOLOTask.detect,
      useGpu: useGpu,
    );

    await _predictor!.loadModel();
    return _predictor!;
  }

  Future<List<YOLOResult>> predictImage(
    Uint8List imageBytes, {
    required double confidenceThreshold,
    double iouThreshold = 0.7,
  }) async {
    final YOLO predictor = await getPredictor();
    final Map<String, dynamic> raw = await predictor.predict(
      imageBytes,
      confidenceThreshold: confidenceThreshold,
      iouThreshold: iouThreshold,
    );
    return parsePredictResponse(raw);
  }

  List<YOLOResult> parsePredictResponse(Map<String, dynamic> raw) {
    final dynamic topLevelResults = raw['results'];
    if (topLevelResults is List) {
      return topLevelResults
          .whereType<Map>()
          .map((Map item) => YOLOResult.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    }

    final dynamic images = raw['images'];
    if (images is List && images.isNotEmpty) {
      final dynamic first = images.first;
      if (first is Map && first['results'] is List) {
        return (first['results'] as List)
            .whereType<Map>()
            .map((Map item) => YOLOResult.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }
    }

    final dynamic detections = raw['detections'];
    if (detections is List) {
      return detections
          .whereType<Map>()
          .map((Map item) => YOLOResult.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    }

    return <YOLOResult>[];
  }

  void updateLatestDetection(DetectionResult result) {
    latestDetectionNotifier.value = result;
  }

  Future<void> disposePredictor() async {
    await _predictor?.dispose();
    _predictor = null;
  }
}
