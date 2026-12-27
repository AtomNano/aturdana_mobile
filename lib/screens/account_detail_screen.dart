import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../data/services/reconcile_log_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/reconcile_history_sheet.dart';
import '../widgets/rupiah_input_field.dart';
import '../widgets/smart_opname_sheet.dart';
import '../widgets/transaction_sheet.dart';

class AccountDetailScreen extends StatefulWidget {
  final int accountId;

  const AccountDetailScreen({super.key, required this.accountId});

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;
  bool _allPeriods = false;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  AccountDetailStats? _stats;
  bool _loading = true;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final stats = await FinanceService.instance.getAccountDetailStats(
      widget.accountId,
      month: _allPeriods ? null : _month,
      year: _allPeriods ? null : _year,
    );
    if (mounted) {
      setState(() {
        _stats = stats;
        _loading = false;
      });
    }
  }

  Future<void> _openOpname(AccountModel acc) async {
    final ctrl = TextEditingController(
      text: RupiahFormatter.format(acc.balance, withPrefix: false),
    );
    final noteCtrl = TextEditingController(text: 'Opname saldo fisik');
    int actualVal = acc.balance;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final diff = actualVal - acc.balance;
          final diffColor = diff == 0
              ? AppColors.income
              : (diff > 0 ? AppColors.income : AppColors.expense);
          final diffText = diff == 0
              ? 'Saldo sudah cocok ✓'
              : (diff > 0
                  ? 'Selisih +${RupiahFormatter.format(diff)} (Pemasukan Penyesuaian)'
                  : 'Selisih -${RupiahFormatter.format(diff.abs())} (Pengeluaran Penyesuaian)');

          return AlertDialog(
            title: Text('Opname · ${acc.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Saldo tercatat: ${RupiahFormatter.format(acc.balance)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  RupiahInputField(
                    controller: ctrl,
                    label: 'Saldo Nyata (M-Banking / Fisik)',
                    autofocus: true,
                    onChangedValue: (v) => setDialogState(() => actualVal = v),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: diffColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      diffText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: diffColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Catatan'),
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
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(120, 42),
                ),
                onPressed: diff == 0
                    ? null
                    : () async {
                        await FinanceService.instance.opnameAccountBalance(
                          account: acc,
                          actualPhysicalBalance: actualVal,
                          note: noteCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      },
                child: const Text('Simpan Opname'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editTransaction(TransactionModel tx) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionSheet(
        editTransaction: tx,
        onSaved: _load,
      ),
    );
  }

  Future<void> _openDuplicateFinder(AccountModel acc) async {
    final allTxs = await FinanceService.instance.getTransactions(
      accountId: acc.id,
      limit: 5000,
    );
    final groups = ReconcileLogService.findDuplicateGroups(allTxs);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.8,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            decoration: BoxDecoration(
              color: AppColors.cardBg(ctx),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.cardBorder(ctx),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Cek Duplikat · ${acc.name} (${groups.length} grup)',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(ctx),
                    ),
                  ),
                  Text(
                    'Pasangan transaksi dengan tanggal, jenis, dan nominal identik.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedText(ctx),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (groups.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'Bersih! Tidak ditemukan transaksi duplikat pada dompet ${acc.name} ✓',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.income,
                          ),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: groups.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, gi) {
                          final g = groups[gi];
                          return Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.subtleBg(ctx),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.warning.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${g.date} · ${RupiahFormatter.format(g.amount)} (${g.transactions.length}×)',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.warning,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                ...g.transactions.map((tx) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        tx.categoryName ?? tx.type,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        tx.description.isEmpty
                                            ? '(tanpa catatan)'
                                            : tx.description,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      trailing: IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: AppColors.expense,
                                          size: 20,
                                        ),
                                        tooltip: 'Hapus transaksi ini',
                                        onPressed: () async {
                                          if (tx.id == null) return;
                                          await FinanceService.instance
                                              .deleteTransaction(tx.id!);
                                          setSheet(() {
                                            g.transactions.remove(tx);
                                            if (g.transactions.length < 2) {
                                              groups.remove(g);
                                            }
                                          });
                                          _load();
                                        },
                                      ),
                                    )),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _copyAuditSummary(
    AccountDetailStats stats,
    String periodLabel,
  ) async {
    final acc = stats.account;
    final opnames = stats.transactions.where((t) {
      final d = t.description.toLowerCase();
      final c = (t.categoryName ?? '').toLowerCase();
      return d.contains('opname') || c.contains('selisih') || c.contains('opname');
    }).toList();

    final buf = StringBuffer()
      ..writeln('=== AUDIT SALDO DOMPET: ${acc.name} ($periodLabel) ===')
      ..writeln('Saldo Tercatat Saat Ini : ${RupiahFormatter.format(acc.balance)}')
      ..writeln('Saldo Awal Terdaftar    : ${RupiahFormatter.format(acc.initialBalance)}')
      ..writeln('Total Masuk ($periodLabel) : +${RupiahFormatter.format(stats.totalIn)}')
      ..writeln('Total Keluar ($periodLabel): -${RupiahFormatter.format(stats.totalOut)}')
      ..writeln('Selisih Bersih          : ${RupiahFormatter.format(stats.netMutation)}')
      ..writeln('Jumlah Transaksi        : ${stats.transactions.length} baris');

    if (opnames.isNotEmpty) {
      buf.writeln('\n--- Transaksi Opname / Selisih Kas (${opnames.length}) ---');
      for (final o in opnames) {
        buf.writeln(
          '- ${o.date} | ${o.type == 'income' ? '+' : '-'}${RupiahFormatter.format(o.amount)} | ${o.categoryName ?? '-'} | ${o.description}',
        );
      }
    }

    if (stats.expenseByCategory.isNotEmpty) {
      buf.writeln('\n--- Top 5 Pengeluaran ---');
      for (final c in stats.expenseByCategory.take(5)) {
        buf.writeln('- ${c.categoryName}: ${RupiahFormatter.format(c.totalAmount)} (${c.percentage.toStringAsFixed(0)}%)');
      }
    }

    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ringkasan Audit Saldo berhasil disalin ke clipboard ✓'),
        ),
      );
    }
  }

  Future<void> _deleteTransaction(TransactionModel tx) async {
    if (tx.id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi Ini?'),
        content: Text(
          '${tx.categoryName ?? tx.type} · ${RupiahFormatter.format(tx.amount)}\n'
          '${tx.date}${tx.description.isNotEmpty ? ' · ${tx.description}' : ''}\n\n'
          'Saldo dompet akan otomatis dikembalikan secara ACID.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await FinanceService.instance.deleteTransaction(tx.id!);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final acc = stats?.account;
    final periodLabel = _allPeriods
        ? 'Semua Periode'
        : DateFormat('MMMM yyyy', 'id_ID').format(DateTime(_year, _month, 1));

    final filteredTxs = (stats?.transactions ?? []).where((t) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.trim().toLowerCase();
      return t.description.toLowerCase().contains(q) ||
          (t.categoryName ?? '').toLowerCase().contains(q) ||
          t.date.contains(q) ||
          t.amount.toString().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(acc?.name ?? 'Detail Rekening'),
        actions: [
          if (acc != null) ...[
            IconButton(
              icon: const Icon(Icons.history_rounded, size: 20),
              tooltip: 'Riwayat Impor/Opname & Undo (Ctrl+Z)',
              onPressed: () => ReconcileHistorySheet.show(
                context,
                accountId: acc.id,
                accountName: acc.name,
                onChanged: _load,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.tune_rounded,
                  size: 20, color: AppColors.primary),
              tooltip: 'Opname Pintar (Split Tunai)',
              onPressed: () => SmartOpnameSheet.show(
                context,
                account: acc,
                onSaved: _load,
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'dup') _openDuplicateFinder(acc);
                if (v == 'audit' && stats != null) {
                  _copyAuditSummary(stats, periodLabel);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'dup',
                  child: Row(
                    children: [
                      Icon(Icons.content_copy_rounded, size: 18),
                      SizedBox(width: 8),
                      Text('Cek & Bersihkan Duplikat'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'audit',
                  child: Row(
                    children: [
                      Icon(Icons.assignment_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Salin Ringkasan Audit Saldo'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: _loading || stats == null || acc == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                children: [
                  // Filter Periode
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Per Bulan'),
                        selected: !_allPeriods,
                        onSelected: (_) {
                          setState(() => _allPeriods = false);
                          _load();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Semua Waktu'),
                        selected: _allPeriods,
                        onSelected: (_) {
                          setState(() => _allPeriods = true);
                          _load();
                        },
                      ),
                    ],
                  ),
                  if (!_allPeriods) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<int>(
                            initialValue: _month,
                            isDense: true,
                            items: List.generate(12, (i) {
                              final m = i + 1;
                              return DropdownMenuItem(
                                value: m,
                                child: Text(DateFormat('MMMM', 'id_ID')
                                    .format(DateTime(2026, m, 1))),
                              );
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
                  ],
                  const SizedBox(height: 14),

                  // 4 KPI Mutasi Rekening persis accounts/show.blade.php
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDark],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${acc.walletRoleLabel} · ${acc.typeShortLabel}',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          RupiahFormatter.format(acc.balance),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (acc.heldBalance > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Ditahan: ${RupiahFormatter.format(acc.heldBalance)} · Siap pakai: ${RupiahFormatter.format(acc.usableBalance)}',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11.5),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _StatBox(
                          label: 'Total Masuk',
                          value: '+${RupiahFormatter.format(stats.totalIn)}',
                          color: AppColors.income,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _StatBox(
                          label: 'Total Keluar',
                          value: '-${RupiahFormatter.format(stats.totalOut)}',
                          color: AppColors.expense,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _StatBox(
                    label: 'Selisih Bersih ($periodLabel)',
                    value:
                        '${stats.netMutation >= 0 ? '+' : '-'}${RupiahFormatter.format(stats.netMutation.abs())}',
                    color: stats.netMutation >= 0
                        ? AppColors.income
                        : AppColors.expense,
                  ),

                  // Rincian Pengeluaran & Pemasukan per Kategori
                  if (stats.expenseByCategory.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Rincian Uang Keluar dari ${acc.name}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.titleText(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: stats.expenseByCategory.take(6).map((c) {
                          return ListTile(
                            dense: true,
                            title: Text(c.categoryName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13)),
                            trailing: Text(
                              '${RupiahFormatter.format(c.totalAmount)} (${c.percentage.toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                color: AppColors.expense,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],

                  if (stats.incomeByCategory.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Rincian Uang Masuk ke ${acc.name}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.titleText(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: stats.incomeByCategory.take(6).map((c) {
                          return ListTile(
                            dense: true,
                            title: Text(c.categoryName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13)),
                            trailing: Text(
                              '${RupiahFormatter.format(c.totalAmount)} (${c.percentage.toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                color: AppColors.income,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),
                  Text(
                    'Riwayat Mutasi (${stats.transactions.length})',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (stats.transactions.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Belum ada mutasi pada periode $periodLabel.',
                          style: TextStyle(color: AppColors.mutedText(context)),
                        ),
                      ),
                    )
                  else ...[
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'Cari transaksi (mis. Yolla, Selisih, QRIS)...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: filteredTxs.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(
                                child: Text(
                                  'Tidak ada transaksi cocok dengan pencarian.',
                                  style: TextStyle(fontSize: 12.5),
                                ),
                              ),
                            )
                          : Column(
                              children: filteredTxs.map((t) {
                                final isIncoming = t.type == 'income' ||
                                    (t.type == 'transfer' &&
                                        t.toAccountId == acc.id);
                                final color = isIncoming
                                    ? AppColors.income
                                    : AppColors.expense;
                                final sign = isIncoming ? '+' : '-';
                                final amt = (t.type == 'transfer' &&
                                        t.accountId == acc.id)
                                    ? t.amount + t.adminFee
                                    : t.amount;
                                final title = t.type == 'transfer'
                                    ? (t.accountId == acc.id
                                        ? 'Transfer ke ${t.toAccountName ?? '-'}'
                                        : 'Transfer dari ${t.accountName ?? '-'}')
                                    : (t.categoryName ?? 'Transaksi');

                                return ListTile(
                                  dense: true,
                                  onTap: () => _editTransaction(t),
                                  onLongPress: () => _deleteTransaction(t),
                                  title: Text(title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13)),
                                  subtitle: Text(
                                    '${t.date}${t.description.isNotEmpty ? ' · ${t.description}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '$sign${RupiahFormatter.format(amt)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: color,
                                        ),
                                      ),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 28,
                                          minHeight: 28,
                                        ),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 16,
                                          color: Colors.blueGrey,
                                        ),
                                        tooltip: 'Hapus transaksi',
                                        onPressed: () => _deleteTransaction(t),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.mutedText(context),
            ),
          ),
          const SizedBox(height: 3),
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
