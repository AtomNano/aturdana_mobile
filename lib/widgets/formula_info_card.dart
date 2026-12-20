import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Kartu metrik ringkas dengan transparansi rumus (Light & Dark Mode konsisten).
class FormulaInfoCard extends StatelessWidget {
  final String title;
  final String valueText;
  final String formulaText;
  final Color accentColor;
  final IconData icon;
  final Widget? trailing;

  const FormulaInfoCard({
    super.key,
    required this.title,
    required this.valueText,
    required this.formulaText,
    this.accentColor = AppColors.primary,
    this.icon = Icons.insights_outlined,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 17, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.bodyText(context),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            valueText,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.subtleBg(context),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              formulaText,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.mutedText(context),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
