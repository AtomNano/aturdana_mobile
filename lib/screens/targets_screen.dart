import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/rupiah_input_field.dart';

class TargetsScreen extends StatefulWidget {
  const TargetsScreen({super.key});

  @override
  State<TargetsScreen> createState() => _TargetsScreenState();
}

class _TargetsScreenState extends State<TargetsScreen> {
  List<TargetModel> _targets = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await FinanceService.instance.getTargets();
    if (mounted) {
      setState(() {
        _targets = list;
        _loading = false;
      });
    }
  }

  Future<void> _openCreateTarget() async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final currentCtrl = TextEditingController();
    String kind = 'saving';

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
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Buat Target Tabungan / Dana Darurat',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: kind,
                      decoration: const InputDecoration(labelText: 'Jenis Target'),
                      items: const [
                        DropdownMenuItem(value: 'saving', child: Text('Tabungan / Goal')),
                        DropdownMenuItem(value: 'emergency', child: Text('Pos Dana Darurat')),
                        DropdownMenuItem(value: 'plan', child: Text('Rencana Belanja')),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => kind = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Target',
                        hintText: 'Contoh: Dana Darurat 6 Bulan / Laptop Baru',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    RupiahInputField(
                      controller: targetCtrl,
                      label: 'Nominal Target',
                      validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
                    ),
                    const SizedBox(height: 12),
                    RupiahInputField(
                      controller: currentCtrl,
                      label: 'Sudah Terkumpul Saat Ini (Opsional)',
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        await FinanceService.instance.createTarget(
                          name: nameCtrl.text.trim(),
                          kind: kind,
                          targetAmount: RupiahFormatter.parseInt(targetCtrl.text),
                          currentAmount:
                              RupiahFormatter.parseInt(currentCtrl.text),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      },
                      child: const Text('Simpan Target'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAdjustDialog(TargetModel t, String direction) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(direction == 'deposit' ? 'Setor ke ${t.name}' : 'Tarik dari ${t.name}'),
        content: Form(
          key: formKey,
          child: RupiahInputField(
            controller: ctrl,
            label: 'Nominal',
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
              await FinanceService.instance.updateTargetAmount(
                targetId: t.id!,
                deltaAmount: RupiahFormatter.parseInt(ctrl.text),
                direction: direction,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tabungan & Dana Darurat')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateTarget,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Target'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _targets.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Belum ada target tabungan atau pos dana darurat. Tekan + Target untuk membuat.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.mutedText(context)),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  itemCount: _targets.length,
                  itemBuilder: (_, idx) {
                    final t = _targets[idx];
                    final pct = (t.progress * 100).toStringAsFixed(0);
                    final kindLabel = t.kind == 'emergency'
                        ? 'Dana Darurat'
                        : (t.kind == 'plan' ? 'Rencana Belanja' : 'Tabungan');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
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
                                      t.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.orangeSoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '$kindLabel · $pct%',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: t.progress,
                                  minHeight: 8,
                                  backgroundColor: AppColors.cardBorder(context),
                                  valueColor: const AlwaysStoppedAnimation(
                                    AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${RupiahFormatter.format(t.currentAmount)} / ${RupiahFormatter.format(t.targetAmount)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () =>
                                          _openAdjustDialog(t, 'deposit'),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('Setor'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () =>
                                          _openAdjustDialog(t, 'withdraw'),
                                      icon: const Icon(Icons.remove, size: 16),
                                      label: const Text('Tarik'),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: AppColors.textMuted,
                                    ),
                                    onPressed: () async {
                                      if (t.id != null) {
                                        await FinanceService.instance
                                            .deleteTarget(t.id!);
                                        await _load();
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
