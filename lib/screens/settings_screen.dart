import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../services/history_service.dart';
import '../services/yolo_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static const String routeName = '/settings';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final HistoryService _historyService = HistoryService.instance;
  final YoloService _yoloService = YoloService.instance;
  double? _draftThreshold;

  @override
  void initState() {
    super.initState();
    _draftThreshold = _historyService.settingsNotifier.value.confidenceThreshold;
    _historyService.settingsNotifier.addListener(_syncThresholdFromSettings);
  }

  @override
  void dispose() {
    _historyService.settingsNotifier.removeListener(_syncThresholdFromSettings);
    super.dispose();
  }

  void _syncThresholdFromSettings() {
    final double value = _historyService.settingsNotifier.value.confidenceThreshold;
    if (_draftThreshold != value && mounted) {
      setState(() {
        _draftThreshold = value;
      });
    }
  }

  void _previewThreshold(double value) {
    setState(() {
      _draftThreshold = _historyService.normalizeConfidenceThreshold(value);
    });
  }

  Future<void> _commitThreshold(double value) async {
    final double normalizedValue = _historyService.normalizeConfidenceThreshold(value);
    setState(() {
      _draftThreshold = normalizedValue;
    });
    await _historyService.updateConfidenceThreshold(normalizedValue);
  }

  @override
  Widget build(BuildContext context) {
    final double sliderValue =
        _draftThreshold ?? _historyService.settingsNotifier.value.confidenceThreshold;

    return Scaffold(
      appBar: AppBar(title: const Text('Configuracion')),
      body: ValueListenableBuilder<AppSettings>(
        valueListenable: _historyService.settingsNotifier,
        builder: (BuildContext context, AppSettings settings, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Confidence threshold', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(sliderValue.toStringAsFixed(2)),
                    Slider(
                      value: sliderValue,
                      min: 0.1,
                      max: 0.95,
                      divisions: 17,
                      label: sliderValue.toStringAsFixed(2),
                      onChanged: _previewThreshold,
                      onChangeEnd: _commitThreshold,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile.adaptive(
                value: settings.saveHistory,
                onChanged: (bool value) => _historyService.updateSaveHistory(value),
                title: const Text('Guardar historial local'),
                subtitle: const Text('Activa o desactiva el registro de detecciones.'),
                tileColor: AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: const BorderSide(color: AppColors.outline),
                ),
              ),
              const SizedBox(height: 16),
              ValueListenableBuilder<String>(
                valueListenable: _yoloService.modelStatusNotifier,
                builder: (BuildContext context, String modelStatus, _) {
                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Modelo', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 12),
                        const Text('Ruta del modelo cargado'),
                        const SizedBox(height: 6),
                        SelectableText(settings.modelPath),
                        const SizedBox(height: 16),
                        Text('Estado actual: $modelStatus'),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await _yoloService.refreshModelState();
                            _historyService.updateExpectedClasses(_yoloService.expectedClasses);
                          },
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Revalidar modelo'),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              ValueListenableBuilder<List<String>>(
                valueListenable: _yoloService.expectedClassesNotifier,
                builder: (BuildContext context, List<String> expectedClasses, _) {
                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Clases esperadas del modelo', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: expectedClasses
                              .map(
                                (String item) => Chip(
                                  label: Text(item),
                                  backgroundColor: AppColors.neutral,
                                  side: const BorderSide(color: AppColors.outline),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
