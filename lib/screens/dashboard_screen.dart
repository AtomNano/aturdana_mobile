import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../data/services/local_auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/finance_charts.dart';
import '../widgets/formula_info_card.dart';
import '../widgets/rupiah_input_field.dart';
import 'account_detail_screen.dart';

class DashboardScreen extends StatefulWidget {
  final String bookType;
  final ValueChanged<String> onBookChanged;
  final int refreshToken;
  final VoidCallback onRequestRefresh;
  final void Function(String type, bool atmPreset) onQuickAction;
  final VoidCallback onScanReceipt;
  final VoidCallback onOpenWallets;
  final VoidCallback onOpenRecurring;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenEmergency;

  const DashboardScreen({
    super.key,
    required this.bookType,
    required this.onBookChanged,
    required this.refreshToken,
    required this.onRequestRefresh,
    required this.onQuickAction,
    required this.onScanReceipt,
    required this.onOpenWallets,
    required this.onOpenRecurring,
    required this.onOpenReports,
    required this.onOpenEmergency,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _userName = 'Pengguna';
  int _filterMonth = DateTime.now().month;
  int _filterYear = DateTime.now().year;

  String _heroMode = 'usable'; // usable | networth
  String _walletTab = 'usable'; // usable | saving_biz | custodial | all
  bool _isMasked = false;
  bool _combineCustodial = false;

  DashboardSummary? _summary;
  MomTrendInfo _mom = const MomTrendInfo();
  List<AccountModel> _accounts = [];
  List<TransactionModel> _recentTxs = [];
  List<RecurringItemModel> _dueRecurring = [];
  List<MonthlyTrendPoint> _trendPoints = [];
  List<CategoryBreakdownItem> _categoryBreakdown = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookType != widget.bookType ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final name = await LocalAuthService.getUserName();
    final living = await LocalAuthService.getMonthlyLivingCost();
    final refDate = DateTime(_filterYear, _filterMonth, 1);

    final summary = await FinanceService.instance.getDashboardSummary(
      bookType: widget.bookType,
      referenceDate: refDate,
      monthlyLivingCost: living,
    );
    final accounts =
        await FinanceService.instance.getAccounts(bookType: widget.bookType);
    final txs = await FinanceService.instance.getTransactions(
      bookType: widget.bookType,
      month: _filterMonth,
      year: _filterYear,
      limit: 6,
    );
    final dueRec = await FinanceService.instance.getDueRecurringItems();
    final trend = await FinanceService.instance.getMonthlyTrend(
      bookType: widget.bookType,
      months: 6,
      referenceDate: refDate,
    );
    final catBreak = await FinanceService.instance.getExpenseByCategory(
      bookType: widget.bookType,
      month: _filterMonth,
      year: _filterYear,
    );
    final mom = await FinanceService.instance.getMomComparison(
      bookType: widget.bookType,
      month: _filterMonth,
      year: _filterYear,
    );

    if (!mounted) return;
    setState(() {
      _userName = name;
      _summary = summary;
      _mom = mom;
      _accounts = accounts;
      _recentTxs = txs;
      _dueRecurring = dueRec;
      _trendPoints = trend;
      _categoryBreakdown = catBreak;
      _loading = false;
    });
  }

  String _fmt(num value) => _isMasked ? 'Rp •••••' : RupiahFormatter.format(value);

  Future<void> _openOpnameDialog(AccountModel acc) async {
    final ctrl = TextEditingController(
      text: RupiahFormatter.format(acc.balance, withPrefix: false),
    );
    final noteCtrl = TextEditingController(text: 'Cek saldo fisik');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Opname Cepat · ${acc.name}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Saldo tercatat saat ini: ${RupiahFormatter.format(acc.balance)}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              RupiahInputField(
                controller: ctrl,
                label: 'Saldo Nyata Saat Ini (M-Banking / Fisik)',
                autofocus: true,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Catatan Penyesuaian',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Selisih akan otomatis dicatat sebagai transaksi Penyesuaian Opname agar riwayat tetap berjejak.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final target = RupiahFormatter.parseInt(ctrl.text);
              await FinanceService.instance.opnameAccountBalance(
                account: acc,
                actualPhysicalBalance: target,
                note: noteCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              widget.onRequestRefresh();
            },
            child: const Text('Simpan Opname'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _summary == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final s = _summary!;
    final displayedTotalAset = _combineCustodial
        ? s.totalAssets + s.totalCustodialAndHeld
        : s.totalAssets;
    final firstName = _userName.split(' ').first.toUpperCase();

    // Filter dompet sesuai tab persis website
    final usableWallets = _accounts
        .where((a) => a.walletRole == 'operational' && !a.excludeFromTotal)
        .toList();
    final savingBizWallets = _accounts
        .where((a) =>
            (a.walletRole == 'cold_saving' || a.walletRole == 'business') &&
            !a.excludeFromTotal)
        .toList();
    final custodialWallets = _accounts
        .where((a) =>
            a.walletRole == 'entrusted' ||
            a.bookType == 'custodial' ||
            a.excludeFromTotal ||
            a.heldBalance > 0)
        .toList();

    final shownWallets = switch (_walletTab) {
      'usable' => usableWallets,
      'saving_biz' => savingBizWallets,
      'custodial' => custodialWallets,
      _ => _accounts,
    };

    final walletSubtotal = switch (_walletTab) {
      'usable' => s.totalUsableOperational,
      'saving_biz' => s.totalSavingBalance + s.totalBusinessBalance,
      'custodial' => s.totalCustodialAndHeld,
      _ => _accounts.fold<int>(0, (sum, a) => sum + a.balance),
    };

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          // PAGE HEADER PERSIS WEBSITE
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'HALO, $firstName 👋',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontFamily: AppColors.fontFamily,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.titleText(context),
                      ),
                      children: const [
                        TextSpan(text: 'Ringkasan '),
                        TextSpan(
                          text: 'Finansial',
                          style: TextStyle(color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.income,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Lokal HP',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // BUKU KAS SWITCHER 4 TAB (Semua | Pribadi | Bisnis | Kos)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.cardBg(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.cardBorder(context)),
            ),
            child: Row(
              children: [
                _BookTabBtn(
                  label: 'Semua',
                  active: widget.bookType == 'all',
                  activeColor: AppColors.isDark(context)
                      ? AppColors.primary
                      : AppColors.slateDark,
                  onTap: () => widget.onBookChanged('all'),
                ),
                _BookTabBtn(
                  label: '👤 Pribadi',
                  active: widget.bookType == 'personal',
                  activeColor: AppColors.primary,
                  onTap: () => widget.onBookChanged('personal'),
                ),
                _BookTabBtn(
                  label: '💼 Bisnis',
                  active: widget.bookType == 'business',
                  activeColor: AppColors.business,
                  onTap: () => widget.onBookChanged('business'),
                ),
                _BookTabBtn(
                  label: '🏠 Kos',
                  active: widget.bookType == 'custodial',
                  activeColor: AppColors.custodial,
                  onTap: () => widget.onBookChanged('custodial'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // FILTER BULAN & TAHUN PERSIS WEBSITE
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int>(
                  initialValue: _filterMonth,
                  isDense: true,
                  decoration: const InputDecoration(
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: List.generate(12, (i) {
                    final m = i + 1;
                    final label = DateFormat('MMMM', 'id_ID')
                        .format(DateTime(2026, m, 1))
                        .toUpperCase();
                    return DropdownMenuItem(
                      value: m,
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  }),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _filterMonth = v);
                      _load();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  initialValue: _filterYear,
                  isDense: true,
                  decoration: const InputDecoration(
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: [
                    for (int y = DateTime.now().year - 2;
                        y <= DateTime.now().year + 1;
                        y++)
                      DropdownMenuItem(
                        value: y,
                        child: Text(
                          '$y',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _filterYear = v);
                      _load();
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // BARIS 1: KPI 1 HERO (Siap Pakai / Kekayaan + Mask + Aman/hr)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardBg(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.income.withValues(alpha: 0.45),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: AppColors.subtleBg(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _HeroSwitchPill(
                            label: 'Siap Pakai',
                            active: _heroMode == 'usable',
                            color: AppColors.income,
                            onTap: () => setState(() => _heroMode = 'usable'),
                          ),
                          _HeroSwitchPill(
                            label: 'Kekayaan',
                            active: _heroMode == 'networth',
                            color: AppColors.primary,
                            onTap: () => setState(() => _heroMode = 'networth'),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() => _isMasked = !_isMasked),
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.subtleBg(context),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          _isMasked
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          size: 16,
                          color: AppColors.mutedText(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _heroMode == 'usable'
                            ? AppColors.income
                            : AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _heroMode == 'usable'
                          ? 'UANG SIAP PAKAI'
                          : 'KEKAYAAN BERSIH',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: AppColors.mutedText(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                  Text(
                    _fmt(_heroMode == 'usable'
                        ? s.totalUsableOperational
                        : s.netWorth),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(context),
                    ),
                  ),
                const SizedBox(height: 10),
                Divider(height: 1, color: AppColors.cardBorder(context)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Aman/hr (${s.daysLeftInMonth} hr tersisa)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.mutedText(context),
                      ),
                    ),
                    Text(
                      _fmt(s.safeToSpendPerDay),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.income,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // KPI 2 & KPI 3: Uang Masuk & Uang Keluar (2 Kolom Sejajar + Badge Tren MoM %)
          Row(
            children: [
              Expanded(
                child: _KpiMiniCard(
                  icon: Icons.south_west_rounded,
                  iconColor: AppColors.income,
                  iconBg: AppColors.incomeBg,
                  trendPct: _mom.incomeChangePct,
                  isExpenseMetric: false,
                  label: 'UANG MASUK',
                  value: _fmt(s.monthIncome),
                  footerLeft: 'Pemasukan bulan ini',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiMiniCard(
                  icon: Icons.north_east_rounded,
                  iconColor: AppColors.expense,
                  iconBg: AppColors.expenseBg,
                  trendPct: _mom.expenseChangePct,
                  isExpenseMetric: true,
                  label: 'UANG KELUAR',
                  value: _fmt(s.monthExpense),
                  footerLeft: 'Selisih',
                  footerRight:
                      '${(s.monthIncome - s.monthExpense) >= 0 ? '+' : '-'}${_fmt((s.monthIncome - s.monthExpense).abs())}',
                  footerRightColor: (s.monthIncome - s.monthExpense) >= 0
                      ? AppColors.income
                      : AppColors.expense,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // KPI 4: Total Aset Referensi + Pisah/Gabung Kos + Tab/Bis/Kos
          Container(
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _combineCustodial
                          ? 'TOTAL ASET (+KOS)'
                          : 'TOTAL ASET (REFERENSI)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: AppColors.mutedText(context),
                      ),
                    ),
                    if (s.totalCustodialAndHeld > 0)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(
                            () => _combineCustodial = !_combineCustodial),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _combineCustodial
                                ? AppColors.custodial
                                : AppColors.custodialBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.custodial.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Text(
                            _combineCustodial ? 'Gabung Kos' : 'Pisah Kos',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: _combineCustodial
                                  ? Colors.white
                                  : AppColors.warning,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _fmt(displayedTotalAset),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppColors.titleText(context),
                  ),
                ),
                const SizedBox(height: 8),
                Divider(height: 1, color: AppColors.cardBorder(context)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Tab ${_fmtCompact(s.totalSavingBalance)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.transfer,
                      ),
                    ),
                    Text(
                      'Bis ${_fmtCompact(s.totalBusinessBalance)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.income,
                      ),
                    ),
                    Text(
                      'Kos ${_fmtCompact(s.totalCustodialAndHeld)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.warning,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // BARIS 2: 4 AKSI CEPAT KOMPAK PERSIS WEBSITE
          Row(
            children: [
              _QuickActionBtn(
                label: 'Keluar',
                icon: Icons.arrow_circle_up_rounded,
                fg: AppColors.expense,
                bg: AppColors.expenseBg,
                onTap: () => widget.onQuickAction('expense', false),
              ),
              const SizedBox(width: 8),
              _QuickActionBtn(
                label: 'Masuk',
                icon: Icons.arrow_circle_down_rounded,
                fg: AppColors.income,
                bg: AppColors.incomeBg,
                onTap: () => widget.onQuickAction('income', false),
              ),
              const SizedBox(width: 8),
              _QuickActionBtn(
                label: 'Tarik ATM',
                icon: Icons.local_atm_rounded,
                fg: AppColors.transfer,
                bg: AppColors.transferBg,
                onTap: () => widget.onQuickAction('transfer', true),
              ),
              const SizedBox(width: 8),
              _QuickActionBtn(
                label: 'Scan Struk',
                icon: Icons.document_scanner_rounded,
                fg: Colors.white,
                bg: AppColors.primary,
                solid: true,
                onTap: widget.onScanReceipt,
              ),
            ],
          ),

          // PENGINGAT JADWAL RUTIN (Muncul jika ada jatuh tempo / H-3)
          if (_dueRecurring.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.custodial.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.notifications_active_rounded,
                            size: 18,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Jadwal Rutin (${_dueRecurring.length})',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.titleText(context),
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: widget.onOpenRecurring,
                        child: const Text(
                          'Kelola →',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ..._dueRecurring.map((r) {
                    final d = r.daysUntilDue(DateTime.now());
                    final statusLabel =
                        d < 0 ? 'Terlambat' : (d == 0 ? 'Hari ini' : 'H-$d');
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  '${RupiahFormatter.format(r.amount)} · $statusLabel',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: d <= 0
                                        ? AppColors.expense
                                        : AppColors.warning,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(70, 34),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () async {
                              await FinanceService.instance
                                  .executeRecurringItem(r);
                              widget.onRequestRefresh();
                            },
                            child: const Text(
                              'Catat',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // BARIS 3: DOMPET & POSISI SALDO (4 TAB FILTER PERSIS WEBSITE!)
          Container(
            padding: const EdgeInsets.all(16),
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
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.orangeSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.primary,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dompet & Posisi Saldo',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.titleText(context),
                            ),
                          ),
                          Text(
                            'Ketuk dompet untuk Detail Mutasi & Opname',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.mutedText(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onOpenWallets,
                      child: const Text(
                        'Atur →',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // 4 Tab Filter Dompet
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _WalletFilterChip(
                        label: 'Siap Pakai',
                        count: usableWallets.length,
                        dotColor: AppColors.income,
                        active: _walletTab == 'usable',
                        onTap: () => setState(() => _walletTab = 'usable'),
                      ),
                      const SizedBox(width: 6),
                      _WalletFilterChip(
                        label: 'Tabungan & Bisnis',
                        count: savingBizWallets.length,
                        dotColor: AppColors.transfer,
                        active: _walletTab == 'saving_biz',
                        onTap: () => setState(() => _walletTab = 'saving_biz'),
                      ),
                      const SizedBox(width: 6),
                      _WalletFilterChip(
                        label: 'Kos/Titipan',
                        count: custodialWallets.length,
                        dotColor: AppColors.custodial,
                        active: _walletTab == 'custodial',
                        onTap: () => setState(() => _walletTab = 'custodial'),
                      ),
                      const SizedBox(width: 6),
                      _WalletFilterChip(
                        label: 'Semua',
                        count: _accounts.length,
                        dotColor: AppColors.primary,
                        active: _walletTab == 'all',
                        onTap: () => setState(() => _walletTab = 'all'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Subtotal bar
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.subtleBg(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.cardBorder(context)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Subtotal (${shownWallets.length} dompet)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.bodyText(context),
                        ),
                      ),
                      Text(
                        _fmt(walletSubtotal),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.income,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (shownWallets.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text(
                        'Belum ada dompet pada kategori peran ini.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.mutedText(context),
                        ),
                      ),
                    ),
                  )
                else
                  ...shownWallets.map((a) {
                    final net = _walletTab == 'usable' ? a.usableBalance : a.balance;
                    final pct = walletSubtotal > 0
                        ? (net / walletSubtotal).clamp(0.03, 1.0)
                        : 0.0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () async {
                          if (a.id != null) {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    AccountDetailScreen(accountId: a.id!),
                              ),
                            );
                            widget.onRequestRefresh();
                          }
                        },
                        onLongPress: () => _openOpnameDialog(a),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.subtleBg(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: AppColors.cardBorder(context)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          a.name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                            color: AppColors.titleText(context),
                                          ),
                                        ),
                                        Text(
                                          '${a.typeShortLabel} · ${a.walletRoleLabel} · ${(pct * 100).round()}%',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.mutedText(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    _fmt(net),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: net < 0
                                          ? AppColors.expense
                                          : AppColors.titleText(context),
                                    ),
                                  ),
                                ],
                              ),
                              if (a.heldBalance > 0) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Total rekening ${_fmt(a.balance)} (ditahan ${_fmt(a.heldBalance)})',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: pct,
                                  minHeight: 5,
                                  backgroundColor:
                                      AppColors.cardBorder(context),
                                  valueColor: const AlwaysStoppedAnimation(
                                    AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // SKOR KESEHATAN KEUANGAN (0-100, Level 1-5) PERSIS WEBSITE
          FormulaInfoCard(
            title: 'Skor Kesehatan Keuangan (${s.healthScore.label})',
            valueText: '${s.healthScore.score} / 100',
            formulaText: s.healthScore.breakdown,
            accentColor: s.healthScore.score >= 70
                ? AppColors.income
                : (s.healthScore.score >= 50
                    ? AppColors.primary
                    : AppColors.expense),
            icon: Icons.health_and_safety_outlined,
          ),
          const SizedBox(height: 14),

          // GRAFIK 1: TREN ARUS KAS 6 BULAN (PERSIS WEBSITE)
          MonthlyTrendBarChart(
            title: 'Tren Arus Kas 6 Bulan',
            subtitle: 'Perbandingan pemasukan & pengeluaran bulanan (ketuk batang untuk detail)',
            points: _trendPoints,
          ),
          const SizedBox(height: 14),

          // GRAFIK 2: PROPORSI PENGELUARAN PER KATEGORI BULAN INI (PERSIS WEBSITE)
          ExpenseDonutChart(
            title: 'Pengeluaran per Kategori',
            subtitle:
                'Proporsi pengeluaran ${DateFormat('MMMM yyyy', 'id_ID').format(DateTime(_filterYear, _filterMonth, 1))}',
            items: _categoryBreakdown,
          ),
          const SizedBox(height: 12),

          // BAROMETER DANA DARURAT SINGKAT
          FormulaInfoCard(
            title: 'Pos Dana Darurat',
            valueText: _fmt(s.emergencyFundTotal),
            formulaText:
                'Tap tombol kanan untuk kelola barometer ketahanan bulan & Sweep Sisa Uang ke Dana Darurat.',
            accentColor: AppColors.primary,
            icon: Icons.shield_outlined,
            trailing: TextButton(
              onPressed: widget.onOpenEmergency,
              child: const Text(
                'Buka →',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // TRANSAKSI TERBARU
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Transaksi Terbaru',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.titleText(context),
                ),
              ),
              TextButton(
                onPressed: widget.onOpenReports,
                child: const Text(
                  'Laporan →',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          if (_recentTxs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Belum ada transaksi pada periode ini.',
                  style: TextStyle(color: AppColors.mutedText(context)),
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: _recentTxs.map((t) {
                  final isIncome = t.type == 'income';
                  final isTransfer = t.type == 'transfer';
                  final color = isIncome
                      ? AppColors.income
                      : (isTransfer ? AppColors.transfer : AppColors.expense);
                  final sign = isIncome ? '+' : (isTransfer ? '' : '-');
                  final title = isTransfer
                      ? '${t.accountName ?? '-'} → ${t.toAccountName ?? '-'}'
                      : (t.categoryName ?? 'Transaksi');
                  return ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.12),
                      child: Icon(
                        isIncome
                            ? Icons.south_west_rounded
                            : (isTransfer
                                ? Icons.swap_horiz_rounded
                                : Icons.north_east_rounded),
                        color: color,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: Text(
                      '${t.date} · ${t.accountName ?? ''}${t.description.isNotEmpty ? ' · ${t.description}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Text(
                      '$sign${_fmt(t.amount)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: color,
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

  String _fmtCompact(int v) {
    if (_isMasked) return '•••';
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}jt';
    if (v >= 1000) return '${(v / 1000).round()}rb';
    return '$v';
  }
}

class _BookTabBtn extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _BookTabBtn({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: active ? FontWeight.w800 : FontWeight.w700,
              color: active ? Colors.white : AppColors.mutedText(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroSwitchPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _HeroSwitchPill({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AppColors.cardBg(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active ? color : AppColors.mutedText(context),
          ),
        ),
      ),
    );
  }
}

class _KpiMiniCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final double? trendPct;
  final bool isExpenseMetric;
  final String label;
  final String value;
  final String footerLeft;
  final String? footerRight;
  final Color? footerRightColor;

  const _KpiMiniCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    this.trendPct,
    this.isExpenseMetric = false,
    required this.label,
    required this.value,
    required this.footerLeft,
    this.footerRight,
    this.footerRightColor,
  });

  @override
  Widget build(BuildContext context) {
    final pct = trendPct;
    final bool isGoodTrend = pct == null
        ? true
        : (isExpenseMetric ? pct <= 0 : pct >= 0);
    final trendColor = pct == null
        ? AppColors.mutedText(context)
        : (isGoodTrend ? AppColors.income : AppColors.expense);
    final trendLabel = pct == null
        ? 'Baru'
        : '${pct >= 0 ? '+' : ''}${pct.round()}%';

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.isDark(context)
                      ? iconColor.withValues(alpha: 0.15)
                      : iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: iconColor),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: pct == null
                      ? AppColors.subtleBg(context)
                      : trendColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  trendLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: trendColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.mutedText(context),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AppColors.titleText(context),
            ),
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: AppColors.cardBorder(context)),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  footerLeft,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.mutedText(context),
                  ),
                ),
              ),
              if (footerRight != null)
                Text(
                  footerRight!,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: footerRightColor,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color fg;
  final Color bg;
  final bool solid;
  final VoidCallback onTap;

  const _QuickActionBtn({
    required this.label,
    required this.icon,
    required this.fg,
    required this.bg,
    this.solid = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: solid ? bg : (isDark ? fg.withValues(alpha: 0.14) : bg),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: solid ? bg : fg.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WalletFilterChip extends StatelessWidget {
  final String label;
  final int count;
  final Color dotColor;
  final bool active;
  final VoidCallback onTap;

  const _WalletFilterChip({
    required this.label,
    required this.count,
    required this.dotColor,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final activeBg = isDark ? AppColors.primary : AppColors.slateDark;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? activeBg
              : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? activeBg : AppColors.cardBorder(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: active ? Colors.white : dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppColors.bodyText(context),
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: active
                    ? Colors.white.withValues(alpha: 0.2)
                    : AppColors.cardBorder(context),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: active ? Colors.white : AppColors.mutedText(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
