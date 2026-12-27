import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../data/models/models.dart';
import '../data/services/bank_fee_audit_service.dart';
import '../data/services/finance_service.dart';
import '../data/services/local_auth_service.dart';
import '../data/services/pdf_report_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/finance_charts.dart';
import '../widgets/formula_info_card.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;
  String _bookType = 'all'; // all | personal | business | custodial

  DashboardSummary? _summary;
  DashboardSummary? _bizSummary;
  MomTrendInfo _mom = const MomTrendInfo();
  List<MonthlyTrendPoint> _trend = [];
  List<CategoryBreakdownItem> _catBreakdown = [];
  List<AccountModel> _accounts = [];
  List<AccountCashflowItem> _accountCashflows = [];
  List<TargetModel> _targets = [];
  List<DebtReceivableModel> _debts = [];
  List<DebtReceivableModel> _receivables = [];
  List<TransactionModel> _transactions = [];
  BankFeeAuditSummary _bankFeeAudit = const BankFeeAuditSummary();
  bool _loading = true;
  bool _exportingPdf = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final ref = DateTime(_year, _month, 1);
    final living = await LocalAuthService.getMonthlyLivingCost();

    final summary = await FinanceService.instance.getDashboardSummary(
      bookType: _bookType,
      referenceDate: ref,
      monthlyLivingCost: living,
    );
    final bizSummary = await FinanceService.instance.getDashboardSummary(
      bookType: 'business',
      referenceDate: ref,
      monthlyLivingCost: living,
    );
    final trend = await FinanceService.instance.getMonthlyTrend(
      bookType: _bookType,
      months: 6,
      referenceDate: ref,
    );
    final catBreak = await FinanceService.instance.getExpenseByCategory(
      bookType: _bookType,
      month: _month,
      year: _year,
    );
    final accounts =
        await FinanceService.instance.getAccounts(bookType: _bookType);
    final accCashflows = await FinanceService.instance.getRealCashflowByAccount(
      bookType: _bookType,
      month: _month,
      year: _year,
    );
    final targets = await FinanceService.instance.getTargets();
    final debts = await FinanceService.instance.getDebtsOrReceivables('debt');
    final receivables =
        await FinanceService.instance.getDebtsOrReceivables('receivable');
    final mom = await FinanceService.instance.getMomComparison(
      bookType: _bookType,
      month: _month,
      year: _year,
    );
    final txs = await FinanceService.instance.getTransactions(
      bookType: _bookType,
      month: _month,
      year: _year,
      limit: 200,
    );

    if (!mounted) return;
    setState(() {
      _summary = summary;
      _bizSummary = bizSummary;
      _mom = mom;
      _trend = trend;
      _catBreakdown = catBreak;
      _accounts = accounts;
      _accountCashflows = accCashflows;
      _targets = targets;
      _debts = debts;
      _receivables = receivables;
      _transactions = txs;
      _bankFeeAudit = BankFeeAuditService.analyze(txs);
      _loading = false;
    });
  }

  Future<void> _exportPdf() async {
    if (_summary == null || _bizSummary == null || _exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      final file = await PdfReportService.generateMonthlyPdf(
        month: _month,
        year: _year,
        bookType: _bookType,
        summary: _summary!,
        bizSummary: _bizSummary!,
        mom: _mom,
        categoryBreakdown: _catBreakdown,
        accounts: _accounts,
        targets: _targets,
        debts: _debts,
        receivables: _receivables,
        transactions: _transactions,
      );
      if (!mounted) return;
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Laporan Keuangan PDF 7-Bagian AturDana $_month/$_year',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _exportCsv() async {
    try {
      final file = await FinanceService.instance.exportMonthlyCsvReport(
        bookType: _bookType,
        month: _month,
        year: _year,
      );
      if (!mounted) return;
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Laporan Keuangan AturDana $_month/$_year',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ekspor CSV: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final periodLabel =
        DateFormat('MMMM yyyy', 'id_ID').format(DateTime(_year, _month, 1));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Keuangan'),
        actions: [
          IconButton(
            icon: _exportingPdf
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_rounded,
                    color: AppColors.expense),
            tooltip: 'Ekspor PDF 7-Bagian',
            onPressed: _exportingPdf ? null : _exportPdf,
          ),
          IconButton(
            icon: const Icon(Icons.file_download_outlined,
                color: AppColors.primary),
            tooltip: 'Ekspor CSV / Excel',
            onPressed: _exportCsv,
          ),
        ],
      ),
      body: _loading || _summary == null || _bizSummary == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                children: [
                  // Filter Buku Kas
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final b in [
                          ('all', 'Semua Buku'),
                          ('personal', '👤 Pribadi'),
                          ('business', '💼 Bisnis'),
                          ('custodial', '🏠 Kos/Titipan'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(b.$2),
                              selected: _bookType == b.$1,
                              onSelected: (_) {
                                setState(() => _bookType = b.$1);
                                _load();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Filter Bulan & Tahun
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
                  const SizedBox(height: 16),

                  // BAGIAN 1: RINGKASAN ARUS KAS & SAVING RATE
                  _SectionHeading('1. Ringkasan Arus Kas · $periodLabel'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _SmallMetric(
                          label: 'Pemasukan',
                          value: RupiahFormatter.format(_summary!.monthIncome),
                          color: AppColors.income,
                          momPct: _mom.incomeChangePct,
                          isExpense: false,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _SmallMetric(
                          label: 'Pengeluaran',
                          value: RupiahFormatter.format(_summary!.monthExpense),
                          color: AppColors.expense,
                          momPct: _mom.expenseChangePct,
                          isExpense: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FormulaInfoCard(
                    title: 'Surplus / Defisit & Rasio Tabungan',
                    valueText:
                        '${RupiahFormatter.format(_summary!.monthIncome - _summary!.monthExpense)} (${_summary!.monthIncome > 0 ? (((_summary!.monthIncome - _summary!.monthExpense) / _summary!.monthIncome) * 100).toStringAsFixed(1) : '0'}%)',
                    formulaText:
                        'Rumus: Pemasukan (${RupiahFormatter.format(_summary!.monthIncome)}) − Pengeluaran (${RupiahFormatter.format(_summary!.monthExpense)}). Target Saving Rate sehat ≥ 20%.',
                    accentColor:
                        (_summary!.monthIncome - _summary!.monthExpense) >= 0
                            ? AppColors.income
                            : AppColors.expense,
                    icon: Icons.analytics_outlined,
                  ),
                  const SizedBox(height: 16),

                  // BAGIAN 2: GRAFIK TREN 6 BULAN
                  _SectionHeading('2. Grafik Tren Arus Kas (6 Bulan)'),
                  const SizedBox(height: 8),
                  MonthlyTrendBarChart(
                    title: 'Tren Pemasukan vs Pengeluaran',
                    subtitle: '6 bulan hingga $periodLabel',
                    points: _trend,
                  ),
                  const SizedBox(height: 16),

                  // BAGIAN 3: GRAFIK DONUT & BREAKDOWN KATEGORI
                  _SectionHeading('3. Pengeluaran per Kategori'),
                  const SizedBox(height: 8),
                  ExpenseDonutChart(
                    title: 'Distribusi Pengeluaran',
                    subtitle: 'Periode $periodLabel (bersih dari Opname)',
                    items: _catBreakdown,
                  ),
                  const SizedBox(height: 16),

                  // ARUS KAS RIIL PER BANK / DOMPET (KEPUTUSAN FINANSIAL)
                  _SectionHeading('Arus Kas Riil per Bank & Dompet'),
                  const SizedBox(height: 4),
                  Text(
                    'Menampilkan uang masuk & keluar nyata per rekening (bersih dari Opname & pindah saldo antar rekening sendiri).',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: _accountCashflows.isEmpty
                        ? const ListTile(
                            title: Text(
                              'Belum ada arus kas riil per dompet di periode ini.',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          )
                        : Column(
                            children: _accountCashflows.map((ac) {
                              return ListTile(
                                dense: true,
                                title: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ac.accountName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'Saldo: ${RupiahFormatter.format(ac.currentBalance)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.mutedText(context),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            'Masuk: +${RupiahFormatter.format(ac.realIncome)}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.income,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            'Keluar: -${RupiahFormatter.format(ac.realExpense)}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.expense,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (ac.topExpenseCategory != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          'Terbesar: ${ac.topExpenseCategory} (${RupiahFormatter.format(ac.topExpenseAmount)})',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.mutedText(context),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                  const SizedBox(height: 16),

                  // BAGIAN 3B: RADAR BIAYA SILUMAN & KEBOCORAN BANK
                  _SectionHeading('3B. Radar Biaya Siluman & Kebocoran Bank'),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Biaya Bank Bersih ($periodLabel)',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.titleText(context),
                                  ),
                                ),
                              ),
                              Text(
                                RupiahFormatter.format(_bankFeeAudit.netFee),
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: _bankFeeAudit.netFee > 0
                                      ? AppColors.expense
                                      : AppColors.income,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Rumus: (Admin & Kartu ${RupiahFormatter.format(_bankFeeAudit.adminAndCardFee)} + Biaya Transfer ${RupiahFormatter.format(_bankFeeAudit.transferFee)} + Denda ${RupiahFormatter.format(_bankFeeAudit.penaltyFee)}) − Bunga/Cashback ${RupiahFormatter.format(_bankFeeAudit.interestIncome)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.mutedText(context),
                            ),
                          ),
                          const Divider(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: _FeeMiniTile(
                                  'Admin & Kartu',
                                  _bankFeeAudit.adminAndCardFee,
                                  AppColors.expense,
                                ),
                              ),
                              Expanded(
                                child: _FeeMiniTile(
                                  'Biaya Transfer',
                                  _bankFeeAudit.transferFee,
                                  AppColors.warning,
                                ),
                              ),
                              Expanded(
                                child: _FeeMiniTile(
                                  'Denda Saldo',
                                  _bankFeeAudit.penaltyFee,
                                  Colors.deepOrange,
                                ),
                              ),
                              Expanded(
                                child: _FeeMiniTile(
                                  'Bunga/Cashback',
                                  _bankFeeAudit.interestIncome,
                                  AppColors.income,
                                ),
                              ),
                            ],
                          ),
                          if (_bankFeeAudit.perAccount.isNotEmpty) ...[
                            const Divider(height: 16),
                            ..._bankFeeAudit.perAccount.take(5).map(
                              (accFee) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        accFee.accountName,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      'Biaya ${RupiahFormatter.format(accFee.totalGrossFee)}'
                                      '${accFee.interestIncome > 0 ? ' · Bunga +${RupiahFormatter.format(accFee.interestIncome)}' : ''}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: accFee.totalGrossFee > 0
                                            ? AppColors.expense
                                            : AppColors.income,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // BAGIAN 4: SKOR KESEHATAN KEUANGAN
                  _SectionHeading('4. Skor Kesehatan Keuangan'),
                  const SizedBox(height: 8),
                  FormulaInfoCard(
                    title: _summary!.healthScore.label,
                    valueText: '${_summary!.healthScore.score} / 100',
                    formulaText: _summary!.healthScore.breakdown,
                    accentColor: _summary!.healthScore.score >= 70
                        ? AppColors.income
                        : AppColors.primary,
                    icon: Icons.health_and_safety_outlined,
                  ),
                  const SizedBox(height: 16),

                  // BAGIAN 5: NERACA DOMPET & KEKAYAAN BERSIH
                  _SectionHeading('5. Neraca Dompet & Kekayaan Bersih'),
                  const SizedBox(height: 8),
                  FormulaInfoCard(
                    title: 'Kekayaan Bersih (Net Worth)',
                    valueText: RupiahFormatter.format(_summary!.netWorth),
                    formulaText:
                        'Aset (${RupiahFormatter.format(_summary!.totalAssets)}) + Piutang (${RupiahFormatter.format(_summary!.totalReceivableRemaining)}) − Hutang (${RupiahFormatter.format(_summary!.totalDebtRemaining)}).',
                    accentColor: AppColors.transfer,
                    icon: Icons.account_balance_outlined,
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: _accounts.isEmpty
                          ? [
                              const ListTile(
                                title: Text('Belum ada dompet pada filter ini.'),
                              )
                            ]
                          : _accounts.map((a) {
                              return ListTile(
                                dense: true,
                                title: Text(a.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                subtitle: Text(a.walletRoleLabel,
                                    style: const TextStyle(fontSize: 11.5)),
                                trailing: Text(
                                  RupiahFormatter.format(a.balance),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800),
                                ),
                              );
                            }).toList(),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // BAGIAN 6: TARGET TABUNGAN & HUTANG/PIUTANG
                  _SectionHeading('6. Progres Target & Hutang/Piutang'),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Target & Dana Darurat (${_targets.length} pos)',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          const SizedBox(height: 6),
                          if (_targets.isEmpty)
                            Text(
                              'Belum ada target tabungan.',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.mutedText(context)),
                            )
                          else
                            ..._targets.take(5).map((t) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(t.name,
                                              style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600)),
                                          Text(
                                            '${(t.progress * 100).round()}% · ${RupiahFormatter.format(t.currentAmount)}',
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.primary),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      LinearProgressIndicator(
                                        value: t.progress,
                                        minHeight: 5,
                                        backgroundColor:
                                            AppColors.cardBorder(context),
                                        valueColor:
                                            const AlwaysStoppedAnimation(
                                                AppColors.primary),
                                      ),
                                    ],
                                  ),
                                )),
                          const Divider(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Sisa Hutang (${_debts.where((d) => d.status != 'paid').length} aktif)',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              Text(
                                RupiahFormatter.format(
                                    _summary!.totalDebtRemaining),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.expense,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Sisa Piutang (${_receivables.where((r) => r.status != 'paid').length} aktif)',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              Text(
                                RupiahFormatter.format(
                                    _summary!.totalReceivableRemaining),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.income,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // BAGIAN 7: RINGKASAN BUKU BISNIS & EKSPOR
                  _SectionHeading('7. Buku Bisnis / Side Hustle'),
                  const SizedBox(height: 8),
                  FormulaInfoCard(
                    title: 'Laba Bersih Buku Bisnis ($periodLabel)',
                    valueText: RupiahFormatter.format(
                      _bizSummary!.monthIncome - _bizSummary!.monthExpense,
                    ),
                    formulaText:
                        'Omset (${RupiahFormatter.format(_bizSummary!.monthIncome)}) − Biaya Operasional (${RupiahFormatter.format(_bizSummary!.monthExpense)}). Margin: ${_bizSummary!.monthIncome > 0 ? (((_bizSummary!.monthIncome - _bizSummary!.monthExpense) / _bizSummary!.monthIncome) * 100).toStringAsFixed(1) : '0'}%.',
                    accentColor: AppColors.business,
                    icon: Icons.storefront_outlined,
                  ),
                  const SizedBox(height: 16),

                  // DAFTAR TRANSAKSI PERIODE INI
                  _SectionHeading(
                      'Daftar Transaksi · $periodLabel (${_transactions.length})'),
                  const SizedBox(height: 8),
                  Card(
                    child: _transactions.isEmpty
                        ? const ListTile(
                            title: Text(
                              'Belum ada transaksi pada periode ini.',
                              style: TextStyle(fontSize: 13),
                            ),
                          )
                        : Column(
                            children: [
                              ..._transactions.take(25).map((t) {
                                final isIncome = t.type == 'income';
                                final isTransfer = t.type == 'transfer';
                                final color = isIncome
                                    ? AppColors.income
                                    : (isTransfer
                                        ? AppColors.transfer
                                        : AppColors.expense);
                                final sign =
                                    isIncome ? '+' : (isTransfer ? '' : '-');
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    t.categoryName ??
                                        (isTransfer
                                            ? 'Transfer / Tarik Tunai'
                                            : 'Transaksi'),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${t.date} · ${t.accountName ?? '-'}${t.description.isNotEmpty ? ' · ${t.description}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: Text(
                                    '$sign${RupiahFormatter.format(t.amount)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: color,
                                    ),
                                  ),
                                );
                              }),
                              if (_transactions.length > 25)
                                Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Text(
                                    'Menampilkan 25 transaksi terbaru. Ekspor PDF/CSV untuk melihat seluruh ${_transactions.length} transaksi.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.mutedText(context),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _exportingPdf ? null : _exportPdf,
                          icon: _exportingPdf
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.picture_as_pdf_rounded,
                                  size: 18),
                          label: const Text('Ekspor PDF 7-Bagian'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _exportCsv,
                          icon: const Icon(Icons.table_view_rounded, size: 18),
                          label: const Text('Ekspor CSV'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String text;
  const _SectionHeading(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: AppColors.titleText(context),
      ),
    );
  }
}

class _SmallMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final double? momPct;
  final bool isExpense;

  const _SmallMetric({
    required this.label,
    required this.value,
    required this.color,
    this.momPct,
    this.isExpense = false,
  });

  @override
  Widget build(BuildContext context) {
    final pct = momPct;
    final bool isGood = pct == null
        ? true
        : (isExpense ? pct <= 0 : pct >= 0);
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
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.mutedText(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          if (pct != null) ...[
            const SizedBox(height: 4),
            Text(
              '${pct >= 0 ? '▲ +' : '▼ '}${pct.toStringAsFixed(1)}% vs bln lalu',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: isGood ? AppColors.income : AppColors.expense,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FeeMiniTile extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;
  const _FeeMiniTile(this.label, this.amount, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: AppColors.mutedText(context),
          ),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          RupiahFormatter.format(amount),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: color,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
