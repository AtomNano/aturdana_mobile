import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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
    final list = await FinanceService.instance.getTargets(kind: 'saving');
    if (mounted) {
      setState(() {
        _targets = list;
        _loading = false;
      });
    }
  }

  Future<void> _openTargetForm({TargetModel? edit}) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: edit?.name ?? '');
    final targetCtrl = TextEditingController(
      text: edit != null
          ? RupiahFormatter.format(edit.targetAmount, withPrefix: false)
          : '',
    );
    final currentCtrl = TextEditingController();
    final notesCtrl = TextEditingController(text: edit?.notes ?? '');
    DateTime? deadline =
        edit?.deadline != null ? DateTime.tryParse(edit!.deadline!) : null;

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
                      edit == null ? 'Buat Target Tabungan' : 'Edit Target',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Target',
                        hintText: 'Contoh: DP Rumah / Ibadah / Laptop Kerja',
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
                    if (edit == null) ...[
                      const SizedBox(height: 12),
                      RupiahInputField(
                        controller: currentCtrl,
                        label: 'Sudah Terkumpul Saat Ini (Opsional)',
                      ),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: deadline ??
                              DateTime.now().add(const Duration(days: 180)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2040),
                        );
                        if (picked != null) {
                          setModalState(() => deadline = picked);
                        }
                      },
                      icon: const Icon(Icons.event_outlined, size: 17),
                      label: Text(
                        deadline == null
                            ? 'Pilih Target Tanggal (Opsional)'
                            : 'Target: ${DateFormat('dd MMM yyyy', 'id_ID').format(deadline!)}',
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
                        final dlStr = deadline != null
                            ? DateFormat('yyyy-MM-dd').format(deadline!)
                            : null;
                        if (edit != null && edit.id != null) {
                          await FinanceService.instance.updateTarget(
                            id: edit.id!,
                            name: nameCtrl.text.trim(),
                            targetAmount:
                                RupiahFormatter.parseInt(targetCtrl.text),
                            deadline: dlStr,
                            notes: notesCtrl.text.trim(),
                          );
                        } else {
                          await FinanceService.instance.createTarget(
                            name: nameCtrl.text.trim(),
                            kind: 'saving',
                            targetAmount:
                                RupiahFormatter.parseInt(targetCtrl.text),
                            currentAmount:
                                RupiahFormatter.parseInt(currentCtrl.text),
                            deadline: dlStr,
                            notes: notesCtrl.text.trim(),
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      },
                      child: Text(edit == null ? 'Simpan Target' : 'Simpan Perubahan'),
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
    final accounts = await FinanceService.instance.getAccounts();
    if (!mounted) return;
    final ctrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    int? linkedAccountId;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(direction == 'deposit'
              ? 'Setor ke ${t.name}'
              : 'Tarik dari ${t.name}'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RupiahInputField(
                    controller: ctrl,
                    label: 'Nominal',
                    autofocus: true,
                    validator: (v) => v <= 0 ? 'Harus lebih dari Rp 0' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    initialValue: linkedAccountId,
                    decoration: InputDecoration(
                      labelText: direction == 'deposit'
                          ? 'Potong dari Dompet (Opsional)'
                          : 'Masukkan ke Dompet (Opsional)',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Catat Target Saja (Tanpa Mutasi Dompet)'),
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
                await FinanceService.instance.updateTargetAmount(
                  targetId: t.id!,
                  deltaAmount: RupiahFormatter.parseInt(ctrl.text),
                  direction: direction,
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

  Future<void> _openTargetDetail(TargetModel t) async {
    final history = await FinanceService.instance.getTargetTransactions(t.id!);
    if (!mounted) return;

    String? monthlyRec;
    if (t.deadline != null && t.remainingAmount > 0) {
      final dl = DateTime.tryParse(t.deadline!);
      if (dl != null) {
        final months = ((dl.difference(DateTime.now()).inDays) / 30).ceil();
        if (months > 0) {
          final perMonth = (t.remainingAmount / months).ceil();
          monthlyRec =
              'Rekomendasi nabung: ${RupiahFormatter.format(perMonth)}/bln ($months bulan menuju ${t.deadline})';
        }
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.82,
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: AppColors.cardBg(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.cardBorder(ctx),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.name,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openTargetForm(edit: t);
                  },
                ),
              ],
            ),
            Text(
              '${RupiahFormatter.format(t.currentAmount)} / ${RupiahFormatter.format(t.targetAmount)} (${(t.progress * 100).round()}%)',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            if (monthlyRec != null) ...[
              const SizedBox(height: 6),
              Text(
                monthlyRec,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.income,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Riwayat Mutasi Setoran & Penarikan',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Belum ada riwayat mutasi pada target ini.',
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
                    final h = history[i];
                    final isDep = h.direction == 'deposit';
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        isDep
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        color: isDep ? AppColors.income : AppColors.expense,
                        size: 18,
                      ),
                      title: Text(
                        isDep ? 'Setoran' : 'Penarikan',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      subtitle: Text(
                        '${h.date}${h.notes.isNotEmpty ? ' · ${h.notes}' : ''}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: Text(
                        '${isDep ? '+' : '-'}${RupiahFormatter.format(h.amount)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: isDep ? AppColors.income : AppColors.expense,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tabungan (Goal)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openTargetForm(),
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
                      'Belum ada target tabungan. Tekan + Target untuk membuat kantong tabungan Anda.',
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
                    final pct = (t.progress * 100).round();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => _openTargetDetail(t),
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
                                        color: AppColors.orangeSoft,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '$pct%',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (t.deadline != null) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    'Target tanggal: ${t.deadline} · Ketuk untuk riwayat mutasi',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.mutedText(context),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: t.progress,
                                    minHeight: 8,
                                    backgroundColor:
                                        AppColors.cardBorder(context),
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
                                        icon:
                                            const Icon(Icons.remove, size: 16),
                                        label: const Text('Tarik'),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined,
                                          size: 19),
                                      onPressed: () => _openTargetForm(edit: t),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 19,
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
                      ),
                    );
                  },
                ),
    );
  }
}
