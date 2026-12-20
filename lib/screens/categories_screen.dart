import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<CategoryModel> _expenseCats = [];
  List<CategoryModel> _incomeCats = [];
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
    final exp = await FinanceService.instance.getCategories(type: 'expense');
    final inc = await FinanceService.instance.getCategories(type: 'income');
    if (mounted) {
      setState(() {
        _expenseCats = exp;
        _incomeCats = inc;
        _loading = false;
      });
    }
  }

  Future<void> _openAdd() async {
    final type = _tabCtrl.index == 0 ? 'expense' : 'income';
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(type == 'expense'
            ? 'Tambah Kategori Pengeluaran'
            : 'Tambah Kategori Pemasukan'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nama Kategori Spesifik',
            hintText: 'Contoh: Parkir / Laundry / Bonus Proyek',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              await FinanceService.instance.createCategory(
                name: ctrl.text.trim(),
                type: type,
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

  Future<void> _openEdit(CategoryModel c) async {
    final ctrl = TextEditingController(text: c.name);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Nama Kategori'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nama Kategori'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty || c.id == null) return;
              await FinanceService.instance
                  .updateCategory(c.id!, ctrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              await _load();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<CategoryModel> list) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final c = list[idx];
        return Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: AppColors.orangeSoft,
              child: Icon(Icons.label_outline,
                  size: 18, color: AppColors.primary),
            ),
            title: Text(c.name,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  tooltip: 'Ubah Nama',
                  onPressed: () => _openEdit(c),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline,
                      size: 20, color: AppColors.textMuted),
                  onPressed: () async {
                    if (c.id != null) {
                      await FinanceService.instance.deleteCategory(c.id!);
                      await _load();
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kategori Transaksi'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: 'Pengeluaran (${_expenseCats.length})'),
            Tab(text: 'Pemasukan (${_incomeCats.length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Kategori'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _buildList(_expenseCats),
                _buildList(_incomeCats),
              ],
            ),
    );
  }
}
