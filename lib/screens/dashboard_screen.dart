import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/constants/app_colors.dart';
import '../models/detection_result.dart';
import '../services/history_service.dart';
import '../services/yolo_service.dart';
import '../widgets/status_card.dart';
import 'history_screen.dart';
import 'realtime_camera_screen.dart';
import 'settings_screen.dart';
import 'video_analysis_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static const String routeName = '/dashboard';

  @override
  Widget build(BuildContext context) {
    final HistoryService historyService = HistoryService.instance;
    final YoloService yoloService = YoloService.instance;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('EPI Control'),
        actions: <Widget>[
          IconButton(
            onPressed: () => Navigator.of(context).pushNamed(HistoryScreen.routeName),
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pushNamed(SettingsScreen.routeName),
            icon: const Icon(Icons.settings_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Text('Monitoreo EPI', style: textTheme.headlineLarge),
            const SizedBox(height: 8),
            Text(
              'Supervisa casco, chaleco reflectante y botas de seguridad con un flujo listo para Android.',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(context).pushNamed(RealtimeCameraScreen.routeName),
              icon: const Icon(Icons.videocam_rounded),
              label: const Text('Iniciar camara en tiempo real'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pushNamed(VideoAnalysisScreen.routeName),
              icon: const Icon(Icons.video_library_rounded),
              label: const Text('Analizar video'),
            ),
            const SizedBox(height: 24),
            ValueListenableBuilder<DetectionResult?>(
              valueListenable: yoloService.latestDetectionNotifier,
              builder: (BuildContext context, DetectionResult? latest, _) {
                return ValueListenableBuilder<List>(
                  valueListenable: historyService.historyNotifier,
                  builder: (BuildContext context, List history, _) {
                    final DateFormat format = DateFormat('dd/MM/yyyy HH:mm');
                    final String lastDetection = latest != null
                        ? format.format(latest.timestamp)
                        : historyService.lastItem != null
                            ? format.format(historyService.lastItem!.timestamp)
                            : 'Sin registros';

                    return ValueListenableBuilder<String>(
                      valueListenable: yoloService.modelStatusNotifier,
                      builder: (BuildContext context, String modelStatus, _) {
                        return LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints constraints) {
                            final bool compact = constraints.maxWidth < 700;
                            final List<Widget> cards = <Widget>[
                              StatusCard(
                                title: 'Personas detectadas',
                                value: '${latest?.personCount ?? 0}',
                                subtitle: 'Ultima lectura en vivo',
                                icon: Icons.groups_rounded,
                              ),
                              StatusCard(
                                title: 'Alertas generadas',
                                value: '${historyService.totalAlerts}',
                                subtitle: 'Historial guardado',
                                icon: Icons.warning_amber_rounded,
                                accentColor: AppColors.danger,
                              ),
                              StatusCard(
                                title: 'Ultima deteccion',
                                value: lastDetection,
                                subtitle: 'Fecha y hora',
                                icon: Icons.schedule_rounded,
                              ),
                              StatusCard(
                                title: 'Estado del modelo',
                                value: modelStatus,
                                subtitle: YoloService.modelPath,
                                icon: Icons.memory_rounded,
                                accentColor: yoloService.modelReadyNotifier.value
                                    ? AppColors.success
                                    : AppColors.tertiary,
                              ),
                            ];

                            if (compact) {
                              return Column(
                                children: cards
                                    .map((Widget card) => Padding(
                                          padding: const EdgeInsets.only(bottom: 12),
                                          child: card,
                                        ))
                                    .toList(),
                              );
                            }

                            return Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: cards
                                  .map(
                                    (Widget card) => SizedBox(
                                      width: (constraints.maxWidth - 12) / 2,
                                      child: card,
                                    ),
                                  )
                                  .toList(),
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 20),
            ValueListenableBuilder<List<String>>(
              valueListenable: yoloService.expectedClassesNotifier,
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
                      Text('Clases esperadas', style: textTheme.titleMedium),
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
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pushNamed(HistoryScreen.routeName),
                icon: const Icon(Icons.history_rounded),
                label: const Text('Historial'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pushNamed(SettingsScreen.routeName),
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Configuracion'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
