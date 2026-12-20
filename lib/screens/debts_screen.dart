import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/rupiah_input_field.dart';

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<DebtReceivableModel> _debts = [];
  List<DebtReceivableModel> _receivables = [];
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
    final d = await FinanceService.instance.getDebtsOrReceivables('debt');
    final r = await FinanceService.instance.getDebtsOrReceivables('receivable');
    if (mounted) {
      setState(() {
        _debts = d;
        _receivables = r;
        _loading = false;
      });
    }
  }

  Future<void> _openCreate() async {
    final kind = _tabCtrl.index == 0 ? 'debt' : 'receivable';
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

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
                  kind == 'debt' ? 'Catat Hutang Baru' : 'Catat Piutang Baru',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: kind == 'debt'
                        ? 'Nama Pemberi Pinjaman / Lembaga'
                        : 'Nama Peminjam',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                RupiahInputField(
                  controller: amountCtrl,
                  label: 'Total Nominal',
                  validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (Opsional)',
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    await FinanceService.instance.createDebtOrReceivable(
                      kind: kind,
                      personName: nameCtrl.text.trim(),
                      totalAmount: RupiahFormatter.parseInt(amountCtrl.text),
                      notes: notesCtrl.text.trim(),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _load();
                  },
                  child: const Text('Simpan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPayment(DebtReceivableModel item) async {
    final ctrl = TextEditingController(
      text: RupiahFormatter.format(item.remainingAmount, withPrefix: false),
    );
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          item.kind == 'debt'
              ? 'Bayar Hutang ke ${item.personName}'
              : 'Terima Piutang dari ${item.personName}',
        ),
        content: Form(
          key: formKey,
          child: RupiahInputField(
            controller: ctrl,
            label: 'Nominal Pembayaran',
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
              await FinanceService.instance.payDebtOrReceivable(
                kind: item.kind,
                id: item.id!,
                paymentAmount: RupiahFormatter.parseInt(ctrl.text),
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

  Widget _buildList(List<DebtReceivableModel> list, String emptyLabel) {
    if (list.isEmpty) {
      return Center(
        child: Text(
          emptyLabel,
          style: TextStyle(color: AppColors.mutedText(context)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
      itemCount: list.length,
      itemBuilder: (_, idx) {
        final item = list[idx];
        final isPaid = item.status == 'paid';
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
                          item.personName,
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
                          color: isPaid
                              ? AppColors.income.withValues(alpha: 0.14)
                              : AppColors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isPaid ? 'Lunas' : 'Sisa ${RupiahFormatter.format(item.remainingAmount)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isPaid ? AppColors.income : AppColors.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Terbayar: ${RupiahFormatter.format(item.paidAmount)} dari ${RupiahFormatter.format(item.totalAmount)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                  if (item.notes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.notes,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (!isPaid)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _openPayment(item),
                            icon: const Icon(Icons.payments_outlined, size: 16),
                            label: Text(
                              item.kind == 'debt'
                                  ? 'Catat Bayar'
                                  : 'Catat Terima',
                            ),
                          ),
                        ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.textMuted,
                        ),
                        onPressed: () async {
                          if (item.id != null) {
                            await FinanceService.instance
                                .deleteDebtOrReceivable(item.kind, item.id!);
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hutang & Piutang'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(text: 'Hutang'),
            Tab(text: 'Piutang'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Catat'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _buildList(_debts, 'Belum ada catatan hutang.'),
                _buildList(_receivables, 'Belum ada catatan piutang.'),
              ],
            ),
    );
  }
}
