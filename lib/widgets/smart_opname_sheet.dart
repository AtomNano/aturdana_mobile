import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import 'rupiah_input_field.dart';

class _SplitRowDraft {
  int? categoryId;
  final TextEditingController amountCtrl = TextEditingController();
  final TextEditingController noteCtrl = TextEditingController();
  int amount = 0;

  _SplitRowDraft({this.categoryId});

  void dispose() {
    amountCtrl.dispose();
    noteCtrl.dispose();
  }
}

class SmartOpnameSheet extends StatefulWidget {
  final AccountModel account;
  final VoidCallback onSaved;

  const SmartOpnameSheet({
    super.key,
    required this.account,
    required this.onSaved,
  });

  static Future<void> show(
    BuildContext context, {
    required AccountModel account,
    required VoidCallback onSaved,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SmartOpnameSheet(account: account, onSaved: onSaved),
    );
  }

  @override
  State<SmartOpnameSheet> createState() => _SmartOpnameSheetState();
}

class _SmartOpnameSheetState extends State<SmartOpnameSheet> {
  late final TextEditingController _actualCtrl;
  final _noteCtrl = TextEditingController(text: 'Opname saldo fisik');
  late int _actualVal;
  bool _splitMode = false;
  bool _saving = false;

  List<CategoryModel> _expenseCats = [];
  final List<_SplitRowDraft> _splits = [];

  @override
  void initState() {
    super.initState();
    _actualVal = widget.account.balance;
    _actualCtrl = TextEditingController(
      text: RupiahFormatter.format(widget.account.balance, withPrefix: false),
    );
    _loadCats();
  }

  Future<void> _loadCats() async {
    final cats = await FinanceService.instance.getCategories(type: 'expense');
    if (!mounted) return;
    setState(() {
      _expenseCats = cats;
      if (_splits.isEmpty && cats.isNotEmpty) {
        _splits.add(_SplitRowDraft(categoryId: cats.first.id));
      }
    });
  }

  @override
  void dispose() {
    _actualCtrl.dispose();
    _noteCtrl.dispose();
    for (final s in _splits) {
      s.dispose();
    }
    super.dispose();
  }

  int get _diff => _actualVal - widget.account.balance;
  int get _splitTotal => _splits.fold<int>(0, (s, r) => s + r.amount);

  Future<void> _submit() async {
    if (_diff == 0) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      if (_splitMode && _diff < 0) {
        final items = _splits
            .where((r) => r.amount > 0)
            .map((r) => (
                  categoryId: r.categoryId,
                  amount: r.amount,
                  note: r.noteCtrl.text.trim(),
                ))
            .toList();
        await FinanceService.instance.splitCashOpname(
          account: widget.account,
          actualPhysicalBalance: _actualVal,
          splitExpenses: items,
          remainderNote: _noteCtrl.text.trim().isEmpty
              ? 'Sisa selisih opname'
              : _noteCtrl.text.trim(),
        );
      } else {
        await FinanceService.instance.opnameAccountBalance(
          account: widget.account,
          actualPhysicalBalance: _actualVal,
          note: _noteCtrl.text.trim().isEmpty
              ? 'Opname saldo fisik'
              : _noteCtrl.text.trim(),
        );
      }
      widget.onSaved();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Opname ${widget.account.name} selesai! Saldo = ${RupiahFormatter.format(_actualVal)} ✓',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final diff = _diff;
    final missingCash = diff < 0 ? diff.abs() : 0;
    final remainder = missingCash - _splitTotal;
    final diffColor = diff == 0
        ? AppColors.income
        : (diff > 0 ? AppColors.income : AppColors.expense);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxH = MediaQuery.of(context).size.height * 0.88;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.cardBorder(context),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Opname Pintar · ${widget.account.name}',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(context),
                    ),
                  ),
                  Text(
                    'Saldo tercatat saat ini: ${RupiahFormatter.format(widget.account.balance)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  RupiahInputField(
                    controller: _actualCtrl,
                    label: 'Saldo Nyata Saat Ini (Uang Fisik / M-Banking)',
                    autofocus: true,
                    onChangedValue: (v) => setState(() => _actualVal = v),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: diffColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      diff == 0
                          ? 'Saldo sudah cocok 100% ✓'
                          : (diff > 0
                              ? 'Selisih +${RupiahFormatter.format(diff)} (Koreksi Saldo Murni — tidak mengotori Uang Masuk)'
                              : 'Selisih -${RupiahFormatter.format(diff.abs())} (Uang berkurang dari catatan)'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: diffColor,
                      ),
                    ),
                  ),
                  if (diff < 0) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('Koreksi Saldo Murni',
                              style: TextStyle(fontSize: 11.5)),
                          selected: !_splitMode,
                          onSelected: (_) => setState(() => _splitMode = false),
                        ),
                        ChoiceChip(
                          label: const Text('✂️ Pecah Pengeluaran (Split)',
                              style: TextStyle(fontSize: 11.5)),
                          selected: _splitMode,
                          onSelected: (_) => setState(() => _splitMode = true),
                        ),
                      ],
                    ),
                  ],
                  if (_splitMode && diff < 0) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Pecah selisih ${RupiahFormatter.format(missingCash)} ke pos pengeluaran yang Anda ingat (sisa yang lupa otomatis jadi Opname Murni):',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.mutedText(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(_splits.length, (i) {
                      final row = _splits[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.subtleBg(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.cardBorder(context),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<int?>(
                                    initialValue: row.categoryId,
                                    isDense: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Kategori Pengeluaran',
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                    ),
                                    items: _expenseCats
                                        .map((c) => DropdownMenuItem<int?>(
                                              value: c.id,
                                              child: Text(
                                                c.name,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (v) =>
                                        setState(() => row.categoryId = v),
                                  ),
                                ),
                                if (_splits.length > 1)
                                  IconButton(
                                    icon: const Icon(Icons.close_rounded,
                                        size: 18, color: AppColors.expense),
                                    onPressed: () {
                                      setState(() {
                                        final rem = _splits.removeAt(i);
                                        rem.dispose();
                                      });
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            RupiahInputField(
                              controller: row.amountCtrl,
                              label: 'Nominal Pos #${i + 1}',
                              onChangedValue: (v) =>
                                  setState(() => row.amount = v),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: row.noteCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Catatan singkat (opsional)',
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    if (_splits.length < 5)
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _splits.add(_SplitRowDraft(
                              categoryId: _expenseCats.isNotEmpty
                                  ? _expenseCats.first.id
                                  : null,
                            ));
                          });
                        },
                        icon: const Icon(Icons.add_circle_outline_rounded,
                            size: 16),
                        label: const Text('Tambah Pos Pecahan'),
                      ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.orangeSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        remainder == 0
                            ? '✓ Selisih terpecah habis 100% ke pengeluaran riil!'
                            : (remainder > 0
                                ? 'Sisa ${RupiahFormatter.format(remainder)} otomatis dicatat sebagai Opname Murni (tidak mengotori laporan).'
                                : '⚠️ Total pecahan melebihi selisih sebesar ${RupiahFormatter.format(remainder.abs())}.'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Catatan Opname',
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: const Icon(Icons.check_rounded),
                      label: Text(_saving ? 'Menyimpan...' : 'Simpan Opname'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
