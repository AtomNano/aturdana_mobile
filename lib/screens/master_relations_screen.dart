import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';

class MasterRelationsScreen extends StatefulWidget {
  final int initialTab; // 0 = Sumber Dana, 1 = Klien & Vendor

  const MasterRelationsScreen({super.key, this.initialTab = 0});

  @override
  State<MasterRelationsScreen> createState() => _MasterRelationsScreenState();
}

class _MasterRelationsScreenState extends State<MasterRelationsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<IncomeSourceModel> _sources = [];
  List<PersonModel> _people = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = await FinanceService.instance.getIncomeSources();
    final p = await FinanceService.instance.getPeople();
    if (mounted) {
      setState(() {
        _sources = s;
        _people = p;
        _loading = false;
      });
    }
  }

  Future<void> _openSourceForm({IncomeSourceModel? edit}) async {
    final nameCtrl = TextEditingController(text: edit?.name ?? '');
    final descCtrl = TextEditingController(text: edit?.description ?? '');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(edit == null ? 'Tambah Sumber Dana' : 'Edit Sumber Dana'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nama Sumber Dana',
                hintText: 'Contoh: Gaji Kantor / Proyek Web / Toko Online',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(
                labelText: 'Keterangan (Opsional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              if (edit != null && edit.id != null) {
                await FinanceService.instance.updateIncomeSource(
                  edit.id!,
                  nameCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                );
              } else {
                await FinanceService.instance.createIncomeSource(
                  nameCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
              await _load();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _openPersonForm({PersonModel? edit}) async {
    final nameCtrl = TextEditingController(text: edit?.name ?? '');
    final phoneCtrl = TextEditingController(text: edit?.phone ?? '');
    final notesCtrl = TextEditingController(text: edit?.notes ?? '');
    String role = edit?.role ?? 'personal';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title:
              Text(edit == null ? 'Tambah Klien / Vendor' : 'Edit Relasi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Nama'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Peran Relasi'),
                  items: const [
                    DropdownMenuItem(value: 'personal', child: Text('Personal')),
                    DropdownMenuItem(value: 'client', child: Text('Klien')),
                    DropdownMenuItem(value: 'vendor', child: Text('Vendor')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => role = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'No. HP / WhatsApp (Opsional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (Opsional)',
                  ),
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
                if (nameCtrl.text.trim().isEmpty) return;
                if (edit != null && edit.id != null) {
                  await FinanceService.instance.updatePerson(
                    id: edit.id!,
                    name: nameCtrl.text.trim(),
                    role: role,
                    phone: phoneCtrl.text.trim(),
                    notes: notesCtrl.text.trim(),
                  );
                } else {
                  await FinanceService.instance.createPerson(
                    name: nameCtrl.text.trim(),
                    role: role,
                    phone: phoneCtrl.text.trim(),
                    notes: notesCtrl.text.trim(),
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
              },
              child: const Text('Simpan'),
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
        title: const Text('Sumber Dana & Relasi'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: 'Sumber Dana (${_sources.length})'),
            Tab(text: 'Klien & Vendor (${_people.length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _tabCtrl.index == 0
            ? _openSourceForm()
            : _openPersonForm(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tambah'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                // Tab 1: Sumber Dana
                _sources.isEmpty
                    ? Center(
                        child: Text(
                          'Belum ada sumber dana. Tambahkan sumber penghasilan Anda.',
                          style: TextStyle(color: AppColors.mutedText(context)),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: _sources.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final s = _sources[i];
                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: AppColors.orangeSoft,
                                child: Icon(Icons.bolt_rounded,
                                    color: AppColors.primary, size: 19),
                              ),
                              title: Text(s.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: s.description.isNotEmpty
                                  ? Text(s.description)
                                  : null,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 19),
                                    onPressed: () => _openSourceForm(edit: s),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        size: 19, color: AppColors.textMuted),
                                    onPressed: () async {
                                      if (s.id != null) {
                                        await FinanceService.instance
                                            .deleteIncomeSource(s.id!);
                                        await _load();
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),

                // Tab 2: Klien & Vendor
                _people.isEmpty
                    ? Center(
                        child: Text(
                          'Belum ada kontak klien, vendor, atau relasi personal.',
                          style: TextStyle(color: AppColors.mutedText(context)),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: _people.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final p = _people[i];
                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: AppColors.orangeSoft,
                                child: Icon(Icons.person_outline,
                                    color: AppColors.primary, size: 19),
                              ),
                              title: Text(p.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${p.roleLabel}${p.phone.isNotEmpty ? ' · ${p.phone}' : ''}${p.notes.isNotEmpty ? ' · ${p.notes}' : ''}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 19),
                                    onPressed: () => _openPersonForm(edit: p),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        size: 19, color: AppColors.textMuted),
                                    onPressed: () async {
                                      if (p.id != null) {
                                        await FinanceService.instance
                                            .deletePerson(p.id!);
                                        await _load();
                                      }
                                    },
                                  ),
                                ],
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
