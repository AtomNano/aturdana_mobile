import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/formula_info_card.dart';
import '../widgets/rupiah_input_field.dart';

class BudgetsScreen extends StatefulWidget {
  final int refreshToken;
  final VoidCallback onChanged;

  const BudgetsScreen({
    super.key,
    required this.refreshToken,
    required this.onChanged,
  });

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;

  List<BudgetPocketModel> _budgets = [];
  List<Map<String, dynamic>> _unbudgeted = [];
  int _usableOperational = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BudgetsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final ref = DateTime(_year, _month, 1);
    final budgets = await FinanceService.instance.getBudgets(
      month: _month,
      year: _year,
    );
    final unbudgeted = await FinanceService.instance.getUnbudgetedExpenses(
      month: _month,
      year: _year,
    );
    final summary = await FinanceService.instance
        .getDashboardSummary(bookType: 'personal', referenceDate: ref);
    if (mounted) {
      setState(() {
        _budgets = budgets;
        _unbudgeted = unbudgeted;
        _usableOperational = summary.totalUsableOperational;
        _loading = false;
      });
    }
  }

  Future<void> _openSalaryCalculator() async {
    final salaryCtrl = TextEditingController();
    int salary = 0;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            decoration: BoxDecoration(
              color: AppColors.cardBg(ctx),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kalkulator Saran Gaji 50 / 30 / 20',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Alat bantu hitung proporsi gaji (tidak membuat pos budget otomatis tanpa izin Anda).',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedText(ctx),
                  ),
                ),
                const SizedBox(height: 14),
                RupiahInputField(
                  controller: salaryCtrl,
                  label: 'Penghasilan / Gaji Bulanan',
                  autofocus: true,
                  onChangedValue: (v) => setModalState(() => salary = v),
                ),
                const SizedBox(height: 16),
                _CalcRow('50% Kebutuhan Pokok', (salary * 0.5).round(),
                    AppColors.primary),
                const SizedBox(height: 8),
                _CalcRow('30% Keinginan & Gaya Hidup', (salary * 0.3).round(),
                    AppColors.warning),
                const SizedBox(height: 8),
                _CalcRow('20% Tabungan / Dana Darurat', (salary * 0.2).round(),
                    AppColors.income),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Tutup Kalkulator'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAddBudget({
    BudgetPocketModel? edit,
    int? prefillCategoryId,
    int? prefillAmount,
  }) async {
    final categories =
        await FinanceService.instance.getCategories(type: 'expense');
    if (!mounted || categories.isEmpty) return;

    int selectedCatId =
        edit?.categoryId ?? prefillCategoryId ?? categories.first.id!;
    final limitCtrl = TextEditingController(
      text: edit != null
          ? RupiahFormatter.format(edit.limitAmount, withPrefix: false)
          : (prefillAmount != null && prefillAmount > 0
              ? RupiahFormatter.format(prefillAmount, withPrefix: false)
              : ''),
    );
    final formKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            decoration: BoxDecoration(
              color: AppColors.cardBg(ctx),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    edit == null ? 'Atur Pos Budget Baru' : 'Ubah Limit Budget',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    initialValue: selectedCatId,
                    decoration: const InputDecoration(
                      labelText: 'Kategori Pengeluaran',
                    ),
                    items: categories
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(c.name),
                          ),
                        )
                        .toList(),
                    onChanged: edit != null
                        ? null
                        : (v) {
                            if (v != null) {
                              setModalState(() => selectedCatId = v);
                            }
                          },
                  ),
                  const SizedBox(height: 14),
                  RupiahInputField(
                    controller: limitCtrl,
                    label: 'Batas / Plafon Bulan Ini',
                    autofocus: true,
                    validator: (v) =>
                        v <= 0 ? 'Limit harus lebih dari Rp 0' : null,
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      await FinanceService.instance.upsertBudget(
                        categoryId: selectedCatId,
                        month: _month,
                        year: _year,
                        limitAmount: RupiahFormatter.parseInt(limitCtrl.text),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      widget.onChanged();
                      await _load();
                    },
                    child: const Text('Simpan Pos Budget'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openLockDialog(BudgetPocketModel b) async {
    final ctrl = TextEditingController(
      text: b.lockedAmount > 0
          ? RupiahFormatter.format(b.lockedAmount, withPrefix: false)
          : RupiahFormatter.format(
              b.remainingAmount > 0 ? b.remainingAmount : 0,
              withPrefix: false,
            ),
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Kunci Saldo Virtual · ${b.categoryName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Saat ini terkunci: ${RupiahFormatter.format(b.lockedAmount)}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            RupiahInputField(
              controller: ctrl,
              label: 'Nominal Kunci Virtual (Isi 0 untuk Lepas)',
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          if (b.lockedAmount > 0)
            TextButton(
              onPressed: () async {
                await FinanceService.instance.adjustBudgetLock(
                  budgetId: b.id!,
                  newLockedAmount: 0,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
              },
              child: const Text('Lepas Kunci'),
            ),
          ElevatedButton(
            onPressed: () async {
              await FinanceService.instance.adjustBudgetLock(
                budgetId: b.id!,
                newLockedAmount: RupiahFormatter.parseInt(ctrl.text),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              await _load();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _openTransferLimitDialog() async {
    if (_budgets.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Minimal perlu 2 pos budget untuk memindahkan jatah'),
        ),
      );
      return;
    }
    int fromId = _budgets.first.id!;
    int toId = _budgets[1].id!;
    final amtCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Pindah Jatah Antar Pos'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: fromId,
                  decoration: const InputDecoration(labelText: 'Dari Pos'),
                  items: _budgets
                      .map((b) => DropdownMenuItem(
                            value: b.id,
                            child: Text(
                              '${b.categoryName} (Sisa ${RupiahFormatter.format(b.remainingAmount)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => fromId = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: toId,
                  decoration: const InputDecoration(labelText: 'Ke Pos Tujuan'),
                  items: _budgets
                      .map((b) => DropdownMenuItem(
                            value: b.id,
                            child: Text(
                              '${b.categoryName} (Limit ${RupiahFormatter.format(b.limitAmount)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => toId = v);
                  },
                ),
                const SizedBox(height: 12),
                RupiahInputField(
                  controller: amtCtrl,
                  label: 'Nominal Dipindahkan',
                  autofocus: true,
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
                final amt = RupiahFormatter.parseInt(amtCtrl.text);
                if (amt <= 0 || fromId == toId) return;
                await FinanceService.instance.transferBudgetLimit(
                  fromBudgetId: fromId,
                  toBudgetId: toId,
                  amount: amt,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                widget.onChanged();
                await _load();
              },
              child: const Text('Pindahkan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSweepDialog(int totalRemaining) async {
    final targets = await FinanceService.instance.getTargets();
    if (!mounted) return;
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Buat minimal 1 Target Tabungan atau Pos Dana Darurat dulu untuk Sweep sisa budget.',
          ),
        ),
      );
      return;
    }

    int targetId = targets.first.id!;
    final amtCtrl = TextEditingController(
      text: totalRemaining > 0
          ? RupiahFormatter.format(totalRemaining, withPrefix: false)
          : '',
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Sweep Sisa Budget ke Target'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: targetId,
                  decoration: const InputDecoration(
                    labelText: 'Tujuan Dana Darurat / Goal',
                  ),
                  items: targets
                      .map((t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              '${t.name} (${RupiahFormatter.format(t.currentAmount)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => targetId = v);
                  },
                ),
                const SizedBox(height: 12),
                RupiahInputField(
                  controller: amtCtrl,
                  label: 'Nominal Sweep',
                  autofocus: true,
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
                final amt = RupiahFormatter.parseInt(amtCtrl.text);
                if (amt <= 0) return;
                await FinanceService.instance.updateTargetAmount(
                  targetId: targetId,
                  deltaAmount: amt,
                  direction: 'deposit',
                  notes: 'Sweep Sisa Budget $_month/$_year',
                );
                if (ctx.mounted) Navigator.pop(ctx);
                widget.onChanged();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Sweep ${RupiahFormatter.format(amt)} berhasil masuk ke Target!',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Sweep Sekarang'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalLimit = _budgets.fold<int>(0, (s, b) => s + b.limitAmount);
    final totalSpent = _budgets.fold<int>(0, (s, b) => s + b.spentAmount);
    final totalLocked = _budgets.fold<int>(0, (s, b) => s + b.lockedAmount);
    final totalRemaining = totalLimit - totalSpent;
    final unallocatedCash =
        _usableOperational - (totalRemaining > 0 ? totalRemaining : 0);
    final periodLabel =
        DateFormat('MMMM yyyy', 'id_ID').format(DateTime(_year, _month, 1));

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontFamily: AppColors.fontFamily,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.titleText(context),
                      ),
                      children: const [
                        TextSpan(text: 'Budget '),
                        TextSpan(
                          text: 'Tracker',
                          style: TextStyle(color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    periodLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => _openAddBudget(),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Pos', style: TextStyle(fontSize: 12)),
              ),
            ],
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
          const SizedBox(height: 10),

          // Aksi Cepat Budget (50/30/20, Pindah Jatah, Sweep Sisa)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: _openSalaryCalculator,
                icon: const Icon(Icons.calculate_outlined, size: 15),
                label: const Text('Saran 50/30/20',
                    style: TextStyle(fontSize: 11.5)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: _openTransferLimitDialog,
                icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                label:
                    const Text('Pindah Jatah', style: TextStyle(fontSize: 11.5)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  foregroundColor: AppColors.income,
                  side: BorderSide(
                    color: AppColors.income.withValues(alpha: 0.45),
                  ),
                ),
                onPressed: () => _openSweepDialog(totalRemaining),
                icon: const Icon(Icons.bolt_rounded, size: 15),
                label: const Text('Sweep Sisa', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          const SizedBox(height: 12),

          FormulaInfoCard(
            title: 'Total Limit vs Terpakai',
            valueText:
                '${RupiahFormatter.format(totalSpent)} / ${RupiahFormatter.format(totalLimit)}',
            formulaText:
                'Sisa Jatah: ${RupiahFormatter.format(totalRemaining)}${totalLocked > 0 ? ' · Terkunci Virtual: ${RupiahFormatter.format(totalLocked)}' : ''}.',
            accentColor:
                totalRemaining < 0 ? AppColors.expense : AppColors.primary,
            icon: Icons.pie_chart_rounded,
          ),
          const SizedBox(height: 10),
          FormulaInfoCard(
            title: 'Kecukupan Saldo Nyata (Unallocated Cash)',
            valueText: RupiahFormatter.format(unallocatedCash),
            formulaText:
                'Rumus: Saldo Operasional (${RupiahFormatter.format(_usableOperational)}) − Sisa Pos Budget (${RupiahFormatter.format(totalRemaining > 0 ? totalRemaining : 0)}).',
            accentColor:
                unallocatedCash < 0 ? AppColors.warning : AppColors.income,
            icon: Icons.account_balance_wallet_outlined,
          ),

          // DETEKTOR PENGELUARAN DI LUAR POS BUDGET
          if (_unbudgeted.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.radar_rounded,
                          size: 18, color: AppColors.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pengeluaran di Luar Pos Budget (${_unbudgeted.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ..._unbudgeted.take(5).map((u) {
                    final catId = u['category_id'] as int;
                    final name = u['category_name'] as String;
                    final spent = (u['total_spent'] as num).round();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$name · ${RupiahFormatter.format(spent)}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _openAddBudget(
                              prefillCategoryId: catId,
                              prefillAmount: spent,
                            ),
                            child: const Text(
                              '+ Buat Pos',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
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

          const SizedBox(height: 16),
          Text(
            'Daftar Pos Budget (${_budgets.length})',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AppColors.titleText(context),
            ),
          ),
          const SizedBox(height: 8),
          if (_budgets.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Belum ada pos budget pada $periodLabel. AturDana tidak membuat angka tebakan otomatis—tekan "+ Pos" untuk menetapkan limit Anda.',
                  style: TextStyle(
                    color: AppColors.mutedText(context),
                    height: 1.4,
                  ),
                ),
              ),
            )
          else
            ..._budgets.map((b) {
              final isOver = b.remainingAmount < 0;
              final barColor = isOver
                  ? AppColors.expense
                  : (b.usageRatio >= 0.8
                      ? AppColors.warning
                      : AppColors.primary);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.categoryName ?? 'Kategori',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  if (b.lockedAmount > 0)
                                    Text(
                                      '🔒 Terkunci virtual: ${RupiahFormatter.format(b.lockedAmount)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.transfer,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                b.lockedAmount > 0
                                    ? Icons.lock_rounded
                                    : Icons.lock_open_rounded,
                                size: 18,
                                color: b.lockedAmount > 0
                                    ? AppColors.transfer
                                    : AppColors.textMuted,
                              ),
                              tooltip: 'Kunci / Lepas Dana Virtual',
                              onPressed: () => _openLockDialog(b),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _openAddBudget(edit: b),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                              onPressed: () async {
                                if (b.id != null) {
                                  await FinanceService.instance
                                      .deleteBudget(b.id!);
                                  widget.onChanged();
                                  await _load();
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: b.usageRatio.clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: AppColors.cardBorder(context),
                            valueColor: AlwaysStoppedAnimation(barColor),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Terpakai: ${RupiahFormatter.format(b.spentAmount)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.mutedText(context),
                              ),
                            ),
                            Text(
                              isOver
                                  ? 'Lebih: ${RupiahFormatter.format(b.remainingAmount.abs())}'
                                  : 'Sisa: ${RupiahFormatter.format(b.remainingAmount)}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: barColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _CalcRow extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;

  const _CalcRow(this.label, this.amount, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          Text(
            RupiahFormatter.format(amount),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
