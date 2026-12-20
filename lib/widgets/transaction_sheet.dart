import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../data/services/receipt_scanner_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import 'rupiah_input_field.dart';

class _CatVisual {
  final IconData icon;
  final Color bg;
  final Color fg;
  const _CatVisual(this.icon, this.bg, this.fg);
}

class _AccVisual {
  final IconData icon;
  final Color color;
  const _AccVisual(this.icon, this.color);
}

class TransactionSheet extends StatefulWidget {
  final String defaultBookType;
  final String initialType;
  final bool atmWithdrawPreset;
  final bool autoStartScan;
  final TransactionModel? editTransaction;
  final VoidCallback onSaved;

  const TransactionSheet({
    super.key,
    this.defaultBookType = 'personal',
    this.initialType = 'expense',
    this.atmWithdrawPreset = false,
    this.autoStartScan = false,
    this.editTransaction,
    required this.onSaved,
  });

  @override
  State<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<TransactionSheet> {
  static const _kRecentCatsKey = 'aturdana_recent_cats_v1';
  static const _kTemplatesKey = 'aturdana_quick_tx_templates_v1';

  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _adminFeeCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _catSearchCtrl = TextEditingController();

  late String _type; // expense | income | transfer
  late String _bookType; // personal | business | custodial
  DateTime _selectedDate = DateTime.now();

  List<AccountModel> _accounts = [];
  List<CategoryModel> _categories = [];
  Map<int, BudgetPocketModel> _budgetByCategory = {};
  List<int> _recentCatIds = [];
  List<Map<String, dynamic>> _templates = [];

  int? _accountId;
  int? _toAccountId;
  int? _categoryId;
  bool _showAllCategories = false;
  bool _templateSavedFlash = false;
  bool _loading = true;
  bool _saving = false;
  bool _scanning = false;
  String? _scanNote;

  @override
  void initState() {
    super.initState();
    final edit = widget.editTransaction;
    if (edit != null) {
      _type = edit.type;
      _bookType = edit.bookType;
      _selectedDate = DateTime.tryParse(edit.date) ?? DateTime.now();
      _amountCtrl.text = RupiahFormatter.format(edit.amount, withPrefix: false);
      if (edit.adminFee > 0) {
        _adminFeeCtrl.text =
            RupiahFormatter.format(edit.adminFee, withPrefix: false);
      }
      _descCtrl.text = edit.description;
    } else {
      _type = widget.atmWithdrawPreset ? 'transfer' : widget.initialType;
      _bookType = widget.defaultBookType;
      if (widget.atmWithdrawPreset) {
        _descCtrl.text = 'Tarik Tunai ATM';
      }
    }
    _loadOptions();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _adminFeeCtrl.dispose();
    _descCtrl.dispose();
    _catSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    final prefs = await SharedPreferences.getInstance();
    final recentRaw = prefs.getStringList(_kRecentCatsKey) ?? [];
    final tplRaw = prefs.getString(_kTemplatesKey);
    List<Map<String, dynamic>> parsedTpls = [];
    if (tplRaw != null && tplRaw.isNotEmpty) {
      try {
        parsedTpls = (jsonDecode(tplRaw) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }

    final accounts = await FinanceService.instance.getAccounts();
    final categories = await FinanceService.instance.getCategories(
      type: _type == 'income' ? 'income' : 'expense',
    );
    final budgets = await FinanceService.instance.getBudgets(
      month: _selectedDate.month,
      year: _selectedDate.year,
    );

    if (!mounted) return;

    final edit = widget.editTransaction;
    int? fromId = edit?.accountId ?? (accounts.isNotEmpty ? accounts.first.id : null);
    int? toId = edit?.toAccountId ?? (accounts.length > 1 ? accounts[1].id : null);

    if (edit == null && widget.atmWithdrawPreset && accounts.length > 1) {
      final bank = accounts.where((a) => a.type == 'bank').firstOrNull;
      final cash = accounts.where((a) => a.type == 'cash').firstOrNull;
      if (bank != null && cash != null && bank.id != cash.id) {
        fromId = bank.id;
        toId = cash.id;
      }
    }

    final recentIds = recentRaw.map((e) => int.tryParse(e)).whereType<int>().toList();
    final sortedCats = _sortCategories(categories, recentIds);

    setState(() {
      _recentCatIds = recentIds;
      _templates = parsedTpls;
      _accounts = accounts;
      _categories = sortedCats;
      _budgetByCategory = {for (final b in budgets) b.categoryId: b};
      _accountId = fromId;
      _toAccountId = toId;
      _categoryId = edit?.categoryId ??
          (sortedCats.isNotEmpty ? sortedCats.first.id : null);
      _loading = false;
    });

    if (widget.autoStartScan && edit == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runReceiptScan();
      });
    }
  }

  Future<void> _runReceiptScan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final result = await ReceiptScannerService.pickSourceAndScan(context);
      if (!mounted || result == null) return;

      if (!result.hasAnyField) {
        setState(() {
          _scanNote =
              'Teks struk tidak terbaca jelas. Silakan ketik nominal manual atau foto ulang dengan cahaya terang.';
        });
        return;
      }

      if (_type == 'transfer') {
        await _onTypeChanged('expense');
      }
      if (!mounted) return;

      final filledParts = <String>[];
      setState(() {
        if (result.amount != null && result.amount! > 0) {
          _amountCtrl.text =
              RupiahFormatter.format(result.amount!, withPrefix: false);
          filledParts.add(RupiahFormatter.format(result.amount!));
        }
        if (result.date != null) {
          _selectedDate = result.date!;
          filledParts.add(DateFormat('dd/MM/yyyy').format(result.date!));
        }
        if (result.description != null && result.description!.isNotEmpty) {
          _descCtrl.text = result.description!;
          filledParts.add(result.description!);
        }
        _scanNote =
            'Hasil Scan Struk: ${filledParts.join(' · ')}. Periksa kembali nominal & kategori sebelum menyimpan.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _scanNote = 'Gagal memindai struk: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  List<CategoryModel> _sortCategories(List<CategoryModel> list, List<int> recent) {
    final copy = [...list];
    copy.sort((a, b) {
      final ia = a.id != null ? recent.indexOf(a.id!) : -1;
      final ib = b.id != null ? recent.indexOf(b.id!) : -1;
      if (ia != -1 && ib != -1) return ia.compareTo(ib);
      if (ia != -1) return -1;
      if (ib != -1) return 1;
      return 0;
    });
    return copy;
  }

  Future<void> _rememberCategory(int catId) async {
    final updated = [catId, ..._recentCatIds.where((id) => id != catId)].take(12).toList();
    _recentCatIds = updated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kRecentCatsKey, updated.map((e) => '$e').toList());
  }

  Future<void> _onTypeChanged(String nextType) async {
    if (_type == nextType) return;
    setState(() {
      _type = nextType;
      _catSearchCtrl.clear();
      _showAllCategories = false;
    });
    if (nextType != 'transfer') {
      final categories = await FinanceService.instance.getCategories(
        type: nextType == 'income' ? 'income' : 'expense',
      );
      if (!mounted) return;
      final sorted = _sortCategories(categories, _recentCatIds);
      setState(() {
        _categories = sorted;
        _categoryId = sorted.isNotEmpty ? sorted.first.id : null;
      });
    }
  }

  void _selectAccount(AccountModel acc) {
    setState(() {
      _accountId = acc.id;
      if (acc.walletRole == 'entrusted' || acc.bookType == 'custodial') {
        _bookType = 'custodial';
      } else if (acc.walletRole == 'business' || acc.bookType == 'business') {
        _bookType = 'business';
      }
      if (_toAccountId == acc.id) {
        _toAccountId = _accounts.where((a) => a.id != acc.id).firstOrNull?.id;
      }
    });
  }

  void _addQuickAmount(int delta) {
    final cur = RupiahFormatter.parseInt(_amountCtrl.text);
    final next = cur + delta;
    _amountCtrl.text = RupiahFormatter.format(next, withPrefix: false);
    setState(() {});
  }

  Future<void> _saveCurrentAsTemplate() async {
    final amt = RupiahFormatter.parseInt(_amountCtrl.text);
    if (amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Isi nominal dulu sebelum menyimpan template')),
      );
      return;
    }
    final cat = _categories.where((c) => c.id == _categoryId).firstOrNull;
    final label = _descCtrl.text.trim().isNotEmpty
        ? _descCtrl.text.trim()
        : (cat?.name ?? (_type == 'transfer' ? 'Transfer' : 'Transaksi'));

    final tpl = {
      'id': DateTime.now().millisecondsSinceEpoch,
      'label': label.length > 22 ? label.substring(0, 22) : label,
      'type': _type,
      'book_type': _bookType,
      'amount': amt,
      'account_id': _accountId,
      'to_account_id': _toAccountId,
      'category_id': _categoryId,
      'description': _descCtrl.text.trim(),
    };

    final next = [
      tpl,
      ..._templates.where((t) => !(t['label'] == tpl['label'] && t['amount'] == amt)),
    ].take(8).toList();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTemplatesKey, jsonEncode(next));
    if (!mounted) return;
    setState(() {
      _templates = next;
      _templateSavedFlash = true;
    });
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _templateSavedFlash = false);
    });
  }

  Future<void> _applyTemplate(Map<String, dynamic> tpl) async {
    final targetType = (tpl['type'] as String?) ?? 'expense';
    if (targetType != _type) {
      await _onTypeChanged(targetType);
    }
    if (!mounted) return;
    setState(() {
      _bookType = (tpl['book_type'] as String?) ?? 'personal';
      final amt = (tpl['amount'] as num?)?.round() ?? 0;
      _amountCtrl.text =
          amt > 0 ? RupiahFormatter.format(amt, withPrefix: false) : '';
      if (tpl['account_id'] != null) _accountId = tpl['account_id'] as int;
      if (tpl['to_account_id'] != null) {
        _toAccountId = tpl['to_account_id'] as int;
      }
      if (tpl['category_id'] != null) _categoryId = tpl['category_id'] as int;
      _descCtrl.text = (tpl['description'] as String?) ?? '';
    });
  }

  Future<void> _removeTemplate(int id) async {
    final next = _templates.where((t) => t['id'] != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTemplatesKey, jsonEncode(next));
    if (mounted) setState(() => _templates = next);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      final budgets = await FinanceService.instance.getBudgets(
        month: picked.month,
        year: picked.year,
      );
      if (mounted) {
        setState(() {
          _selectedDate = picked;
          _budgetByCategory = {for (final b in budgets) b.categoryId: b};
        });
      }
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  _CatVisual _getCategoryVisual(CategoryModel cat) {
    final n = cat.name.toLowerCase();
    if (RegExp(r'makan|kuliner|sarapan|siang|malam|warteg|resto').hasMatch(n)) {
      return const _CatVisual(Icons.restaurant_rounded, Color(0xFFFFEDD5), Color(0xFFEA580C));
    }
    if (RegExp(r'jajan|kopi|minum|cafe|snack|cemilan').hasMatch(n)) {
      return const _CatVisual(Icons.local_cafe_rounded, Color(0xFFFEF3C7), Color(0xFFD97706));
    }
    if (RegExp(r'dapur|sembako|sayur|pasar|grocer|mart').hasMatch(n)) {
      return const _CatVisual(Icons.shopping_basket_rounded, Color(0xFFECFCCB), Color(0xFF4D7C0F));
    }
    if (RegExp(r'bensin|bbm|pertalite|pertamax|solar|spbu').hasMatch(n)) {
      return const _CatVisual(Icons.local_gas_station_rounded, Color(0xFFFEE2E2), Color(0xFFDC2626));
    }
    if (RegExp(r'transport|ojol|gojek|grab|parkir|tol|tiket').hasMatch(n)) {
      return const _CatVisual(Icons.directions_bike_rounded, Color(0xFFE0E7FF), Color(0xFF4F46E5));
    }
    if (RegExp(r'listrik|pln|token').hasMatch(n)) {
      return const _CatVisual(Icons.bolt_rounded, Color(0xFFFEF9C3), Color(0xFFCA8A04));
    }
    if (RegExp(r'air|pdam|galon').hasMatch(n)) {
      return const _CatVisual(Icons.water_drop_rounded, Color(0xFFE0F2FE), Color(0xFF0284C7));
    }
    if (RegExp(r'pulsa|paket|data|kuota|hp|seluler').hasMatch(n)) {
      return const _CatVisual(Icons.smartphone_rounded, Color(0xFFCFFAFE), Color(0xFF0891B2));
    }
    if (RegExp(r'wifi|internet|indihome|biznet').hasMatch(n)) {
      return const _CatVisual(Icons.wifi_rounded, Color(0xFFDBEAFE), Color(0xFF2563EB));
    }
    if (RegExp(r'kos|kontrak|sewa|rumah|properti').hasMatch(n)) {
      return const _CatVisual(Icons.home_rounded, Color(0xFFEDE9FE), Color(0xFF7C3AED));
    }
    if (RegExp(r'sehat|obat|dokter|apotek|rs|klinik|bpjs').hasMatch(n)) {
      return const _CatVisual(Icons.medical_services_rounded, Color(0xFFFFE4E6), Color(0xFFE11D48));
    }
    if (RegExp(r'pakaian|baju|sepatu|fashion|perawatan|skincare').hasMatch(n)) {
      return const _CatVisual(Icons.checkroom_rounded, Color(0xFFFCE7F3), Color(0xFFDB2777));
    }
    if (RegExp(r'hibur|nonton|film|game|hobi|wisata').hasMatch(n)) {
      return const _CatVisual(Icons.sports_esports_rounded, Color(0xFFF3E8FF), Color(0xFF9333EA));
    }
    if (RegExp(r'sedekah|zakat|infaq|donasi|sosial').hasMatch(n)) {
      return const _CatVisual(Icons.volunteer_activism_rounded, Color(0xFFD1FAE5), Color(0xFF059669));
    }
    if (RegExp(r'cicil|tagihan|hutang|kredit|pajak').hasMatch(n)) {
      return const _CatVisual(Icons.receipt_long_rounded, Color(0xFFE2E8F0), Color(0xFF334155));
    }
    if (RegExp(r'gaji|upah|honor').hasMatch(n)) {
      return const _CatVisual(Icons.payments_rounded, Color(0xFFD1FAE5), Color(0xFF059669));
    }
    if (RegExp(r'bonus|thr|insentif').hasMatch(n)) {
      return const _CatVisual(Icons.card_giftcard_rounded, Color(0xFFFEF3C7), Color(0xFFD97706));
    }
    if (RegExp(r'bisnis|omset|usaha|toko|operasional').hasMatch(n)) {
      return const _CatVisual(Icons.storefront_rounded, Color(0xFFCCFBF1), Color(0xFF0D9488));
    }
    if (RegExp(r'freelance|proyek|jasa|klien').hasMatch(n)) {
      return const _CatVisual(Icons.laptop_mac_rounded, Color(0xFFDBEAFE), Color(0xFF2563EB));
    }
    if (RegExp(r'dividen|bunga|invest|saham').hasMatch(n)) {
      return const _CatVisual(Icons.trending_up_rounded, Color(0xFFE0E7FF), Color(0xFF4F46E5));
    }
    if (RegExp(r'hadiah|refund|cashback').hasMatch(n)) {
      return const _CatVisual(Icons.redeem_rounded, Color(0xFFFAE8FF), Color(0xFFC026D3));
    }
    return _type == 'income'
        ? const _CatVisual(Icons.south_west_rounded, Color(0xFFD1FAE5), Color(0xFF059669))
        : const _CatVisual(Icons.label_rounded, Color(0xFFFFEDD5), Color(0xFFF97316));
  }

  _AccVisual _getAccountVisual(AccountModel acc) {
    if (acc.walletRole == 'entrusted' || acc.bookType == 'custodial') {
      return const _AccVisual(Icons.home_work_rounded, AppColors.custodial);
    }
    if (acc.walletRole == 'business' || acc.bookType == 'business') {
      return const _AccVisual(Icons.business_center_rounded, AppColors.income);
    }
    if (acc.walletRole == 'cold_saving') {
      return const _AccVisual(Icons.savings_rounded, AppColors.transfer);
    }
    if (acc.type == 'bank') {
      return const _AccVisual(Icons.account_balance_rounded, Color(0xFF4F46E5));
    }
    if (acc.type == 'ewallet') {
      return const _AccVisual(Icons.phone_android_rounded, Color(0xFF0891B2));
    }
    return const _AccVisual(Icons.payments_rounded, AppColors.primary);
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
    if (_type != 'transfer' && _categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih kategori terlebih dahulu')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      if (_categoryId != null) {
        await _rememberCategory(_categoryId!);
      }
      if (widget.editTransaction != null && widget.editTransaction!.id != null) {
        await FinanceService.instance.updateTransaction(
          id: widget.editTransaction!.id!,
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
      } else {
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
      }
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
    final maxH = MediaQuery.of(context).size.height * 0.92;
    final activeColor = _type == 'expense'
        ? AppColors.expense
        : (_type == 'income' ? AppColors.income : AppColors.transfer);

    final searchQ = _catSearchCtrl.text.trim().toLowerCase();
    final filteredCats = searchQ.isEmpty
        ? _categories
        : _categories.where((c) => c.name.toLowerCase().contains(searchQ)).toList();

    final visibleCats = (_showAllCategories || searchQ.isNotEmpty)
        ? filteredCats
        : filteredCats.take(12).toList();
    if (_categoryId != null &&
        !visibleCats.any((c) => c.id == _categoryId) &&
        filteredCats.any((c) => c.id == _categoryId)) {
      visibleCats.add(filteredCats.firstWhere((c) => c.id == _categoryId));
    }

    final matchedBudget =
        (_type == 'expense' && _categoryId != null) ? _budgetByCategory[_categoryId!] : null;

    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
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
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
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
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                widget.editTransaction != null
                                    ? 'Ubah Transaksi'
                                    : (widget.atmWithdrawPreset
                                        ? 'Tarik Tunai ATM'
                                        : 'Catat Transaksi'),
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.titleText(context),
                                ),
                              ),
                              if (widget.editTransaction == null)
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    backgroundColor: AppColors.orangeSoft,
                                    foregroundColor: AppColors.primary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: _scanning ? null : _runReceiptScan,
                                  icon: _scanning
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppColors.primary,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.document_scanner_rounded,
                                          size: 16,
                                        ),
                                  label: Text(
                                    _scanning ? 'Memindai...' : 'Scan Struk',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (_scanNote != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.orangeSoft,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.primary.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _scanNote!,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),

                          // 1. TYPE SWITCHER (Pengeluaran | Pemasukan | Transfer)
                          Row(
                            children: [
                              _TypeChip(
                                label: 'Pengeluaran',
                                icon: Icons.arrow_circle_up_rounded,
                                selected: _type == 'expense',
                                color: AppColors.expense,
                                onTap: () => _onTypeChanged('expense'),
                              ),
                              const SizedBox(width: 8),
                              _TypeChip(
                                label: 'Pemasukan',
                                icon: Icons.arrow_circle_down_rounded,
                                selected: _type == 'income',
                                color: AppColors.income,
                                onTap: () => _onTypeChanged('income'),
                              ),
                              const SizedBox(width: 8),
                              _TypeChip(
                                label: 'Transfer',
                                icon: Icons.swap_horiz_rounded,
                                selected: _type == 'transfer',
                                color: AppColors.transfer,
                                onTap: () => _onTypeChanged('transfer'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // 2. TEMPLATE CEPAT (1-KETUK) PERSIS WEBSITE
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.pageBg(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: AppColors.cardBorder(context)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(Icons.bolt_rounded,
                                            size: 14, color: AppColors.primary),
                                        SizedBox(width: 4),
                                        Text(
                                          'TEMPLATE CEPAT (1-KETUK)',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.7,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: _saveCurrentAsTemplate,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: _templateSavedFlash
                                              ? AppColors.incomeBg
                                              : AppColors.orangeSoft,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          _templateSavedFlash
                                              ? '✓ Tersimpan'
                                              : '★ Simpan Isian',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: _templateSavedFlash
                                                ? AppColors.income
                                                : AppColors.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                if (_templates.isEmpty)
                                  Text(
                                    'Isi transaksi rutin (mis. Kopi / Bensin), lalu ketuk "Simpan Isian" agar besok cukup 1 ketuk.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.mutedText(context),
                                    ),
                                  )
                                else
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: _templates.map((tpl) {
                                        final dotColor = tpl['type'] == 'income'
                                            ? AppColors.income
                                            : (tpl['type'] == 'transfer'
                                                ? AppColors.transfer
                                                : AppColors.expense);
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: AppColors.cardBg(context),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                  color: AppColors.cardBorder(
                                                      context)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  onTap: () =>
                                                      _applyTemplate(tpl),
                                                  child: Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 10,
                                                      vertical: 6,
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        Container(
                                                          width: 6,
                                                          height: 6,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: dotColor,
                                                            shape:
                                                                BoxShape.circle,
                                                          ),
                                                        ),
                                                        const SizedBox(width: 6),
                                                        Text(
                                                          '${tpl['label']} · ${RupiahFormatter.format((tpl['amount'] as num?) ?? 0)}',
                                                          style: const TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                InkWell(
                                                  onTap: () => _removeTemplate(
                                                      tpl['id'] as int),
                                                  child: const Padding(
                                                    padding:
                                                        EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 6,
                                                    ),
                                                    child: Icon(Icons.close,
                                                        size: 13,
                                                        color:
                                                            AppColors.textMuted),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // 3. NOMINAL + TAMBAH CEPAT (+10rb, +20rb, +50rb, +100rb, +500rb)
                          RupiahInputField(
                            controller: _amountCtrl,
                            label: 'Nominal (Rp)',
                            validator: (v) =>
                                v <= 0 ? 'Nominal harus lebih dari Rp 0' : null,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final p in [
                                (10000, '+10rb'),
                                (20000, '+20rb'),
                                (50000, '+50rb'),
                                (100000, '+100rb'),
                                (500000, '+500rb'),
                              ])
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => _addQuickAmount(p.$1),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.pageBg(context),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                          color: AppColors.cardBorder(context)),
                                    ),
                                    child: Text(
                                      p.$2,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              if (_amountCtrl.text.isNotEmpty)
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    _amountCtrl.clear();
                                    setState(() {});
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: const Text(
                                      'Reset',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.expense,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // 4. PILIH DOMPET (1-TAP VISUAL CARDS GRID 2 KOLOM — BUKAN DROPDOWN!)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _type == 'transfer'
                                    ? 'DARI DOMPET ASAL *'
                                    : 'PILIH DOMPET / REKENING *',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: AppColors.mutedText(context),
                                ),
                              ),
                              Text(
                                '${_accounts.length} dompet',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.mutedText(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 2.55,
                            ),
                            itemCount: _accounts.length,
                            itemBuilder: (_, idx) {
                              final acc = _accounts[idx];
                              final selected = _accountId == acc.id;
                              final vis = _getAccountVisual(acc);
                              return InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _selectAccount(acc),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? activeColor.withValues(alpha: 0.10)
                                        : AppColors.pageBg(context),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected
                                          ? activeColor
                                          : AppColors.cardBorder(context),
                                      width: selected ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: AppColors.cardBg(context),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                              color: AppColors.cardBorder(
                                                  context)),
                                        ),
                                        child: Icon(vis.icon,
                                            size: 16, color: vis.color),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              acc.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.titleText(
                                                    context),
                                              ),
                                            ),
                                            Text(
                                              RupiahFormatter.format(
                                                  acc.balance),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.mutedText(
                                                    context),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (selected)
                                        Icon(Icons.check_circle_rounded,
                                            size: 16, color: activeColor),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                          // 4B. DOMPET TUJUAN & BIAYA ADMIN (KHUSUS TRANSFER)
                          if (_type == 'transfer') ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.transfer.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color:
                                      AppColors.transfer.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'KE DOMPET TUJUAN *',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      color: AppColors.transfer,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  GridView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                      childAspectRatio: 2.55,
                                    ),
                                    itemCount: _accounts.length,
                                    itemBuilder: (_, idx) {
                                      final acc = _accounts[idx];
                                      final disabled = acc.id == _accountId;
                                      final selected = _toAccountId == acc.id;
                                      final vis = _getAccountVisual(acc);
                                      return Opacity(
                                        opacity: disabled ? 0.35 : 1.0,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          onTap: disabled
                                              ? null
                                              : () => setState(
                                                  () => _toAccountId = acc.id),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? AppColors.transfer
                                                      .withValues(alpha: 0.14)
                                                  : AppColors.cardBg(context),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: selected
                                                    ? AppColors.transfer
                                                    : AppColors.cardBorder(
                                                        context),
                                                width: selected ? 1.6 : 1,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(vis.icon,
                                                    size: 16, color: vis.color),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        acc.name,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                        ),
                                                      ),
                                                      Text(
                                                        RupiahFormatter.format(
                                                            acc.balance),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          color: AppColors
                                                              .mutedText(
                                                                  context),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (selected)
                                                  const Icon(
                                                    Icons.check_circle_rounded,
                                                    size: 16,
                                                    color: AppColors.transfer,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 12),
                                  RupiahInputField(
                                    controller: _adminFeeCtrl,
                                    label: 'Biaya Admin Transfer (Opsional)',
                                    hintText: '0',
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final fee in [
                                        (0, 'Gratis'),
                                        (1000, 'Rp 1.000'),
                                        (1500, 'Rp 1.500'),
                                        (2500, 'BI-Fast 2.500'),
                                        (6500, 'Rp 6.500'),
                                      ])
                                        ActionChip(
                                          label: Text(fee.$2,
                                              style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700)),
                                          onPressed: () {
                                            _adminFeeCtrl.text = fee.$1 == 0
                                                ? ''
                                                : RupiahFormatter.format(fee.$1,
                                                    withPrefix: false);
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // 5. PILIH KATEGORI (1-TAP VISUAL ICON GRID 4 KOLOM — PERSIS WEBSITE!)
                          if (_type != 'transfer') ...[
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'PILIH KATEGORI *',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      color: AppColors.mutedText(context),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 145,
                                  height: 34,
                                  child: TextField(
                                    controller: _catSearchCtrl,
                                    style: const TextStyle(fontSize: 12),
                                    decoration: InputDecoration(
                                      hintText: 'Cari kategori...',
                                      hintStyle: const TextStyle(fontSize: 11),
                                      prefixIcon:
                                          const Icon(Icons.search, size: 15),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 0),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 4,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                                childAspectRatio: 0.88,
                              ),
                              itemCount: visibleCats.length,
                              itemBuilder: (_, idx) {
                                final cat = visibleCats[idx];
                                final selected = _categoryId == cat.id;
                                final vis = _getCategoryVisual(cat);
                                final pocket = (_type == 'expense' && cat.id != null)
                                    ? _budgetByCategory[cat.id!]
                                    : null;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () =>
                                      setState(() => _categoryId = cat.id),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? activeColor.withValues(alpha: 0.12)
                                          : AppColors.pageBg(context),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: selected
                                            ? activeColor
                                            : AppColors.cardBorder(context),
                                        width: selected ? 1.8 : 1,
                                      ),
                                    ),
                                    child: Stack(
                                      children: [
                                        if (selected)
                                          Positioned(
                                            top: 0,
                                            left: 0,
                                            child: Icon(
                                              Icons.check_circle_rounded,
                                              size: 14,
                                              color: activeColor,
                                            ),
                                          ),
                                        if (pocket != null)
                                          Positioned(
                                            top: 2,
                                            right: 2,
                                            child: Container(
                                              width: 7,
                                              height: 7,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: pocket.remainingAmount < 0
                                                    ? AppColors.expense
                                                    : (pocket.usageRatio >= 0.8
                                                        ? AppColors.warning
                                                        : AppColors.income),
                                              ),
                                            ),
                                          ),
                                        Center(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Container(
                                                width: 36,
                                                height: 36,
                                                decoration: BoxDecoration(
                                                  color: AppColors.isDark(
                                                          context)
                                                      ? vis.fg.withValues(
                                                          alpha: 0.18)
                                                      : vis.bg,
                                                  borderRadius:
                                                      BorderRadius.circular(11),
                                                ),
                                                child: Icon(vis.icon,
                                                    size: 18, color: vis.fg),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                cat.name,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  height: 1.15,
                                                  fontWeight: selected
                                                      ? FontWeight.w800
                                                      : FontWeight.w700,
                                                  color: AppColors.titleText(
                                                      context),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            if (filteredCats.length > 12 && searchQ.isEmpty) ...[
                              const SizedBox(height: 8),
                              Center(
                                child: TextButton.icon(
                                  onPressed: () => setState(() =>
                                      _showAllCategories = !_showAllCategories),
                                  icon: Icon(
                                    _showAllCategories
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.grid_view_rounded,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                  label: Text(
                                    _showAllCategories
                                        ? 'Tampilkan Lebih Ringkas'
                                        : 'Lihat Semua Kategori (${filteredCats.length})',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            if (matchedBudget != null &&
                                _bookType == 'personal') ...[
                              const SizedBox(height: 8),
                              _BudgetHintBanner(budget: matchedBudget),
                            ],
                          ],

                          const SizedBox(height: 14),

                          // 6. TANGGAL CEPAT (Hari ini | Kemarin | Pilih Tanggal)
                          Row(
                            children: [
                              _DateQuickChip(
                                label: 'Hari ini',
                                active: _isSameDay(_selectedDate, today),
                                onTap: () =>
                                    setState(() => _selectedDate = today),
                              ),
                              const SizedBox(width: 6),
                              _DateQuickChip(
                                label: 'Kemarin',
                                active: _isSameDay(_selectedDate, yesterday),
                                onTap: () =>
                                    setState(() => _selectedDate = yesterday),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                  ),
                                  onPressed: _pickDate,
                                  icon:
                                      const Icon(Icons.calendar_today, size: 14),
                                  label: Text(
                                    DateFormat('dd MMM yyyy', 'id_ID')
                                        .format(_selectedDate),
                                    style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // 7. BUKU KAS (3 Pill Eksplisit: Pribadi | Bisnis | Kos)
                          Row(
                            children: [
                              _BookPill(
                                label: '👤 Pribadi',
                                active: _bookType == 'personal',
                                color: AppColors.primary,
                                onTap: () =>
                                    setState(() => _bookType = 'personal'),
                              ),
                              const SizedBox(width: 6),
                              _BookPill(
                                label: '💼 Bisnis',
                                active: _bookType == 'business',
                                color: AppColors.business,
                                onTap: () =>
                                    setState(() => _bookType = 'business'),
                              ),
                              const SizedBox(width: 6),
                              _BookPill(
                                label: '🏠 Kos/Titipan',
                                active: _bookType == 'custodial',
                                color: AppColors.custodial,
                                onTap: () =>
                                    setState(() => _bookType = 'custodial'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // 8. CATATAN OPSIONAL
                          TextFormField(
                            controller: _descCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Catatan (Opsional)',
                              hintText: 'Contoh: Makan siang / Token listrik',
                            ),
                          ),
                          const SizedBox(height: 16),

                          // 9. TOMBOL SIMPAN
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: activeColor,
                            ),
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
                              _saving
                                  ? 'Menyimpan...'
                                  : (widget.editTransaction != null
                                      ? 'Simpan Perubahan'
                                      : 'Simpan Transaksi'),
                            ),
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
}

class _TypeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _TypeChip({
    required this.label,
    required this.icon,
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
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 15,
                  color: selected ? Colors.white : AppColors.bodyText(context)),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppColors.bodyText(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateQuickChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DateQuickChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.pageBg(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? AppColors.primary : AppColors.cardBorder(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : AppColors.bodyText(context),
          ),
        ),
      ),
    );
  }
}

class _BookPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _BookPill({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? color : AppColors.pageBg(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? color : AppColors.cardBorder(context),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : AppColors.bodyText(context),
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
    final color = isOver ? AppColors.expense : AppColors.income;
    final bg = isOver ? AppColors.expenseBg : AppColors.incomeBg;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.isDark(context) ? color.withValues(alpha: 0.14) : bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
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
                  ? 'Budget ${budget.categoryName} melebihi batas ${RupiahFormatter.format(budget.remainingAmount.abs())}'
                  : 'Sisa jatah ${budget.categoryName} bulan ini: ${RupiahFormatter.format(budget.remainingAmount)} dari ${RupiahFormatter.format(budget.limitAmount)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
