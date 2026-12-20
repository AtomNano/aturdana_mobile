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

  DashboardSummary? _bizSummary;
  DashboardSummary? _personalSummary;
  List<MonthlyTrendPoint> _trend = [];
  List<CategoryBreakdownItem> _bizCatBreak = [];
  List<AccountModel> _allAccounts = [];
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
    final biz = await FinanceService.instance
        .getDashboardSummary(bookType: 'business', referenceDate: ref);
    final personal = await FinanceService.instance
        .getDashboardSummary(bookType: 'personal', referenceDate: ref);
    final trend = await FinanceService.instance.getMonthlyTrend(
      bookType: 'business',
      months: 6,
      referenceDate: ref,
    );
    final catBreak = await FinanceService.instance.getExpenseByCategory(
      bookType: 'business',
      month: _month,
      year: _year,
    );
    final allAccs = await FinanceService.instance.getAccounts();
    final txs = await FinanceService.instance.getTransactions(
      bookType: 'business',
      month: _month,
      year: _year,
      limit: 150,
    );
    if (mounted) {
      setState(() {
        _bizSummary = biz;
        _personalSummary = personal;
        _trend = trend;
        _bizCatBreak = catBreak;
        _allAccounts = allAccs;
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
    final s = _bizSummary;
    final p = _personalSummary;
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
      body: _loading || s == null || p == null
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
                        'Omset (${RupiahFormatter.format(s.monthIncome)}) − Biaya Operasional (${RupiahFormatter.format(s.monthExpense)}).',
                    accentColor:
                        profit >= 0 ? AppColors.income : AppColors.expense,
                    icon: Icons.business_center_rounded,
                  ),
                  const SizedBox(height: 12),

                  // KOMPARASI BUKU KAS BULAN INI (PRIBADI VS BISNIS)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Komparasi Buku Kas · $periodLabel',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.titleText(context),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _CompareTile(
                                  title: '👤 Pribadi',
                                  income: p.monthIncome,
                                  expense: p.monthExpense,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _CompareTile(
                                  title: '💼 Bisnis',
                                  income: s.monthIncome,
                                  expense: s.monthExpense,
                                  color: AppColors.business,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  MonthlyTrendBarChart(
                    title: 'Grafik Omset vs Biaya Bisnis (6 Bulan)',
                    subtitle: 'Performa usaha hingga $periodLabel',
                    points: _trend,
                    incomeLabel: 'Omset',
                    expenseLabel: 'Biaya',
                  ),
                  const SizedBox(height: 14),

                  // GRAFIK DONUT POS KATEGORI USAHA BULAN INI
                  ExpenseDonutChart(
                    title: 'Pos Kategori Biaya Usaha',
                    subtitle: 'Distribusi biaya operasional $periodLabel',
                    items: _bizCatBreak,
                  ),
                  const SizedBox(height: 16),

                  // PEMETAAN DOMPET BISNIS VS PRIBADI (TOGGLE 1-KLIK)
                  Text(
                    'Pemetaan Dompet Bisnis vs Pribadi (1-Klik)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Card(
                    child: Column(
                      children: _allAccounts.isEmpty
                          ? [
                              const ListTile(
                                title: Text('Belum ada dompet.'),
                              )
                            ]
                          : _allAccounts.map((a) {
                              final isBiz = a.bookType == 'business';
                              return SwitchListTile.adaptive(
                                dense: true,
                                title: Text(a.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5)),
                                subtitle: Text(
                                  '${RupiahFormatter.format(a.balance)} · ${isBiz ? 'Buku Bisnis' : 'Buku Pribadi'}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                value: isBiz,
                                activeTrackColor: AppColors.business,
                                onChanged: (val) async {
                                  if (a.id != null) {
                                    await FinanceService.instance
                                        .toggleAccountBusinessBook(a.id!, val);
                                    await _load();
                                  }
                                },
                              );
                            }).toList(),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    'Jurnal Transaksi Buku Bisnis · $periodLabel (${_bizTxs.length})',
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
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${isInc ? '+' : '-'}${RupiahFormatter.format(t.amount)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: isInc
                                        ? AppColors.income
                                        : AppColors.expense,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.undo_rounded,
                                      size: 18, color: AppColors.textMuted),
                                  tooltip: 'Pindahkan ke Buku Pribadi',
                                  onPressed: () async {
                                    if (t.id != null) {
                                      await FinanceService.instance
                                          .toggleTransactionBusinessBook(
                                              t.id!, false);
                                      await _load();
                                    }
                                  },
                                ),
                              ],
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

class _CompareTile extends StatelessWidget {
  final String title;
  final int income;
  final int expense;
  final Color color;

  const _CompareTile({
    required this.title,
    required this.income,
    required this.expense,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.subtleBg(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 6),
          Text('Masuk: ${RupiahFormatter.format(income)}',
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.income)),
          Text('Keluar: ${RupiahFormatter.format(expense)}',
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.expense)),
        ],
      ),
    );
  }
}
