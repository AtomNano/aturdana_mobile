import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../data/services/smart_rule_service.dart';
import '../theme/app_theme.dart';

class SmartRulesScreen extends StatefulWidget {
  const SmartRulesScreen({super.key});

  @override
  State<SmartRulesScreen> createState() => _SmartRulesScreenState();
}

class _SmartRulesScreenState extends State<SmartRulesScreen> {
  List<SmartRuleModel> _rules = [];
  List<AccountModel> _accounts = [];
  List<CategoryModel> _expenseCats = [];
  List<CategoryModel> _incomeCats = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rules = await SmartRuleService.instance.getRules();
    final accounts = await FinanceService.instance.getAccounts();
    final expCats = await FinanceService.instance.getCategories(type: 'expense');
    final incCats = await FinanceService.instance.getCategories(type: 'income');
    if (!mounted) return;
    setState(() {
      _rules = rules;
      _accounts = accounts;
      _expenseCats = expCats;
      _incomeCats = incCats;
      _loading = false;
    });
  }

  Future<void> _openEditor({SmartRuleModel? existing}) async {
    final kwCtrl = TextEditingController(text: existing?.keyword ?? '');
    String direction = existing?.direction ?? 'expense';
    int? accountId = existing?.accountId;
    int? categoryId = existing?.categoryId;
    String bookType = existing?.bookType ?? '';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final cats = direction == 'income'
              ? _incomeCats
              : (direction == 'expense'
                  ? _expenseCats
                  : [..._expenseCats, ..._incomeCats]);
          if (categoryId != null && !cats.any((c) => c.id == categoryId)) {
            categoryId = null;
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing == null ? 'Tambah Aturan Pintar' : 'Edit Aturan Pintar',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(ctx),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Jika deskripsi mutasi PDF/CSV mengandung kata kunci ini, kategori & buku kas akan terisi otomatis.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedText(ctx),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: kwCtrl,
                    autofocus: existing == null,
                    decoration: const InputDecoration(
                      labelText: 'Kata Kunci Deskripsi (mis. KINANTAN, XL HOME, kost)',
                      prefixIcon: Icon(Icons.auto_awesome_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: direction,
                    decoration: const InputDecoration(labelText: 'Arah Transaksi'),
                    items: const [
                      DropdownMenuItem(value: 'expense', child: Text('Pengeluaran (Keluar)')),
                      DropdownMenuItem(value: 'income', child: Text('Pemasukan (Masuk)')),
                      DropdownMenuItem(value: 'any', child: Text('Semua Arah')),
                    ],
                    onChanged: (v) =>
                        setModalState(() => direction = v ?? 'expense'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: categoryId,
                    decoration: const InputDecoration(labelText: 'Kategori Otomatis'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('— Tidak ubah kategori —'),
                      ),
                      ...cats.map(
                        (c) => DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => categoryId = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: accountId,
                    decoration: const InputDecoration(labelText: 'Berlaku di Dompet'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Semua Dompet / Rekening'),
                      ),
                      ..._accounts.map(
                        (a) => DropdownMenuItem<int?>(
                          value: a.id,
                          child: Text(a.name, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => accountId = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: bookType,
                    decoration: const InputDecoration(labelText: 'Tag Buku Kas (Opsional)'),
                    items: const [
                      DropdownMenuItem(value: '', child: Text('Ikuti bawaan dompet')),
                      DropdownMenuItem(value: 'personal', child: Text('Pribadi')),
                      DropdownMenuItem(value: 'custodial', child: Text('Dana Kos / Titipan')),
                      DropdownMenuItem(value: 'business', child: Text('Buku Bisnis')),
                    ],
                    onChanged: (v) => setModalState(() => bookType = v ?? ''),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        if (kwCtrl.text.trim().isEmpty) return;
                        await SmartRuleService.instance.saveRule(
                          id: existing?.id,
                          keyword: kwCtrl.text.trim(),
                          accountId: accountId,
                          direction: direction,
                          categoryId: categoryId,
                          bookType: bookType.isEmpty ? null : bookType,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      },
                      icon: const Icon(Icons.save_rounded),
                      label: const Text('Simpan Aturan Pintar'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aturan Pintar (Auto-Kategori)'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Aturan Baru'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rules.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 48,
                          color: AppColors.primary.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Belum Ada Aturan Pintar',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.titleText(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Buat aturan seperti "KINANTAN → Bensin & BBM" atau "XL HOME → WiFi & Internet Rumah" agar import PDF/CSV bulan berikutnya langsung rapi otomatis.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.mutedText(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  itemCount: _rules.length,
                  itemBuilder: (ctx, idx) {
                    final r = _rules[idx];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        onTap: () => _openEditor(existing: r),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '"${r.keyword}"',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            Switch(
                              value: r.isActive,
                              onChanged: (v) async {
                                await SmartRuleService.instance
                                    .toggleRule(r.id!, v);
                                _load();
                              },
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (r.categoryName != null)
                                _ChipTag(
                                  '→ ${r.categoryName}',
                                  AppColors.primary,
                                ),
                              if (r.bookType != null && r.bookType!.isNotEmpty)
                                _ChipTag(
                                  r.bookType == 'custodial'
                                      ? 'Dana Kos/Titipan'
                                      : (r.bookType == 'business'
                                          ? 'Buku Bisnis'
                                          : 'Pribadi'),
                                  Colors.teal,
                                ),
                              _ChipTag(
                                r.accountName ?? 'Semua Dompet',
                                Colors.blueGrey,
                              ),
                            ],
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: AppColors.expense, size: 20),
                          onPressed: () async {
                            await SmartRuleService.instance.deleteRule(r.id!);
                            _load();
                          },
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

class _ChipTag extends StatelessWidget {
  final String label;
  final Color color;
  const _ChipTag(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
