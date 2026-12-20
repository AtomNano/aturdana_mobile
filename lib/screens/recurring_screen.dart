import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/rupiah_input_field.dart';

class RecurringScreen extends StatefulWidget {
  const RecurringScreen({super.key});

  @override
  State<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends State<RecurringScreen> {
  List<RecurringItemModel> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await FinanceService.instance
        .getRecurringItems(includeInactive: true);
    if (mounted) {
      setState(() {
        _items = list;
        _loading = false;
      });
    }
  }

  Future<void> _openCreate({RecurringItemModel? edit}) async {
    final accounts = await FinanceService.instance.getAccounts();
    final categories =
        await FinanceService.instance.getCategories(type: edit?.type ?? 'expense');
    if (!mounted || accounts.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tambahkan dompet terlebih dahulu')),
        );
      }
      return;
    }

    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(text: edit?.title ?? '');
    final amountCtrl = TextEditingController(
      text: edit != null
          ? RupiahFormatter.format(edit.amount, withPrefix: false)
          : '',
    );
    int accountId = edit?.accountId ?? accounts.first.id!;
    int? categoryId =
        edit?.categoryId ?? (categories.isNotEmpty ? categories.first.id : null);
    int dayOfMonth = edit?.dayOfMonth ?? DateTime.now().day.clamp(1, 28);
    String type = edit?.type ?? 'expense';
    bool isActive = edit?.isActive ?? true;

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
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      edit == null
                          ? 'Tambah Jadwal Rutin Bulanan'
                          : 'Ubah Jadwal Rutin',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Tagihan / Jadwal',
                        hintText: 'Contoh: WiFi IndiHome / Bayar Kos / Listrik',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    RupiahInputField(
                      controller: amountCtrl,
                      label: 'Nominal Rutin',
                      validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: type,
                            decoration:
                                const InputDecoration(labelText: 'Jenis'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'expense', child: Text('Pengeluaran')),
                              DropdownMenuItem(
                                  value: 'income', child: Text('Pemasukan')),
                            ],
                            onChanged: (v) {
                              if (v != null) setModalState(() => type = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: dayOfMonth,
                            decoration: const InputDecoration(
                                labelText: 'Setiap Tgl'),
                            items: List.generate(
                              28,
                              (i) => DropdownMenuItem(
                                value: i + 1,
                                child: Text('Tanggal ${i + 1}'),
                              ),
                            ),
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => dayOfMonth = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: accountId,
                      decoration: const InputDecoration(labelText: 'Dompet'),
                      items: accounts
                          .map((a) => DropdownMenuItem(
                                value: a.id,
                                child: Text(a.name),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => accountId = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    if (categories.isNotEmpty)
                      DropdownButtonFormField<int>(
                        initialValue: categoryId,
                        decoration:
                            const InputDecoration(labelText: 'Kategori'),
                        items: categories
                            .map((c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text(c.name),
                                ))
                            .toList(),
                        onChanged: (v) => setModalState(() => categoryId = v),
                      ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        if (edit != null && edit.id != null) {
                          await FinanceService.instance.updateRecurringItem(
                            id: edit.id!,
                            title: titleCtrl.text.trim(),
                            type: type,
                            amount: RupiahFormatter.parseInt(amountCtrl.text),
                            accountId: accountId,
                            categoryId: categoryId,
                            dayOfMonth: dayOfMonth,
                            isActive: isActive,
                          );
                        } else {
                          await FinanceService.instance.createRecurringItem(
                            title: titleCtrl.text.trim(),
                            type: type,
                            amount: RupiahFormatter.parseInt(amountCtrl.text),
                            accountId: accountId,
                            categoryId: categoryId,
                            dayOfMonth: dayOfMonth,
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      },
                      child: Text(edit == null
                          ? 'Simpan Jadwal Rutin'
                          : 'Simpan Perubahan'),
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

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Jadwal Rutin')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Jadwal'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Belum ada jadwal rutin. Tambahkan tagihan bulanan (Listrik, WiFi, Kos, dll.) agar muncul pengingat H-3 di Dashboard.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.mutedText(context)),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  itemCount: _items.length,
                  itemBuilder: (_, idx) {
                    final r = _items[idx];
                    final done = r.isExecutedThisMonth(now);
                    final days = r.daysUntilDue(now);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(14),
                          title: Text(
                            r.title,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${RupiahFormatter.format(r.amount)} · Setiap tgl ${r.dayOfMonth}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                                Text(
                                  '${r.accountName ?? '-'} · ${done ? 'Sudah dicatat bulan ini ✓' : (days <= 0 ? 'Jatuh tempo / terlambat' : 'H-$days lagi')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: done
                                        ? AppColors.income
                                        : AppColors.mutedText(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!done && r.isActive)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(62, 34),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                  ),
                                  onPressed: () async {
                                    await FinanceService.instance
                                        .executeRecurringItem(r);
                                    await _load();
                                  },
                                  child: const Text('Catat',
                                      style: TextStyle(fontSize: 12)),
                                ),
                              IconButton(
                                icon: Icon(
                                  r.isActive
                                      ? Icons.pause_circle_outline_rounded
                                      : Icons.play_circle_outline_rounded,
                                  size: 20,
                                  color: r.isActive
                                      ? AppColors.warning
                                      : AppColors.income,
                                ),
                                tooltip: r.isActive ? 'Jeda' : 'Aktifkan',
                                onPressed: () async {
                                  if (r.id != null) {
                                    await FinanceService.instance
                                        .toggleRecurringActive(
                                            r.id!, !r.isActive);
                                    await _load();
                                  }
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 19),
                                tooltip: 'Edit',
                                onPressed: () => _openCreate(edit: r),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    size: 19, color: AppColors.textMuted),
                                onPressed: () async {
                                  if (r.id != null) {
                                    await FinanceService.instance
                                        .deleteRecurringItem(r.id!);
                                    await _load();
                                  }
                                },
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
