import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../models/history_item.dart';
import '../services/history_service.dart';
import '../widgets/history_card.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  static const String routeName = '/history';

  @override
  Widget build(BuildContext context) {
    final HistoryService historyService = HistoryService.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial'),
        actions: <Widget>[
          IconButton(
            onPressed: historyService.historyNotifier.value.isEmpty
                ? null
                : () => historyService.clearHistory(),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: ValueListenableBuilder<List<HistoryItem>>(
        valueListenable: historyService.historyNotifier,
        builder: (BuildContext context, List<HistoryItem> items, _) {
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Aun no hay registros guardados. Las detecciones de camara o video apareceran aqui.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemBuilder: (BuildContext context, int index) => HistoryCard(item: items[index]),
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemCount: items.length,
          );
        },
      ),
    );
  }
}
