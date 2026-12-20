import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/formula_info_card.dart';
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
    _tabCtrl = TabController(length: 3, vsync: this);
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

  Future<void> _openForm({
    required String kind,
    DebtReceivableModel? edit,
  }) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: edit?.personName ?? '');
    final amountCtrl = TextEditingController(
      text: edit != null
          ? RupiahFormatter.format(edit.totalAmount, withPrefix: false)
          : '',
    );
    final notesCtrl = TextEditingController(text: edit?.notes ?? '');
    DateTime? dueDate =
        edit?.dueDate != null ? DateTime.tryParse(edit!.dueDate!) : null;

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
                      edit != null
                          ? (kind == 'debt' ? 'Ubah Hutang' : 'Ubah Piutang')
                          : (kind == 'debt'
                              ? 'Catat Hutang Baru'
                              : 'Catat Piutang Baru'),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: kind == 'debt'
                            ? 'Nama Pemberi Pinjaman / PayLater'
                            : 'Nama Peminjam / Klien',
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
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: dueDate ??
                              DateTime.now().add(const Duration(days: 30)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2040),
                        );
                        if (picked != null) {
                          setModalState(() => dueDate = picked);
                        }
                      },
                      icon: const Icon(Icons.event_outlined, size: 17),
                      label: Text(
                        dueDate == null
                            ? 'Pilih Tanggal Jatuh Tempo (Opsional)'
                            : 'Jatuh Tempo: ${DateFormat('dd MMM yyyy', 'id_ID').format(dueDate!)}',
                      ),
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
                        final dueStr = dueDate != null
                            ? DateFormat('yyyy-MM-dd').format(dueDate!)
                            : null;
                        if (edit != null && edit.id != null) {
                          await FinanceService.instance.updateDebtOrReceivable(
                            kind: kind,
                            id: edit.id!,
                            personName: nameCtrl.text.trim(),
                            totalAmount:
                                RupiahFormatter.parseInt(amountCtrl.text),
                            dueDate: dueStr,
                            notes: notesCtrl.text.trim(),
                          );
                        } else {
                          await FinanceService.instance.createDebtOrReceivable(
                            kind: kind,
                            personName: nameCtrl.text.trim(),
                            totalAmount:
                                RupiahFormatter.parseInt(amountCtrl.text),
                            dueDate: dueStr,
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
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPayment(DebtReceivableModel item) async {
    final accounts = await FinanceService.instance.getAccounts();
    if (!mounted) return;
    final ctrl = TextEditingController(
      text: RupiahFormatter.format(item.remainingAmount, withPrefix: false),
    );
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    int? linkedAccountId;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            item.kind == 'debt'
                ? 'Bayar Hutang ke ${item.personName}'
                : 'Terima Piutang dari ${item.personName}',
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RupiahInputField(
                    controller: ctrl,
                    label: 'Nominal Pembayaran',
                    autofocus: true,
                    validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    initialValue: linkedAccountId,
                    decoration: InputDecoration(
                      labelText: item.kind == 'debt'
                          ? 'Potong dari Dompet (Opsional)'
                          : 'Masukkan ke Dompet (Opsional)',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Catat Pelunasan Saja'),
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
                    decoration: const InputDecoration(
                      labelText: 'Catatan (Opsional)',
                    ),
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
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                await FinanceService.instance.payDebtOrReceivable(
                  kind: item.kind,
                  id: item.id!,
                  paymentAmount: RupiahFormatter.parseInt(ctrl.text),
                  linkedAccountId: linkedAccountId,
                  notes: noteCtrl.text.trim(),
                );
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

  Future<void> _openPaymentHistory(DebtReceivableModel item) async {
    final history =
        await FinanceService.instance.getDebtPayments(item.kind, item.id!);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: AppColors.cardBg(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Riwayat Cicilan · ${item.personName}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            if (history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Belum ada riwayat pembayaran cicilan.',
                  style: TextStyle(color: AppColors.mutedText(ctx)),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = history[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        RupiahFormatter.format(p.amount),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '${p.date}${p.notes.isNotEmpty ? ' · ${p.notes}' : ''}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          await FinanceService.instance.voidDebtPayment(p);
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _load();
                        },
                        child: const Text(
                          'Batalkan',
                          style: TextStyle(
                            color: AppColors.expense,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Map<String, int> _computeAging(List<DebtReceivableModel> list) {
    final buckets = {
      'Belum Jatuh Tempo': 0,
      'Terlambat 1–30 hr': 0,
      'Terlambat 31–60 hr': 0,
      'Terlambat 61–90 hr': 0,
      'Terlambat >90 hr': 0,
    };
    final now = DateTime.now();
    for (final item in list) {
      if (item.status == 'paid' || item.remainingAmount <= 0) continue;
      final due = item.dueDate != null ? DateTime.tryParse(item.dueDate!) : null;
      if (due == null) {
        buckets['Belum Jatuh Tempo'] =
            buckets['Belum Jatuh Tempo']! + item.remainingAmount;
        continue;
      }
      final overdueDays = now.difference(due).inDays;
      if (overdueDays <= 0) {
        buckets['Belum Jatuh Tempo'] =
            buckets['Belum Jatuh Tempo']! + item.remainingAmount;
      } else if (overdueDays <= 30) {
        buckets['Terlambat 1–30 hr'] =
            buckets['Terlambat 1–30 hr']! + item.remainingAmount;
      } else if (overdueDays <= 60) {
        buckets['Terlambat 31–60 hr'] =
            buckets['Terlambat 31–60 hr']! + item.remainingAmount;
      } else if (overdueDays <= 90) {
        buckets['Terlambat 61–90 hr'] =
            buckets['Terlambat 61–90 hr']! + item.remainingAmount;
      } else {
        buckets['Terlambat >90 hr'] =
            buckets['Terlambat >90 hr']! + item.remainingAmount;
      }
    }
    return buckets;
  }

  Widget _buildOverviewTab() {
    final totDebt = _debts.fold<int>(0, (s, d) => s + d.remainingAmount);
    final totRec = _receivables.fold<int>(0, (s, r) => s + r.remainingAmount);
    final net = totRec - totDebt;
    final recAging = _computeAging(_receivables);
    final debtAging = _computeAging(_debts);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
      children: [
        FormulaInfoCard(
          title: 'Posisi Bersih Piutang vs Hutang',
          valueText: RupiahFormatter.format(net),
          formulaText:
              'Piutang Aktif (${RupiahFormatter.format(totRec)}) − Hutang Aktif (${RupiahFormatter.format(totDebt)}).',
          accentColor: net >= 0 ? AppColors.income : AppColors.expense,
          icon: Icons.balance_rounded,
        ),
        const SizedBox(height: 14),
        _AgingCard(
          title: 'Jadwal Umur Piutang (Aging Analysis)',
          buckets: recAging,
          accent: AppColors.income,
        ),
        const SizedBox(height: 12),
        _AgingCard(
          title: 'Jadwal Umur Hutang (Aging Analysis)',
          buckets: debtAging,
          accent: AppColors.expense,
        ),
      ],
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
        final due = item.dueDate != null ? DateTime.tryParse(item.dueDate!) : null;
        final overdue =
            !isPaid && due != null && DateTime.now().isAfter(due);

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
                            fontWeight: FontWeight.w800,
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
                              : (overdue
                                  ? AppColors.expense.withValues(alpha: 0.14)
                                  : AppColors.warning.withValues(alpha: 0.14)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isPaid
                              ? 'Lunas'
                              : 'Sisa ${RupiahFormatter.format(item.remainingAmount)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isPaid
                                ? AppColors.income
                                : (overdue
                                    ? AppColors.expense
                                    : AppColors.warning),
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
                  if (item.dueDate != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Jatuh tempo: ${item.dueDate}${overdue ? ' (Lewat jatuh tempo!)' : ''}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: overdue
                            ? AppColors.expense
                            : AppColors.mutedText(context),
                      ),
                    ),
                  ],
                  if (item.notes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.notes,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.mutedText(context),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!isPaid)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () => _openPayment(item),
                          icon: const Icon(Icons.payments_outlined, size: 15),
                          label: Text(
                            item.kind == 'debt' ? 'Bayar' : 'Terima',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () => _openPaymentHistory(item),
                        icon: const Icon(Icons.history_rounded, size: 15),
                        label: const Text('Riwayat',
                            style: TextStyle(fontSize: 12)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        onPressed: () =>
                            _openForm(kind: item.kind, edit: item),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 19,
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
            Tab(text: 'Ringkasan'),
            Tab(text: 'Hutang'),
            Tab(text: 'Piutang'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final kind = _tabCtrl.index == 2 ? 'receivable' : 'debt';
          _openForm(kind: kind);
        },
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
                _buildOverviewTab(),
                _buildList(_debts, 'Belum ada catatan hutang.'),
                _buildList(_receivables, 'Belum ada catatan piutang.'),
              ],
            ),
    );
  }
}

class _AgingCard extends StatelessWidget {
  final String title;
  final Map<String, int> buckets;
  final Color accent;

  const _AgingCard({
    required this.title,
    required this.buckets,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.titleText(context),
              ),
            ),
            const SizedBox(height: 10),
            ...buckets.entries.map((e) {
              final isOverdue = e.key.startsWith('Terlambat') && e.value > 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      e.key,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isOverdue
                            ? AppColors.expense
                            : AppColors.bodyText(context),
                        fontWeight:
                            isOverdue ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    Text(
                      RupiahFormatter.format(e.value),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isOverdue ? AppColors.expense : accent,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
