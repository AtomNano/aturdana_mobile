import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Kartu metrik dengan transparansi asal angka / rumus wajib AturDana (Light & Dark Mode).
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
    final isDark = AppColors.isDark(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.bodyText(context),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          Text(
            valueText,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F172A)
                  : AppColors.bgPageLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.functions,
                    size: 13,
                    color: AppColors.mutedText(context),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    formulaText,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedText(context),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
