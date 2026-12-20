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
  final DateTime _period = DateTime.now();
  List<BudgetPocketModel> _budgets = [];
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
    final budgets = await FinanceService.instance.getBudgets(
      month: _period.month,
      year: _period.year,
    );
    final summary = await FinanceService.instance
        .getDashboardSummary(bookType: 'personal', referenceDate: _period);
    if (mounted) {
      setState(() {
        _budgets = budgets;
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
                _CalcRow('50% Kebutuhan Pokok', (salary * 0.5).round(), AppColors.primary),
                const SizedBox(height: 8),
                _CalcRow('30% Keinginan & Gaya Hidup', (salary * 0.3).round(), AppColors.warning),
                const SizedBox(height: 8),
                _CalcRow('20% Tabungan / Dana Darurat', (salary * 0.2).round(), AppColors.income),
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

  Future<void> _openAddBudget({BudgetPocketModel? edit}) async {
    final categories =
        await FinanceService.instance.getCategories(type: 'expense');
    if (!mounted || categories.isEmpty) return;

    int selectedCatId = edit?.categoryId ?? categories.first.id!;
    final limitCtrl = TextEditingController(
      text: edit != null
          ? RupiahFormatter.format(edit.limitAmount, withPrefix: false)
          : '',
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
                        month: _period.month,
                        year: _period.year,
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

  @override
  Widget build(BuildContext context) {
    final totalLimit = _budgets.fold<int>(0, (s, b) => s + b.limitAmount);
    final totalSpent = _budgets.fold<int>(0, (s, b) => s + b.spentAmount);
    final totalRemaining = totalLimit - totalSpent;
    final unallocatedCash =
        _usableOperational - (totalRemaining > 0 ? totalRemaining : 0);
    final monthName = DateFormat('MMMM yyyy', 'id_ID').format(_period);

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
                    monthName,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(40, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: _openSalaryCalculator,
                    icon: const Icon(Icons.calculate_outlined, size: 16),
                    label: const Text('50/30/20', style: TextStyle(fontSize: 11.5)),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(40, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => _openAddBudget(),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Pos', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          FormulaInfoCard(
            title: 'Total Limit vs Terpakai',
            valueText:
                '${RupiahFormatter.format(totalSpent)} / ${RupiahFormatter.format(totalLimit)}',
            formulaText:
                'Sisa Jatah: ${RupiahFormatter.format(totalRemaining)} (Total Limit - Pengeluaran kategori ber-budget di bulan ini).',
            accentColor:
                totalRemaining < 0 ? AppColors.expense : AppColors.primary,
            icon: Icons.pie_chart_rounded,
          ),
          const SizedBox(height: 10),
          FormulaInfoCard(
            title: 'Kecukupan Saldo Nyata (Unallocated Cash)',
            valueText: RupiahFormatter.format(unallocatedCash),
            formulaText:
                'Rumus: Saldo Operasional Siap Pakai (${RupiahFormatter.format(_usableOperational)}) - Sisa Pos Budget (${RupiahFormatter.format(totalRemaining > 0 ? totalRemaining : 0)}).',
            accentColor:
                unallocatedCash < 0 ? AppColors.warning : AppColors.income,
            icon: Icons.account_balance_wallet_outlined,
          ),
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
                  'Belum ada pos budget bulan ini. AturDana tidak membuat angka tebakan otomatis—silakan tekan "+ Pos" untuk menetapkan limit sesuai kebutuhan Anda.',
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
                              child: Text(
                                b.categoryName ?? 'Kategori',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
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
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          Text(
            RupiahFormatter.format(amount),
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
