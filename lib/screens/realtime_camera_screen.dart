import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import '../core/constants/app_colors.dart';
import '../models/detection_result.dart';
import '../models/history_item.dart';
import '../services/epi_validation_service.dart';
import '../services/history_service.dart';
import '../services/yolo_service.dart';
import '../widgets/alert_banner.dart';
import '../widgets/detection_overlay.dart';

class RealtimeCameraScreen extends StatefulWidget {
  const RealtimeCameraScreen({super.key});

  static const String routeName = '/camera';

  @override
  State<RealtimeCameraScreen> createState() => _RealtimeCameraScreenState();
}

class _RealtimeCameraScreenState extends State<RealtimeCameraScreen> {
  final YOLOViewController _controller = YOLOViewController();
  final YoloService _yoloService = YoloService.instance;
  final EpiValidationService _validationService = EpiValidationService.instance;
  final HistoryService _historyService = HistoryService.instance;

  DetectionResult? _currentDetection;
  bool _paused = false;
  double _confidenceThreshold = 0.35;
  DateTime? _lastSavedAt;
  String? _lastSavedMessage;

  @override
  void initState() {
    super.initState();
    _confidenceThreshold =
        _historyService.normalizeConfidenceThreshold(_historyService.settingsNotifier.value.confidenceThreshold);
    _historyService.settingsNotifier.addListener(_syncThresholdFromSettings);
    _yoloService.refreshModelState();
  }

  @override
  void dispose() {
    _historyService.settingsNotifier.removeListener(_syncThresholdFromSettings);
    _controller.stop();
    super.dispose();
  }

  void _syncThresholdFromSettings() {
    final double nextThreshold =
        _historyService.normalizeConfidenceThreshold(_historyService.settingsNotifier.value.confidenceThreshold);

    if ((nextThreshold - _confidenceThreshold).abs() < 0.001) {
      return;
    }

    if (mounted) {
      setState(() {
        _confidenceThreshold = nextThreshold;
      });
    }

    if (_controller.isInitialized) {
      unawaited(_controller.setConfidenceThreshold(nextThreshold));
    }
  }

  Future<void> _handleResults(List<YOLOResult> results) async {
    if (_paused) {
      return;
    }

    final DetectionResult detection = _validationService.validate(results, _confidenceThreshold);
    _yoloService.updateLatestDetection(detection);

    if (mounted) {
      setState(() {
        _currentDetection = detection;
      });
    }

    await _saveDetectionIfNeeded(detection);
  }

  Future<void> _saveDetectionIfNeeded(DetectionResult detection) async {
    if (detection.personCount == 0 || !_historyService.settingsNotifier.value.saveHistory) {
      return;
    }

    final DateTime now = DateTime.now();
    final bool shouldSaveByTime = _lastSavedAt == null || now.difference(_lastSavedAt!).inSeconds >= 8;
    final bool shouldSaveByMessage = _lastSavedMessage != detection.alertMessage;

    if (!shouldSaveByTime && !shouldSaveByMessage) {
      return;
    }

    _lastSavedAt = now;
    _lastSavedMessage = detection.alertMessage;

    await _historyService.addHistoryItem(
      HistoryItem(
        id: now.microsecondsSinceEpoch.toString(),
        timestamp: now,
        analysisType: 'camara',
        detectedItems: detection.detectedItems,
        missingItems: detection.missingItems,
        status: detection.status,
        message: detection.alertMessage,
      ),
    );
  }

  Future<void> _togglePause() async {
    if (_paused) {
      await _controller.restartCamera();
    } else {
      await _controller.stop();
    }

    setState(() {
      _paused = !_paused;
    });
  }

  Future<void> _switchCamera() async {
    await _controller.switchCamera();
  }

  void _previewThreshold(double value) {
    setState(() {
      _confidenceThreshold = _historyService.normalizeConfidenceThreshold(value);
    });
  }

  Future<void> _updateThreshold(double value) async {
    final double normalizedValue = _historyService.normalizeConfidenceThreshold(value);
    setState(() {
      _confidenceThreshold = normalizedValue;
    });
    if (_controller.isInitialized) {
      await _controller.setConfidenceThreshold(normalizedValue);
    }
    await _historyService.updateConfidenceThreshold(normalizedValue);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Camara en tiempo real'),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<bool>(
          valueListenable: _yoloService.modelReadyNotifier,
          builder: (BuildContext context, bool ready, _) {
            if (!ready) {
              return _ModelPendingView(status: _yoloService.modelStatusNotifier.value);
            }

            return Column(
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          YOLOView(
                            modelPath: YoloService.modelPath,
                            task: YOLOTask.detect,
                            controller: _controller,
                            cameraResolution: '1080p',
                            confidenceThreshold: _confidenceThreshold,
                            iouThreshold: 0.7,
                            showOverlays: false,
                            lensFacing: LensFacing.back,
                            onResult: _handleResults,
                          ),
                          DetectionOverlay(
                            detections: _currentDetection?.detections ?? const <DetectionSnapshot>[],
                          ),
                          if (_paused)
                            Container(
                              color: Colors.black54,
                              alignment: Alignment.center,
                              child: Text(
                                'Deteccion pausada',
                                style: textTheme.headlineLarge,
                              ),
                            ),
                          Positioned(
                            top: 16,
                            left: 16,
                            right: 16,
                            child: AlertBanner(
                              status: _currentDetection?.status,
                              message: _currentDetection?.alertMessage ?? 'Esperando detecciones...',
                              detectedItems: _currentDetection?.detectedItems ?? const <String>[],
                              missingItems: _currentDetection?.missingItems ?? const <String>[],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Confidence threshold: ${_confidenceThreshold.toStringAsFixed(2)}',
                              style: textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            _currentDetection == null
                                ? 'Sin lectura'
                                : DateFormat('HH:mm:ss').format(_currentDetection!.timestamp),
                            style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ),
                      Slider(
                        value: _confidenceThreshold,
                        min: 0.1,
                        max: 0.95,
                        divisions: 17,
                        label: _confidenceThreshold.toStringAsFixed(2),
                        onChanged: _previewThreshold,
                        onChangeEnd: _updateThreshold,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _togglePause,
                              icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                              label: Text(_paused ? 'Reanudar deteccion' : 'Pausar deteccion'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _switchCamera,
                              icon: const Icon(Icons.cameraswitch_rounded),
                              label: const Text('Cambiar camara'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ModelPendingView extends StatelessWidget {
  const _ModelPendingView({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.outline),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(Icons.model_training_rounded, size: 42, color: AppColors.tertiary),
              const SizedBox(height: 16),
              Text('Modelo no disponible', style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 8),
              Text(status),
              const SizedBox(height: 16),
              const Text('Coloca aqui tu modelo entrenado:'),
              const SizedBox(height: 6),
              const SelectableText(YoloService.modelPath),
              const SizedBox(height: 16),
              const Text(
                'Nota: si la deteccion no inicia, verifica que el archivo exista, que sea un TFLite valido y que corresponda a las clases definidas en assets/labels.txt.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
