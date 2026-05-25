import 'dart:typed_data';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import '../models/epi_status.dart';
import '../models/video_analysis_result.dart';
import 'epi_validation_service.dart';
import 'history_service.dart';
import 'yolo_service.dart';

class VideoAnalysisService {
  VideoAnalysisService._();

  static final VideoAnalysisService instance = VideoAnalysisService._();

  final YoloService _yoloService = YoloService.instance;
  final EpiValidationService _validationService = EpiValidationService.instance;
  final HistoryService _historyService = HistoryService.instance;

  Future<VideoAnalysisResult> analyzeVideo({
    required XFile videoFile,
    required Duration duration,
    required double confidenceThreshold,
  }) async {
    if (duration.inMilliseconds <= 0) {
      return const VideoAnalysisResult(
        totalAlerts: 0,
        missingElements: <String>[],
        alertMoments: <String>[],
        status: EpiStatus.modeloPendiente,
        summary: 'No se pudo obtener la duracion del video.',
        usedLocalFrames: false,
        usedBackend: false,
        note: 'Inicializa correctamente el reproductor antes de analizar.',
      );
    }

    final Set<String> missing = <String>{};
    final List<String> moments = <String>[];
    int totalAlerts = 0;

    try {
      final List<int> checkpoints = _buildSamplingPoints(duration);

      for (final int timeMs in checkpoints) {
        final Uint8List? bytes = await VideoThumbnail.thumbnailData(
          video: videoFile.path,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 640,
          quality: 75,
          timeMs: timeMs,
        );

        if (bytes == null || bytes.isEmpty) {
          continue;
        }

        final results = await _yoloService.predictImage(
          bytes,
          confidenceThreshold: confidenceThreshold,
        );
        final detection = _validationService.validate(
          results,
          confidenceThreshold,
          classThresholds: _historyService.settingsNotifier.value.classThresholds,
        );

        if (detection.status == EpiStatus.alerta) {
          totalAlerts += 1;
          missing.addAll(detection.missingItems);
          missing.addAll(detection.insufficientEvidenceItems);
          moments.add(_formatTime(Duration(milliseconds: timeMs)));
        }
      }

      if (totalAlerts == 0) {
        return const VideoAnalysisResult(
          totalAlerts: 0,
          missingElements: <String>[],
          alertMoments: <String>[],
          status: EpiStatus.correcto,
          summary: 'Aprobado',
          usedLocalFrames: true,
          usedBackend: false,
          note: 'Analisis local realizado sobre frames muestreados.',
        );
      }

      return VideoAnalysisResult(
        totalAlerts: totalAlerts,
        missingElements: missing.toList()..sort(),
        alertMoments: moments,
        status: EpiStatus.alerta,
        summary: 'EPI incompleto',
        usedLocalFrames: true,
        usedBackend: false,
        note: 'Analisis local realizado sobre frames muestreados.',
      );
    } catch (_) {
      return const VideoAnalysisResult(
        totalAlerts: 0,
        missingElements: <String>[],
        alertMoments: <String>[],
        status: EpiStatus.modeloPendiente,
        summary: 'Analisis local no disponible.',
        usedLocalFrames: false,
        usedBackend: false,
        note: 'El servicio ya esta preparado para enviar el video a una API FastAPI.',
      );
    }
  }

  Future<Map<String, dynamic>> sendToFastApi({
    required XFile videoFile,
    required Uri endpoint,
    double confidenceThreshold = 0.35,
  }) async {
    final http.MultipartRequest request = http.MultipartRequest('POST', endpoint)
      ..fields['confidence_threshold'] = confidenceThreshold.toStringAsFixed(2)
      ..files.add(await http.MultipartFile.fromPath('file', videoFile.path));

    final http.StreamedResponse response = await request.send();
    final String body = await response.stream.bytesToString();
    final dynamic decoded = body.isEmpty ? <String, dynamic>{} : jsonDecode(body);

    return <String, dynamic>{
      'statusCode': response.statusCode,
      'data': decoded,
    };
  }

  List<int> _buildSamplingPoints(Duration duration) {
    const int totalSamples = 6;
    final int totalMs = duration.inMilliseconds;
    final List<int> points = <int>[];

    for (int index = 1; index <= totalSamples; index++) {
      final double ratio = index / (totalSamples + 1);
      points.add((totalMs * ratio).round());
    }

    return points;
  }

  String _formatTime(Duration duration) {
    final String minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final String seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
