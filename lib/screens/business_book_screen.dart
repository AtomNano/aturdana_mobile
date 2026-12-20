import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/formula_info_card.dart';

class BusinessBookScreen extends StatefulWidget {
  const BusinessBookScreen({super.key});

  @override
  State<BusinessBookScreen> createState() => _BusinessBookScreenState();
}

class _BusinessBookScreenState extends State<BusinessBookScreen> {
  DashboardSummary? _summary;
  List<AccountModel> _bizAccounts = [];
  List<TransactionModel> _bizTxs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final sum = await FinanceService.instance
        .getDashboardSummary(bookType: 'business', referenceDate: now);
    final accs =
        await FinanceService.instance.getAccounts(bookType: 'business');
    final txs = await FinanceService.instance.getTransactions(
      bookType: 'business',
      month: now.month,
      year: now.year,
      limit: 100,
    );
    if (mounted) {
      setState(() {
        _summary = sum;
        _bizAccounts = accs;
        _bizTxs = txs;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthName = DateFormat('MMMM yyyy', 'id_ID').format(DateTime.now());
    final s = _summary;
    final profit = s == null ? 0 : s.monthIncome - s.monthExpense;
    final margin = (s != null && s.monthIncome > 0)
        ? ((profit / s.monthIncome) * 100).toStringAsFixed(1)
        : '0';

    return Scaffold(
      appBar: AppBar(title: Text('Buku Bisnis · $monthName')),
      body: _loading || s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FormulaInfoCard(
                  title: 'Laba Bersih Bisnis Bulan Ini (Margin $margin%)',
                  valueText: RupiahFormatter.format(profit),
                  formulaText:
                      'Rumus: Omset Bisnis (${RupiahFormatter.format(s.monthIncome)}) - Biaya Operasional (${RupiahFormatter.format(s.monthExpense)}). Hanya transaksi yang dipilih manual ke Buku Bisnis.',
                  accentColor:
                      profit >= 0 ? AppColors.income : AppColors.expense,
                  icon: Icons.business_center_rounded,
                ),
                const SizedBox(height: 14),
                Text(
                  'Dompet Khusus Bisnis (${_bizAccounts.length})',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.titleText(context),
                  ),
                ),
                const SizedBox(height: 8),
                if (_bizAccounts.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Belum ada dompet yang ditandai sebagai Buku Bisnis. Anda bisa mengaturnya di menu Dompet & Rekening.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                  )
                else
                  ..._bizAccounts.map((a) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            title: Text(a.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            trailing: Text(
                              RupiahFormatter.format(a.balance),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.income,
                              ),
                            ),
                          ),
                        ),
                      )),
                const SizedBox(height: 14),
                Text(
                  'Transaksi Buku Bisnis (${_bizTxs.length})',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.titleText(context),
                  ),
                ),
                const SizedBox(height: 8),
                if (_bizTxs.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Belum ada transaksi bisnis bulan ini. Pilih Buku Kas "Bisnis" saat mencatat transaksi.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                  )
                else
                  Card(
                    child: Column(
                      children: _bizTxs.map((t) {
                        final isInc = t.type == 'income';
                        return ListTile(
                          dense: true,
                          title: Text(t.categoryName ?? t.type,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                              '${t.date} · ${t.accountName ?? ''}${t.description.isNotEmpty ? ' · ${t.description}' : ''}'),
                          trailing: Text(
                            '${isInc ? '+' : '-'}${RupiahFormatter.format(t.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color:
                                  isInc ? AppColors.income : AppColors.expense,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
    );
  }
}
