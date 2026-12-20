import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/rupiah_input_field.dart';

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  List<TargetModel> _plans = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await FinanceService.instance.getTargets(kind: 'plan');
    if (mounted) {
      setState(() {
        _plans = list;
        _loading = false;
      });
    }
  }

  Future<void> _openCreatePlan() async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final currentCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: AppColors.cardBg(ctx),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tambah Rencana Belanja',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Barang / Rencana',
                    hintText: 'Contoh: Helm Baru / SSD 1TB / Sepatu Kerja',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                RupiahInputField(
                  controller: targetCtrl,
                  label: 'Perkiraan Harga',
                  validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
                ),
                const SizedBox(height: 12),
                RupiahInputField(
                  controller: currentCtrl,
                  label: 'Dana Sudah Disiapkan (Opsional)',
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    await FinanceService.instance.createTarget(
                      name: nameCtrl.text.trim(),
                      kind: 'plan',
                      targetAmount: RupiahFormatter.parseInt(targetCtrl.text),
                      currentAmount: RupiahFormatter.parseInt(currentCtrl.text),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _load();
                  },
                  child: const Text('Simpan Rencana Belanja'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openRealizeDialog(TargetModel plan) async {
    final accounts = await FinanceService.instance.getAccounts();
    final cats = await FinanceService.instance.getCategories(type: 'expense');
    if (!mounted || accounts.isEmpty) return;

    int accountId = accounts.first.id!;
    int? categoryId = cats.isNotEmpty ? cats.first.id : null;
    final actualCtrl = TextEditingController(
      text: RupiahFormatter.format(plan.targetAmount, withPrefix: false),
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Realisasi Beli · ${plan.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RupiahInputField(
                  controller: actualCtrl,
                  label: 'Harga Aktual Dibayar',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: accountId,
                  decoration: const InputDecoration(labelText: 'Bayar dari Dompet'),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} (${RupiahFormatter.format(a.balance)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => accountId = v);
                  },
                ),
                const SizedBox(height: 12),
                if (cats.isNotEmpty)
                  DropdownButtonFormField<int>(
                    initialValue: categoryId,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: cats
                        .map((c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(c.name),
                            ))
                        .toList(),
                    onChanged: (v) => setModalState(() => categoryId = v),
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
                final amount = RupiahFormatter.parseInt(actualCtrl.text);
                if (amount <= 0) return;
                await FinanceService.instance.realizeShoppingPlan(
                  plan: plan,
                  accountId: accountId,
                  actualAmount: amount,
                  categoryId: categoryId,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
              },
              child: const Text('Realisasikan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rencana Belanja')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreatePlan,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Rencana'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _plans.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Belum ada rencana belanja. Catat wishlist barang agar tidak impulsif, lalu klik Realisasi saat sudah terbeli.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.mutedText(context)),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  itemCount: _plans.length,
                  itemBuilder: (_, idx) {
                    final p = _plans[idx];
                    final pct = (p.progress * 100).round();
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
                                      p.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '$pct%',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: p.progress,
                                  minHeight: 7,
                                  backgroundColor:
                                      AppColors.cardBorder(context),
                                  valueColor: const AlwaysStoppedAnimation(
                                      AppColors.primary),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Terkumpul ${RupiahFormatter.format(p.currentAmount)} / ${RupiahFormatter.format(p.targetAmount)}',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        minimumSize: const Size.fromHeight(40),
                                      ),
                                      onPressed: () => _openRealizeDialog(p),
                                      icon: const Icon(
                                          Icons.shopping_cart_checkout,
                                          size: 16),
                                      label: const Text('Realisasi Beli'),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        color: AppColors.textMuted),
                                    onPressed: () async {
                                      if (p.id != null) {
                                        await FinanceService.instance
                                            .deleteTarget(p.id!);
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
