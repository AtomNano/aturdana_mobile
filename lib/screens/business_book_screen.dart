import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/finance_charts.dart';
import '../widgets/formula_info_card.dart';
import '../widgets/transaction_sheet.dart';

class BusinessBookScreen extends StatefulWidget {
  const BusinessBookScreen({super.key});

  @override
  State<BusinessBookScreen> createState() => _BusinessBookScreenState();
}

class _BusinessBookScreenState extends State<BusinessBookScreen> {
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;

  DashboardSummary? _summary;
  List<MonthlyTrendPoint> _trend = [];
  List<AccountModel> _bizAccounts = [];
  List<TransactionModel> _bizTxs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final ref = DateTime(_year, _month, 1);
    final sum = await FinanceService.instance
        .getDashboardSummary(bookType: 'business', referenceDate: ref);
    final trend = await FinanceService.instance.getMonthlyTrend(
      bookType: 'business',
      months: 6,
      referenceDate: ref,
    );
    final accs =
        await FinanceService.instance.getAccounts(bookType: 'business');
    final txs = await FinanceService.instance.getTransactions(
      bookType: 'business',
      month: _month,
      year: _year,
      limit: 150,
    );
    if (mounted) {
      setState(() {
        _summary = sum;
        _trend = trend;
        _bizAccounts = accs;
        _bizTxs = txs;
        _loading = false;
      });
    }
  }

  Future<void> _openAddBusinessTx() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionSheet(
        defaultBookType: 'business',
        initialType: 'income',
        onSaved: _load,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final periodLabel =
        DateFormat('MMMM yyyy', 'id_ID').format(DateTime(_year, _month, 1));
    final s = _summary;
    final profit = s == null ? 0 : s.monthIncome - s.monthExpense;
    final margin = (s != null && s.monthIncome > 0)
        ? ((profit / s.monthIncome) * 100).toStringAsFixed(1)
        : '0';

    return Scaffold(
      appBar: AppBar(title: const Text('Buku Bisnis / Side Hustle')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddBusinessTx,
        backgroundColor: AppColors.business,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Transaksi Bisnis'),
      ),
      body: _loading || s == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: AppColors.business,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<int>(
                          initialValue: _month,
                          isDense: true,
                          items: List.generate(12, (i) {
                            final m = i + 1;
                            final lbl = DateFormat('MMMM', 'id_ID')
                                .format(DateTime(2026, m, 1));
                            return DropdownMenuItem(value: m, child: Text(lbl));
                          }),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _month = v);
                              _load();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<int>(
                          initialValue: _year,
                          isDense: true,
                          items: [
                            for (int y = DateTime.now().year - 2;
                                y <= DateTime.now().year + 1;
                                y++)
                              DropdownMenuItem(value: y, child: Text('$y')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _year = v);
                              _load();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FormulaInfoCard(
                    title: 'Laba Bersih Bisnis · $periodLabel (Margin $margin%)',
                    valueText: RupiahFormatter.format(profit),
                    formulaText:
                        'Omset (${RupiahFormatter.format(s.monthIncome)}) − Biaya Operasional (${RupiahFormatter.format(s.monthExpense)}). Hanya menghitung transaksi yang ditandai manual ke Buku Bisnis.',
                    accentColor:
                        profit >= 0 ? AppColors.income : AppColors.expense,
                    icon: Icons.business_center_rounded,
                  ),
                  const SizedBox(height: 14),
                  MonthlyTrendBarChart(
                    title: 'Grafik Omset vs Biaya Bisnis (6 Bulan)',
                    subtitle: 'Performa bisnis hingga $periodLabel',
                    points: _trend,
                    incomeLabel: 'Omset',
                    expenseLabel: 'Biaya',
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Dompet Khusus Bisnis (${_bizAccounts.length})',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_bizAccounts.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Belum ada dompet yang ditandai sebagai Buku Bisnis. Anda bisa mengaturnya di menu Dompet & Rekening.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.mutedText(context),
                          ),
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
                    'Arus Kas Bisnis · $periodLabel (${_bizTxs.length})',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_bizTxs.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Belum ada transaksi bisnis pada periode ini. Tekan "+ Transaksi Bisnis" untuk mencatat.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.mutedText(context),
                          ),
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
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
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
            ),
    );
  }
}
