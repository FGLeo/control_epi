import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/constants/app_colors.dart';
import '../models/history_item.dart';

class HistoryCard extends StatelessWidget {
  const HistoryCard({super.key, required this.item});

  final HistoryItem item;

  @override
  Widget build(BuildContext context) {
    final DateFormat format = DateFormat('dd/MM/yyyy HH:mm');
    final bool isAlert = item.status.name == 'alerta';

    return Container(
      padding: const EdgeInsets.all(18),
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
                  item.analysisType == 'camara' ? 'Analisis por camara' : 'Analisis por video',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: (isAlert ? AppColors.danger : AppColors.success).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  isAlert ? 'Alerta' : 'Correcto',
                  style: TextStyle(color: isAlert ? AppColors.danger : AppColors.success),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(format.format(item.timestamp), style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 12),
          Text(item.message),
          const SizedBox(height: 12),
          Text(
            'Elementos detectados: ${item.detectedItems.isEmpty ? 'No disponible' : item.detectedItems.join(', ')}',
          ),
          const SizedBox(height: 6),
          Text(
            'Elementos faltantes: ${item.missingItems.isEmpty ? 'Ninguno' : item.missingItems.join(', ')}',
          ),
        ],
      ),
    );
  }
}
