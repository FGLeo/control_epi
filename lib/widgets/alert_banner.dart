import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../models/epi_status.dart';

class AlertBanner extends StatelessWidget {
  const AlertBanner({
    super.key,
    required this.message,
    required this.detectedItems,
    required this.missingItems,
    this.ambiguousItems = const <String>[],
    this.insufficientEvidenceItems = const <String>[],
    this.status,
  });

  final String message;
  final List<String> detectedItems;
  final List<String> missingItems;
  final List<String> ambiguousItems;
  final List<String> insufficientEvidenceItems;
  final EpiStatus? status;

  @override
  Widget build(BuildContext context) {
    final bool isAlert = status == EpiStatus.alerta;
    final bool isAmbiguous = status == EpiStatus.ambiguo;
    final Color accent = isAlert
        ? AppColors.danger
        : isAmbiguous
        ? AppColors.tertiary
        : AppColors.success;

    final List<_BannerChipData> chips = <_BannerChipData>[
      ...detectedItems.take(2).map((String item) => _BannerChipData(item, AppColors.success)),
      ...missingItems.take(2).map((String item) => _BannerChipData('Falta $item', AppColors.danger)),
      ...ambiguousItems.take(1).map((String item) => _BannerChipData('Revisando $item', AppColors.tertiary)),
      ...insufficientEvidenceItems.take(1).map(
        (String item) => _BannerChipData('Sin evidencia $item', AppColors.secondary),
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isAlert
                    ? Icons.warning_rounded
                    : isAmbiguous
                    ? Icons.help_outline_rounded
                    : Icons.verified_rounded,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          if (chips.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: chips
                  .map(
                    (_BannerChipData item) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: item.color.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: item.color.withValues(alpha: 0.88)),
                      ),
                      child: Text(
                        item.label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _BannerChipData {
  const _BannerChipData(this.label, this.color);

  final String label;
  final Color color;
}
