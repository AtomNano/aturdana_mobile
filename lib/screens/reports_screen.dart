import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/formula_info_card.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DashboardSummary? _allSummary;
  DashboardSummary? _businessSummary;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await FinanceService.instance.getDashboardSummary(bookType: 'all');
    final biz =
        await FinanceService.instance.getDashboardSummary(bookType: 'business');
    if (mounted) {
      setState(() {
        _allSummary = all;
        _businessSummary = biz;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthName = DateFormat('MMMM yyyy', 'id_ID').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: Text('Laporan · $monthName')),
      body: _loading || _allSummary == null || _businessSummary == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FormulaInfoCard(
                  title: 'Surplus / Defisit Bulan Ini (Semua Buku)',
                  valueText: RupiahFormatter.format(
                    _allSummary!.monthIncome - _allSummary!.monthExpense,
                  ),
                  formulaText:
                      'Rumus: Pemasukan (${RupiahFormatter.format(_allSummary!.monthIncome)}) - Pengeluaran (${RupiahFormatter.format(_allSummary!.monthExpense)}).',
                  accentColor:
                      (_allSummary!.monthIncome - _allSummary!.monthExpense) >= 0
                          ? AppColors.income
                          : AppColors.expense,
                  icon: Icons.analytics_outlined,
                ),
                const SizedBox(height: 12),
                FormulaInfoCard(
                  title: 'Rasio Tabungan (Saving Rate)',
                  valueText: _allSummary!.monthIncome > 0
                      ? '${(((_allSummary!.monthIncome - _allSummary!.monthExpense) / _allSummary!.monthIncome) * 100).toStringAsFixed(1)}%'
                      : '0%',
                  formulaText:
                      'Rumus: ((Pemasukan - Pengeluaran) ÷ Pemasukan) × 100%. Target sehat minimal ≥ 20%.',
                  accentColor: AppColors.primary,
                  icon: Icons.savings_outlined,
                ),
                const SizedBox(height: 12),
                FormulaInfoCard(
                  title: 'Laba Bersih Buku Bisnis Bulan Ini',
                  valueText: RupiahFormatter.format(
                    _businessSummary!.monthIncome - _businessSummary!.monthExpense,
                  ),
                  formulaText:
                      'Hanya menghitung transaksi yang ditandai manual ke Buku Bisnis: Omset (${RupiahFormatter.format(_businessSummary!.monthIncome)}) - Biaya (${RupiahFormatter.format(_businessSummary!.monthExpense)}).',
                  accentColor: AppColors.business,
                  icon: Icons.storefront_outlined,
                ),
                const SizedBox(height: 12),
                FormulaInfoCard(
                  title: 'Neraca Kekayaan Bersih',
                  valueText: RupiahFormatter.format(_allSummary!.netWorth),
                  formulaText:
                      'Rumus: Total Aset Aktif (${RupiahFormatter.format(_allSummary!.totalAssets)}) + Piutang (${RupiahFormatter.format(_allSummary!.totalReceivableRemaining)}) - Hutang (${RupiahFormatter.format(_allSummary!.totalDebtRemaining)}).',
                  accentColor: AppColors.transfer,
                  icon: Icons.account_balance_outlined,
                ),
              ],
            ),
    );
  }
}
