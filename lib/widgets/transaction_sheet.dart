import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import 'rupiah_input_field.dart';

class TransactionSheet extends StatefulWidget {
  final String defaultBookType;
  final String initialType;
  final bool atmWithdrawPreset;
  final VoidCallback onSaved;

  const TransactionSheet({
    super.key,
    this.defaultBookType = 'personal',
    this.initialType = 'expense',
    this.atmWithdrawPreset = false,
    required this.onSaved,
  });

  @override
  State<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<TransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _adminFeeCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  late String _type;
  late String _bookType;
  DateTime _selectedDate = DateTime.now();

  List<AccountModel> _accounts = [];
  List<CategoryModel> _categories = [];
  int? _accountId;
  int? _toAccountId;
  int? _categoryId;
  BudgetPocketModel? _activeCategoryBudget;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _type = widget.atmWithdrawPreset ? 'transfer' : widget.initialType;
    _bookType = widget.defaultBookType;
    if (widget.atmWithdrawPreset) {
      _descCtrl.text = 'Tarik Tunai ATM';
    }
    _loadOptions();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _adminFeeCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    final accounts = await FinanceService.instance.getAccounts();
    final categories = await FinanceService.instance.getCategories(
      type: _type == 'income' ? 'income' : 'expense',
    );
    if (!mounted) return;

    int? fromId = accounts.isNotEmpty ? accounts.first.id : null;
    int? toId = accounts.length > 1 ? accounts[1].id : null;

    // Preset Tarik ATM: otomatis pilih Bank -> Tunai jika tersedia
    if (widget.atmWithdrawPreset && accounts.length > 1) {
      final bank = accounts.where((a) => a.type == 'bank').firstOrNull;
      final cash = accounts.where((a) => a.type == 'cash').firstOrNull;
      if (bank != null && cash != null && bank.id != cash.id) {
        fromId = bank.id;
        toId = cash.id;
      }
    }

    setState(() {
      _accounts = accounts;
      _categories = categories;
      _accountId = fromId;
      _toAccountId = toId;
      _categoryId = categories.isNotEmpty ? categories.first.id : null;
      _loading = false;
    });
    await _refreshBudgetHint();
  }

  Future<void> _onTypeChanged(String nextType) async {
    if (_type == nextType) return;
    setState(() {
      _type = nextType;
      _activeCategoryBudget = null;
    });
    if (nextType != 'transfer') {
      final categories = await FinanceService.instance.getCategories(
        type: nextType == 'income' ? 'income' : 'expense',
      );
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _categoryId = categories.isNotEmpty ? categories.first.id : null;
      });
      await _refreshBudgetHint();
    }
  }

  Future<void> _refreshBudgetHint() async {
    if (_type != 'expense' || _categoryId == null) {
      setState(() => _activeCategoryBudget = null);
      return;
    }
    final budget = await FinanceService.instance.getBudgetForCategory(
      categoryId: _categoryId!,
      month: _selectedDate.month,
      year: _selectedDate.year,
    );
    if (mounted) {
      setState(() => _activeCategoryBudget = budget);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      await _refreshBudgetHint();
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tambahkan dompet terlebih dahulu')),
      );
      return;
    }
    if (_type == 'transfer' &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih dompet tujuan yang berbeda dari dompet asal'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await FinanceService.instance.addTransaction(
        accountId: _accountId!,
        toAccountId: _type == 'transfer' ? _toAccountId : null,
        categoryId: _type == 'transfer' ? null : _categoryId,
        type: _type,
        amount: RupiahFormatter.parseInt(_amountCtrl.text),
        adminFee: _type == 'transfer'
            ? RupiahFormatter.parseInt(_adminFeeCtrl.text)
            : 0,
        bookType: _bookType,
        date: DateFormat('yyyy-MM-dd').format(_selectedDate),
        description: _descCtrl.text.trim(),
      );
      if (mounted) {
        widget.onSaved();
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardBg(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Form(
                    key: _formKey,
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
                        const SizedBox(height: 14),
                        Text(
                          widget.atmWithdrawPreset
                              ? 'Tarik Tunai ATM'
                              : 'Catat Transaksi',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.titleText(context),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _TypeChip(
                              label: 'Pengeluaran',
                              selected: _type == 'expense',
                              color: AppColors.expense,
                              onTap: () => _onTypeChanged('expense'),
                            ),
                            const SizedBox(width: 8),
                            _TypeChip(
                              label: 'Pemasukan',
                              selected: _type == 'income',
                              color: AppColors.income,
                              onTap: () => _onTypeChanged('income'),
                            ),
                            const SizedBox(width: 8),
                            _TypeChip(
                              label: 'Transfer',
                              selected: _type == 'transfer',
                              color: AppColors.primary,
                              onTap: () => _onTypeChanged('transfer'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        RupiahInputField(
                          controller: _amountCtrl,
                          label: 'Nominal Transaksi',
                          autofocus: true,
                          validator: (v) =>
                              v <= 0 ? 'Nominal harus lebih dari Rp 0' : null,
                        ),
                        if (_type == 'transfer') ...[
                          const SizedBox(height: 12),
                          RupiahInputField(
                            controller: _adminFeeCtrl,
                            label: 'Biaya Admin Transfer / ATM (Opsional)',
                            hintText: '0',
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final preset in [0, 2500, 4000, 6500])
                                ActionChip(
                                  label: Text(
                                    preset == 0
                                        ? 'Gratis'
                                        : RupiahFormatter.format(preset),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () {
                                    _adminFeeCtrl.text = preset == 0
                                        ? ''
                                        : RupiahFormatter.format(
                                            preset,
                                            withPrefix: false,
                                          );
                                  },
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),
                        DropdownButtonFormField<int>(
                          initialValue: _accountId,
                          decoration: InputDecoration(
                            labelText: _type == 'transfer'
                                ? 'Dari Dompet'
                                : 'Dompet / Rekening',
                          ),
                          items: _accounts
                              .map(
                                (a) => DropdownMenuItem(
                                  value: a.id,
                                  child: Text(
                                    '${a.name} (${RupiahFormatter.format(a.balance)})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _accountId = v),
                        ),
                        if (_type == 'transfer') ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            initialValue: _toAccountId,
                            decoration: const InputDecoration(
                              labelText: 'Ke Dompet Tujuan',
                            ),
                            items: _accounts
                                .map(
                                  (a) => DropdownMenuItem(
                                    value: a.id,
                                    child: Text(
                                      '${a.name} (${RupiahFormatter.format(a.balance)})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(() => _toAccountId = v),
                          ),
                        ] else ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            initialValue: _categoryId,
                            decoration: const InputDecoration(
                              labelText: 'Kategori',
                            ),
                            items: _categories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c.id,
                                    child: Text(c.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) async {
                              setState(() => _categoryId = v);
                              await _refreshBudgetHint();
                            },
                          ),
                          if (_activeCategoryBudget != null) ...[
                            const SizedBox(height: 8),
                            _BudgetHintBanner(budget: _activeCategoryBudget!),
                          ],
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _pickDate,
                                icon: const Icon(Icons.calendar_today, size: 16),
                                label: Text(
                                  DateFormat('dd MMM yyyy', 'id_ID')
                                      .format(_selectedDate),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _bookType,
                                decoration: const InputDecoration(
                                  labelText: 'Buku Kas',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'personal',
                                    child: Text('👤 Pribadi'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'business',
                                    child: Text('💼 Bisnis'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'custodial',
                                    child: Text('🏠 Kos/Titipan'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _bookType = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _descCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Catatan (Opsional)',
                            hintText: 'Contoh: Makan siang / Token listrik',
                          ),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_rounded),
                          label: Text(
                            _saving ? 'Menyimpan...' : 'Simpan Transaksi',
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

class _TypeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _TypeChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? color : AppColors.pageBg(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : AppColors.cardBorder(context),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.bodyText(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _BudgetHintBanner extends StatelessWidget {
  final BudgetPocketModel budget;

  const _BudgetHintBanner({required this.budget});

  @override
  Widget build(BuildContext context) {
    final isOver = budget.remainingAmount < 0;
    final color = isOver ? AppColors.expense : AppColors.primaryDeeper;
    final bg = isOver ? AppColors.expenseBg : AppColors.orangeSoft;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            isOver ? Icons.warning_amber_rounded : Icons.pie_chart_outline,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isOver
                  ? 'Budget ${budget.categoryName} sudah melebihi batas ${RupiahFormatter.format(budget.remainingAmount.abs())}'
                  : 'Sisa jatah ${budget.categoryName} bulan ini: ${RupiahFormatter.format(budget.remainingAmount)} dari ${RupiahFormatter.format(budget.limitAmount)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
