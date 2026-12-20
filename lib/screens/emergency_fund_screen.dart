import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../data/services/local_auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/formula_info_card.dart';
import '../widgets/rupiah_input_field.dart';

class EmergencyFundScreen extends StatefulWidget {
  const EmergencyFundScreen({super.key});

  @override
  State<EmergencyFundScreen> createState() => _EmergencyFundScreenState();
}

class _EmergencyFundScreenState extends State<EmergencyFundScreen> {
  List<TargetModel> _items = [];
  List<TargetTransactionModel> _history = [];
  int _monthlyLivingCost = 0;
  int _targetMonths = 6;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await FinanceService.instance.getTargets(kind: 'emergency');
    final living = await LocalAuthService.getMonthlyLivingCost();
    final months = await LocalAuthService.getEmergencyTargetMonths();
    List<TargetTransactionModel> hist = [];
    if (items.isNotEmpty && items.first.id != null) {
      hist = await FinanceService.instance.getTargetTransactions(items.first.id!);
    }
    if (mounted) {
      setState(() {
        _items = items;
        _history = hist;
        _monthlyLivingCost = living;
        _targetMonths = months;
        _loading = false;
      });
    }
  }

  Future<void> _editLivingCost() async {
    final ctrl = TextEditingController(
      text: _monthlyLivingCost > 0
          ? RupiahFormatter.format(_monthlyLivingCost, withPrefix: false)
          : '',
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Biaya Hidup Bulanan'),
        content: RupiahInputField(
          controller: ctrl,
          label: 'Pengeluaran Wajib per Bulan',
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              await LocalAuthService.setMonthlyLivingCost(
                RupiahFormatter.parseInt(ctrl.text),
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

  Future<void> _openAdjust(String direction) async {
    final accounts = await FinanceService.instance.getAccounts();
    if (!mounted) return;
    final ctrl = TextEditingController();
    final noteCtrl = TextEditingController(
      text: direction == 'deposit'
          ? 'Sweep / Setor Dana Darurat'
          : 'Penarikan Dana Darurat',
    );
    final formKey = GlobalKey<FormState>();
    int? linkedAccountId;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(direction == 'deposit'
              ? 'Setor / Sweep Dana Darurat'
              : 'Tarik Dana Darurat'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RupiahInputField(
                    controller: ctrl,
                    label: 'Nominal',
                    autofocus: true,
                    validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    initialValue: linkedAccountId,
                    decoration: InputDecoration(
                      labelText: direction == 'deposit'
                          ? 'Potong dari Dompet (Opsional)'
                          : 'Masukkan ke Dompet (Opsional)',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Catat Pos Darurat Saja'),
                      ),
                      ...accounts.map((a) => DropdownMenuItem<int?>(
                            value: a.id,
                            child: Text(
                              '${a.name} (${RupiahFormatter.format(a.balance)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          )),
                    ],
                    onChanged: (v) => setDialogState(() => linkedAccountId = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Catatan'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    direction == 'withdraw' ? AppColors.expense : AppColors.primary,
              ),
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final amount = RupiahFormatter.parseInt(ctrl.text);
                if (_items.isEmpty) {
                  if (direction == 'withdraw') return;
                  final target = _monthlyLivingCost > 0
                      ? _monthlyLivingCost * _targetMonths
                      : amount * _targetMonths;
                  final newId = await FinanceService.instance.createTarget(
                    name: 'Pos Dana Darurat Utama',
                    kind: 'emergency',
                    targetAmount: target,
                    currentAmount: 0,
                  );
                  await FinanceService.instance.updateTargetAmount(
                    targetId: newId,
                    deltaAmount: amount,
                    direction: 'deposit',
                    linkedAccountId: linkedAccountId,
                    notes: noteCtrl.text.trim(),
                  );
                } else {
                  await FinanceService.instance.updateTargetAmount(
                    targetId: _items.first.id!,
                    deltaAmount: amount,
                    direction: direction,
                    linkedAccountId: linkedAccountId,
                    notes: noteCtrl.text.trim(),
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
              },
              child: Text(direction == 'deposit' ? 'Setor' : 'Tarik'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalEf = _items.fold<int>(0, (s, t) => s + t.currentAmount);
    final idealTarget = _monthlyLivingCost * _targetMonths;
    final monthsCovered =
        _monthlyLivingCost > 0 ? totalEf / _monthlyLivingCost : 0.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Pos Dana Darurat')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              children: [
                FormulaInfoCard(
                  title: 'Barometer Ketahanan Dana Darurat',
                  valueText: _monthlyLivingCost > 0
                      ? '${monthsCovered.toStringAsFixed(1)} / $_targetMonths Bulan'
                      : RupiahFormatter.format(totalEf),
                  formulaText: _monthlyLivingCost > 0
                      ? 'Total Dana Darurat (${RupiahFormatter.format(totalEf)}) ÷ Biaya Hidup (${RupiahFormatter.format(_monthlyLivingCost)}). Target $_targetMonths bln = ${RupiahFormatter.format(idealTarget)}.'
                      : 'Atur Biaya Hidup Bulanan di bawah ini agar barometer ketahanan bulan dihitung transparan.',
                  accentColor: monthsCovered >= _targetMonths
                      ? AppColors.income
                      : (monthsCovered >= (_targetMonths / 2)
                          ? AppColors.primary
                          : AppColors.warning),
                  icon: Icons.shield_rounded,
                ),
                const SizedBox(height: 12),

                // Standar Rekomendasi Ketahanan (3 / 6 / 9 / 12 Bulan)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Standar Profil Ketahanan',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final opt in [
                              (3, '3 Bln (Lajang)'),
                              (6, '6 Bln (Standar)'),
                              (9, '9 Bln (Menikah)'),
                              (12, '12 Bln (Bisnis)'),
                            ])
                              ChoiceChip(
                                label: Text(opt.$2),
                                selected: _targetMonths == opt.$1,
                                onSelected: (_) async {
                                  await LocalAuthService
                                      .setEmergencyTargetMonths(opt.$1);
                                  await _load();
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                Card(
                  child: ListTile(
                    leading: const Icon(Icons.calculate_outlined,
                        color: AppColors.primary),
                    title: const Text(
                      'Biaya Hidup Bulanan',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      _monthlyLivingCost > 0
                          ? RupiahFormatter.format(_monthlyLivingCost)
                          : 'Belum diatur (ketuk untuk mengisi)',
                    ),
                    trailing: TextButton(
                      onPressed: _editLivingCost,
                      child: const Text('Atur'),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _openAdjust('deposit'),
                        icon: const Icon(Icons.bolt_rounded, size: 18),
                        label: const Text('Setor / Sweep'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.expense,
                          side: BorderSide(
                            color: AppColors.expense.withValues(alpha: 0.45),
                          ),
                        ),
                        onPressed:
                            totalEf <= 0 ? null : () => _openAdjust('withdraw'),
                        icon: const Icon(Icons.remove_circle_outline, size: 18),
                        label: const Text('Tarik Dana'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Text(
                  'Riwayat Mutasi Dana Darurat (${_history.length})',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.titleText(context),
                  ),
                ),
                const SizedBox(height: 8),
                if (_history.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'Belum ada riwayat setor/tarik dana darurat.',
                        style: TextStyle(color: AppColors.mutedText(context)),
                      ),
                    ),
                  )
                else
                  Card(
                    child: Column(
                      children: _history.map((h) {
                        final isDep = h.direction == 'deposit';
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            isDep
                                ? Icons.south_west_rounded
                                : Icons.north_east_rounded,
                            color: isDep ? AppColors.income : AppColors.expense,
                            size: 18,
                          ),
                          title: Text(
                            h.notes.isNotEmpty
                                ? h.notes
                                : (isDep ? 'Setoran' : 'Penarikan'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          subtitle: Text(h.date,
                              style: const TextStyle(fontSize: 11.5)),
                          trailing: Text(
                            '${isDep ? '+' : '-'}${RupiahFormatter.format(h.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color:
                                  isDep ? AppColors.income : AppColors.expense,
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
