import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../data/services/local_auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/formula_info_card.dart';
import 'wallets_screen.dart';

class DashboardScreen extends StatefulWidget {
  final String bookType;
  final ValueChanged<String> onBookChanged;
  final int refreshToken;
  final VoidCallback onRequestRefresh;

  const DashboardScreen({
    super.key,
    required this.bookType,
    required this.onBookChanged,
    required this.refreshToken,
    required this.onRequestRefresh,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _userName = 'Pengguna';
  DashboardSummary? _summary;
  List<AccountModel> _accounts = [];
  List<TransactionModel> _recentTxs = [];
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
    final summary = await FinanceService.instance
        .getDashboardSummary(bookType: widget.bookType);
    final accounts =
        await FinanceService.instance.getAccounts(bookType: widget.bookType);
    final txs = await FinanceService.instance
        .getTransactions(bookType: widget.bookType, limit: 5);
    if (!mounted) return;
    setState(() {
      _userName = name;
      _summary = summary;
      _accounts = accounts;
      _recentTxs = txs;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final monthLabel = DateFormat('MMMM yyyy', 'id_ID').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Halo, $_userName',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              monthLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.offline_pin, size: 14, color: AppColors.primaryDark),
                SizedBox(width: 4),
                Text(
                  'Lokal HP',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _loading || _summary == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
                children: [
                  // Switcher Buku Kas (Semua | Pribadi | Bisnis)
                  _BookSwitcher(
                    selected: widget.bookType,
                    onChanged: widget.onBookChanged,
                  ),
                  const SizedBox(height: 14),
                  // Hero Card: Total Aset & Kekayaan Bersih
                  _HeroBalanceCard(summary: _summary!),
                  const SizedBox(height: 14),
                  // Safe-to-Spend / Hari dengan rumus transparan
                  FormulaInfoCard(
                    title: 'Aman Dipakai / Hari (Safe-to-Spend)',
                    valueText:
                        '${RupiahFormatter.format(_summary!.safeToSpendPerDay)} / hari',
                    formulaText: _summary!.totalBudgetLimit > 0
                        ? 'Rumus: min(Sisa Budget ${RupiahFormatter.format((_summary!.totalBudgetLimit - _summary!.totalBudgetSpent).clamp(0, _summary!.totalBudgetLimit))}, Saldo Operasional ${RupiahFormatter.format(_summary!.totalUsableOperational)}) ÷ ${_summary!.daysLeftInMonth} hari tersisa bulan ini.'
                        : 'Rumus: Saldo Operasional Siap Pakai (${RupiahFormatter.format(_summary!.totalUsableOperational)}) ÷ ${_summary!.daysLeftInMonth} hari tersisa bulan ini.',
                    accentColor: AppColors.primary,
                    icon: Icons.shield_outlined,
                  ),
                  const SizedBox(height: 14),
                  // Pemasukan & Pengeluaran Bulan Ini
                  Row(
                    children: [
                      Expanded(
                        child: _MiniStatCard(
                          label: 'Pemasukan Bulan Ini',
                          value: RupiahFormatter.format(_summary!.monthIncome),
                          color: AppColors.income,
                          bg: AppColors.incomeBg,
                          icon: Icons.south_west_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MiniStatCard(
                          label: 'Pengeluaran Bulan Ini',
                          value: RupiahFormatter.format(_summary!.monthExpense),
                          color: AppColors.expense,
                          bg: AppColors.expenseBg,
                          icon: Icons.north_east_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Section Dompet
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Dompet & Rekening',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const WalletsScreen(),
                            ),
                          );
                          widget.onRequestRefresh();
                        },
                        child: const Text('Kelola'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_accounts.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Belum ada dompet di buku ini. Tekan "Kelola" untuk menambah dompet.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 118,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _accounts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final a = _accounts[idx];
                          return Container(
                            width: 195,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        a.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  a.walletRoleLabel,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  RupiahFormatter.format(a.balance),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (a.heldBalance > 0)
                                  Text(
                                    'Ditahan: ${RupiahFormatter.format(a.heldBalance)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.warning,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 18),
                  // Ringkasan Budget Bulan Ini
                  FormulaInfoCard(
                    title: 'Ringkasan Budget Bulan Ini',
                    valueText: _summary!.totalBudgetLimit > 0
                        ? '${RupiahFormatter.format(_summary!.totalBudgetSpent)} / ${RupiahFormatter.format(_summary!.totalBudgetLimit)}'
                        : 'Belum diatur',
                    formulaText: _summary!.totalBudgetLimit > 0
                        ? 'Sisa jatah total: ${RupiahFormatter.format(_summary!.totalBudgetLimit - _summary!.totalBudgetSpent)} (Total Limit - Pengeluaran kategori ber-budget).'
                        : 'Buka tab Budget untuk menetapkan limit pengeluaran per kategori sesuai kebutuhan Anda.',
                    accentColor: _summary!.totalBudgetLimit > 0 &&
                            _summary!.totalBudgetSpent > _summary!.totalBudgetLimit
                        ? AppColors.expense
                        : AppColors.transfer,
                    icon: Icons.pie_chart_outline_rounded,
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Transaksi Terbaru',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_recentTxs.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Belum ada transaksi. Tekan tombol + di bawah untuk mencatat.',
                          style: TextStyle(color: AppColors.textSecondary),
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
                              : (isTransfer
                                  ? AppColors.transfer
                                  : AppColors.expense);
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
                              '$sign${RupiahFormatter.format(t.amount)}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                                color: color,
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

class _BookSwitcher extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;

  const _BookSwitcher({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final items = [
      ('all', 'Semua'),
      ('personal', 'Pribadi'),
      ('business', 'Bisnis'),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: items.map((item) {
          final active = selected == item.$1;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => onChanged(item.$1),
              child: Container(
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  item.$2,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _HeroBalanceCard extends StatelessWidget {
  final DashboardSummary summary;

  const _HeroBalanceCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Total Aset Aktif',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            RupiahFormatter.format(summary.totalAssets),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kekayaan Bersih: ${RupiahFormatter.format(summary.netWorth)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Rumus: Aset (${RupiahFormatter.format(summary.totalAssets)}) + Piutang (${RupiahFormatter.format(summary.totalReceivableRemaining)}) - Hutang (${RupiahFormatter.format(summary.totalDebtRemaining)})',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          if (summary.totalEntrustedExcluded > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Dana Titipan Terpisah: ${RupiahFormatter.format(summary.totalEntrustedExcluded)}',
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color bg;
  final IconData icon;

  const _MiniStatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
