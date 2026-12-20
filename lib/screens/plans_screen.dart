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

class _PlansScreenState extends State<PlansScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<TargetModel> _activePlans = [];
  List<TargetModel> _completedPlans = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final active = await FinanceService.instance
        .getTargets(kind: 'plan', status: 'active');
    final completed = await FinanceService.instance
        .getTargets(kind: 'plan', status: 'completed');
    if (mounted) {
      setState(() {
        _activePlans = active;
        _completedPlans = completed;
        _loading = false;
      });
    }
  }

  Future<void> _openPlanForm({TargetModel? edit}) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: edit?.name ?? '');
    final targetCtrl = TextEditingController(
      text: edit != null
          ? RupiahFormatter.format(edit.targetAmount, withPrefix: false)
          : '',
    );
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
                Text(
                  edit == null ? 'Tambah Rencana Belanja' : 'Ubah Rencana Belanja',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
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
                if (edit == null) ...[
                  const SizedBox(height: 12),
                  RupiahInputField(
                    controller: currentCtrl,
                    label: 'Dana Sudah Disiapkan (Opsional)',
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    if (edit != null && edit.id != null) {
                      await FinanceService.instance.updateTarget(
                        id: edit.id!,
                        name: nameCtrl.text.trim(),
                        targetAmount: RupiahFormatter.parseInt(targetCtrl.text),
                      );
                    } else {
                      await FinanceService.instance.createTarget(
                        name: nameCtrl.text.trim(),
                        kind: 'plan',
                        targetAmount: RupiahFormatter.parseInt(targetCtrl.text),
                        currentAmount:
                            RupiahFormatter.parseInt(currentCtrl.text),
                      );
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _load();
                  },
                  child: Text(edit == null
                      ? 'Simpan Rencana Belanja'
                      : 'Simpan Perubahan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDepositDialog(TargetModel plan) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Isi Dana · ${plan.name}'),
        content: Form(
          key: formKey,
          child: RupiahInputField(
            controller: ctrl,
            label: 'Nominal Tambahan Dana',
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
                targetId: plan.id!,
                deltaAmount: RupiahFormatter.parseInt(ctrl.text),
                direction: 'deposit',
                notes: 'Isi dana rencana belanja',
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

  Future<void> _openSimulationDialog() async {
    final totalRemaining =
        _activePlans.fold<int>(0, (s, p) => s + p.remainingAmount);
    final saveCtrl = TextEditingController();
    int perMonth = 0;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final months =
              perMonth > 0 ? (totalRemaining / perMonth).ceil() : 0;
          return AlertDialog(
            title: const Text('Simulasi Prediksi Menabung'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total sisa kebutuhan semua rencana aktif: ${RupiahFormatter.format(totalRemaining)}',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                RupiahInputField(
                  controller: saveCtrl,
                  label: 'Kemampuan Menabung / Bulan',
                  autofocus: true,
                  onChangedValue: (v) => setDialogState(() => perMonth = v),
                ),
                const SizedBox(height: 12),
                if (perMonth > 0)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.orangeSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      totalRemaining == 0
                          ? 'Semua rencana belanja sudah tercukupi!'
                          : 'Estimasi seluruh rencana terbeli dalam ± $months bulan.',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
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
                  decoration:
                      const InputDecoration(labelText: 'Bayar dari Dompet'),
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
      appBar: AppBar(
        title: const Text('Rencana Belanja'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calculate_outlined,
                color: AppColors.primary),
            tooltip: 'Simulasi Prediksi Menabung',
            onPressed: _openSimulationDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: 'Aktif (${_activePlans.length})'),
            Tab(text: 'Selesai (${_completedPlans.length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openPlanForm(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Rencana'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                // Tab 1: Aktif
                _activePlans.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Belum ada rencana belanja aktif. Catat wishlist agar tidak impulsif.',
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(color: AppColors.mutedText(context)),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: _activePlans.length,
                        itemBuilder: (_, idx) {
                          final p = _activePlans[idx];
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
                                        valueColor:
                                            const AlwaysStoppedAnimation(
                                                AppColors.primary),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Terkumpul ${RupiahFormatter.format(p.currentAmount)} / ${RupiahFormatter.format(p.targetAmount)}',
                                      style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 36),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10),
                                          ),
                                          onPressed: () =>
                                              _openDepositDialog(p),
                                          icon: const Icon(Icons.add, size: 15),
                                          label: const Text('Isi Dana',
                                              style: TextStyle(fontSize: 12)),
                                        ),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            minimumSize: const Size(0, 36),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12),
                                          ),
                                          onPressed: () =>
                                              _openRealizeDialog(p),
                                          icon: const Icon(
                                              Icons.shopping_cart_checkout,
                                              size: 15),
                                          label: const Text('Realisasi',
                                              style: TextStyle(fontSize: 12)),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.edit_outlined,
                                              size: 19),
                                          onPressed: () =>
                                              _openPlanForm(edit: p),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline,
                                              size: 19,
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

                // Tab 2: Selesai (Terealisasi)
                _completedPlans.isEmpty
                    ? Center(
                        child: Text(
                          'Belum ada rencana belanja yang terealisasi.',
                          style: TextStyle(color: AppColors.mutedText(context)),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: _completedPlans.length,
                        itemBuilder: (_, idx) {
                          final p = _completedPlans[idx];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: AppColors.incomeBg,
                                  child: Icon(Icons.check_rounded,
                                      color: AppColors.income),
                                ),
                                title: Text(p.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                  'Terealisasi · Harga aktual ${RupiahFormatter.format(p.currentAmount)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
