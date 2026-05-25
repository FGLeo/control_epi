import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ultralytics_yolo/ultralytics_yolo.dart';

import '../core/constants/app_colors.dart';
import '../core/constants/class_names.dart';
import '../models/detection_result.dart';
import '../models/history_item.dart';
import '../services/estabilizacion_epi_service.dart';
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
  final EstabilizacionEpiService _estabilizacionService = EstabilizacionEpiService.instance;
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
    _estabilizacionService.reiniciar();
    _controller.stop();
    super.dispose();
  }

  void _syncThresholdFromSettings() {
    final double nextThreshold =
        _historyService.normalizeConfidenceThreshold(_historyService.settingsNotifier.value.confidenceThreshold);

    if (mounted) {
      setState(() {
        _confidenceThreshold = nextThreshold;
      });
    }

    if (_controller.isInitialized) {
      final double detectorThreshold =
          _historyService.minimumRealtimeThreshold(settings: _historyService.settingsNotifier.value);
      unawaited(_controller.setConfidenceThreshold(detectorThreshold));
    }
  }

  Future<void> _handleResults(List<YOLOResult> results) async {
    if (_paused) {
      return;
    }

    final AppSettings settings = _historyService.settingsNotifier.value;
    final DetectionResult detectionBase = _validationService.validate(
      results,
      settings.confidenceThreshold,
      classThresholds: settings.classThresholds,
    );
    final DetectionResult detection = _estabilizacionService.estabilizar(detectionBase);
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
        missingItems: <String>[
          ...detection.missingItems,
          ...detection.insufficientEvidenceItems.map((String item) => 'Sin evidencia: $item'),
          ...detection.ambiguousItems.map((String item) => 'Conflicto: $item'),
        ],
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
      _estabilizacionService.reiniciar();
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
    await _historyService.updateConfidenceThreshold(normalizedValue);
    final double detectorThreshold =
        _historyService.minimumRealtimeThreshold(settings: _historyService.settingsNotifier.value);
    if (_controller.isInitialized) {
      await _controller.setConfidenceThreshold(detectorThreshold);
    }
  }

  Future<void> _updateClassThreshold(String classKey, double value) async {
    await _historyService.updateClassThreshold(classKey, value);
    final double detectorThreshold =
        _historyService.minimumRealtimeThreshold(settings: _historyService.settingsNotifier.value);
    if (_controller.isInitialized) {
      await _controller.setConfidenceThreshold(detectorThreshold);
    }
  }

  Future<void> _openThresholdSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext context) {
        return _ThresholdSheet(
          historyService: _historyService,
          onBaseThresholdChanged: _updateThreshold,
          onClassThresholdChanged: _updateClassThreshold,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final List<EstadoPersonaEpi> personStates = _currentDetection?.personStates ?? const <EstadoPersonaEpi>[];
    final AppSettings settings = _historyService.settingsNotifier.value;
    final double detectorInputThreshold = _historyService.minimumRealtimeThreshold(settings: settings);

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
                            confidenceThreshold: detectorInputThreshold,
                            iouThreshold: 0.7,
                            showOverlays: false,
                            lensFacing: LensFacing.back,
                            onResult: _handleResults,
                          ),
                          DetectionOverlay(
                            detections: _currentDetection?.detections ?? const <DetectionSnapshot>[],
                            personStates: personStates,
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
                            top: 12,
                            left: 16,
                            right: 16,
                            child: AlertBanner(
                              status: _currentDetection?.status,
                              message: _currentDetection?.alertMessage ?? 'Esperando detecciones...',
                              detectedItems: _currentDetection?.detectedItems ?? const <String>[],
                              missingItems: _currentDetection?.missingItems ?? const <String>[],
                              ambiguousItems: _currentDetection?.ambiguousItems ?? const <String>[],
                              insufficientEvidenceItems:
                                  _currentDetection?.insufficientEvidenceItems ?? const <String>[],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  padding: const EdgeInsets.all(16),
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
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Umbral base ${_confidenceThreshold.toStringAsFixed(2)}',
                                  style: textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Entrada del detector ${detectorInputThreshold.toStringAsFixed(2)}',
                                  style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton.icon(
                            onPressed: _openThresholdSheet,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.tune_rounded),
                            label: const Text('Ajustar EPI'),
                          ),
                          const SizedBox(width: 8),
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
                      if (personStates.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          personStates
                              .map((EstadoPersonaEpi item) => item.alertMessage.replaceFirst('Persona ${item.indicePersona}: ', 'P${item.indicePersona}: '))
                              .join('  |  '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                        ),
                        const SizedBox(height: 10),
                      ],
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

class _ThresholdSheet extends StatelessWidget {
  const _ThresholdSheet({
    required this.historyService,
    required this.onBaseThresholdChanged,
    required this.onClassThresholdChanged,
  });

  final HistoryService historyService;
  final Future<void> Function(double value) onBaseThresholdChanged;
  final Future<void> Function(String classKey, double value) onClassThresholdChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: historyService.settingsNotifier,
      builder: (BuildContext context, AppSettings settings, _) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.outline,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Calibracion de deteccion', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    'Baja el umbral en clases que se pierden mucho y subelo en clases con muchos falsos positivos.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                  ),
                  const SizedBox(height: 18),
                  _ThresholdSliderTile(
                    title: 'Umbral base',
                    value: settings.confidenceThreshold,
                    accent: AppColors.primary,
                    onChanged: onBaseThresholdChanged,
                  ),
                  const SizedBox(height: 12),
                  ...configurableClassThresholdKeys.map(
                    (String classKey) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ThresholdSliderTile(
                        title: friendlyThresholdName(classKey),
                        value: historyService.thresholdForClass(classKey, settings: settings),
                        accent: classKey.startsWith('no_') ? AppColors.danger : AppColors.tertiary,
                        onChanged: (double value) => onClassThresholdChanged(classKey, value),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ThresholdSliderTile extends StatefulWidget {
  const _ThresholdSliderTile({
    required this.title,
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  final String title;
  final double value;
  final Color accent;
  final Future<void> Function(double value) onChanged;

  @override
  State<_ThresholdSliderTile> createState() => _ThresholdSliderTileState();
}

class _ThresholdSliderTileState extends State<_ThresholdSliderTile> {
  late double _draftValue;

  @override
  void initState() {
    super.initState();
    _draftValue = widget.value;
  }

  @override
  void didUpdateWidget(covariant _ThresholdSliderTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value - widget.value).abs() > 0.001) {
      _draftValue = widget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: AppColors.neutral.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(widget.title, style: Theme.of(context).textTheme.titleSmall)),
              Text(_draftValue.toStringAsFixed(2), style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: widget.accent,
              thumbColor: widget.accent,
              overlayColor: widget.accent.withValues(alpha: 0.14),
            ),
            child: Slider(
              value: _draftValue,
              min: 0.1,
              max: 0.95,
              divisions: 17,
              label: _draftValue.toStringAsFixed(2),
              onChanged: (double value) {
                setState(() {
                  _draftValue = value;
                });
              },
              onChangeEnd: widget.onChanged,
            ),
          ),
        ],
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
