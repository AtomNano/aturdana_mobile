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
  int _monthlyLivingCost = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await FinanceService.instance.getTargets(kind: 'emergency');
    final living = await LocalAuthService.getMonthlyLivingCost();
    if (mounted) {
      setState(() {
        _items = items;
        _monthlyLivingCost = living;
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

  Future<void> _sweepOrAddEmergency() async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Setor / Sweep ke Dana Darurat'),
        content: Form(
          key: formKey,
          child: RupiahInputField(
            controller: ctrl,
            label: 'Nominal Setoran',
            autofocus: true,
            validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final amount = RupiahFormatter.parseInt(ctrl.text);
              if (_items.isEmpty) {
                final target6 = _monthlyLivingCost > 0
                    ? _monthlyLivingCost * 6
                    : amount * 6;
                await FinanceService.instance.createTarget(
                  name: 'Pos Dana Darurat Utama',
                  kind: 'emergency',
                  targetAmount: target6,
                  currentAmount: amount,
                );
              } else {
                await FinanceService.instance.updateTargetAmount(
                  targetId: _items.first.id!,
                  deltaAmount: amount,
                  direction: 'deposit',
                  notes: 'Sweep Dana Darurat',
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
              await _load();
            },
            child: const Text('Setor Sekarang'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalEf = _items.fold<int>(0, (s, t) => s + t.currentAmount);
    final idealTarget = _monthlyLivingCost * 6;
    final monthsCovered =
        _monthlyLivingCost > 0 ? totalEf / _monthlyLivingCost : 0.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Pos Dana Darurat')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FormulaInfoCard(
                  title: 'Barometer Ketahanan Dana Darurat',
                  valueText: _monthlyLivingCost > 0
                      ? '${monthsCovered.toStringAsFixed(1)} Bulan'
                      : RupiahFormatter.format(totalEf),
                  formulaText: _monthlyLivingCost > 0
                      ? 'Rumus: Total Dana Darurat (${RupiahFormatter.format(totalEf)}) ÷ Biaya Hidup Bulanan (${RupiahFormatter.format(_monthlyLivingCost)}). Target ideal 6 bulan = ${RupiahFormatter.format(idealTarget)}.'
                      : 'Atur Biaya Hidup Bulanan Anda di bawah ini agar barometer ketahanan bulan dihitung secara transparan.',
                  accentColor: monthsCovered >= 6
                      ? AppColors.income
                      : (monthsCovered >= 3
                          ? AppColors.primary
                          : AppColors.warning),
                  icon: Icons.shield_rounded,
                ),
                const SizedBox(height: 12),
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
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _sweepOrAddEmergency,
                  icon: const Icon(Icons.bolt_rounded),
                  label: const Text('Sweep Sisa Uang / Setor Dana Darurat'),
                ),
              ],
            ),
    );
  }
}
