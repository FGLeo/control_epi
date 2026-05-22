import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../services/history_service.dart';
import '../services/yolo_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const String routeName = '/settings';

  @override
  Widget build(BuildContext context) {
    final HistoryService historyService = HistoryService.instance;
    final YoloService yoloService = YoloService.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Configuracion')),
      body: ValueListenableBuilder<AppSettings>(
        valueListenable: historyService.settingsNotifier,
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
                    Text(settings.confidenceThreshold.toStringAsFixed(2)),
                    Slider(
                      value: settings.confidenceThreshold,
                      min: 0.1,
                      max: 0.95,
                      divisions: 17,
                      onChanged: (double value) => historyService.updateConfidenceThreshold(value),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile.adaptive(
                value: settings.saveHistory,
                onChanged: (bool value) => historyService.updateSaveHistory(value),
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
                valueListenable: yoloService.modelStatusNotifier,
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
                          onPressed: yoloService.refreshModelState,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Revalidar modelo'),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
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
                    Text('Clases esperadas del modelo', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: settings.expectedClasses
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
              ),
            ],
          );
        },
      ),
    );
  }
}
