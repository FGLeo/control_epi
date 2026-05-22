import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../models/epi_status.dart';

class AlertBanner extends StatelessWidget {
  const AlertBanner({
    super.key,
    required this.message,
    required this.detectedItems,
    required this.missingItems,
    this.status,
  });

  final String message;
  final List<String> detectedItems;
  final List<String> missingItems;
  final EpiStatus? status;

  @override
  Widget build(BuildContext context) {
    final bool isAlert = status == EpiStatus.alerta;
    final Color accent = isAlert ? AppColors.danger : AppColors.success;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isAlert ? Icons.warning_rounded : Icons.verified_rounded,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (detectedItems.isNotEmpty || missingItems.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ...detectedItems.map(
                  (String item) => Chip(
                    label: Text(item),
                    backgroundColor: AppColors.success.withValues(alpha: 0.18),
                    side: const BorderSide(color: AppColors.success),
                  ),
                ),
                ...missingItems.map(
                  (String item) => Chip(
                    label: Text('Falta $item'),
                    backgroundColor: AppColors.danger.withValues(alpha: 0.18),
                    side: const BorderSide(color: AppColors.danger),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
