import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/db_account_helper.dart';
import '../data/services/finance_service.dart';
import '../data/services/reconcile_log_service.dart';
import '../data/services/smart_rule_service.dart';
import '../data/services/statement_parser_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/reconcile_history_sheet.dart';
import 'smart_rules_screen.dart';

class StatementReconcileScreen extends StatefulWidget {
  final int? initialAccountId;

  const StatementReconcileScreen({super.key, this.initialAccountId});

  @override
  State<StatementReconcileScreen> createState() =>
      _StatementReconcileScreenState();
}

class _StatementReconcileScreenState extends State<StatementReconcileScreen> {
  List<AccountModel> _accounts = [];
  List<CategoryModel> _expenseCats = [];
  List<CategoryModel> _incomeCats = [];

  int? _selectedAccountId;
  int? _defaultExpenseCatId;
  int? _defaultIncomeCatId;

  String? _fileName;
  ParsedStatementResult? _parsed;
  List<TransactionModel> _overlappingOpnameTxs = [];
  List<TransactionModel> _outsideBankTxs = [];
  final Set<int> _outsideDeleteIds = {};
  bool _replaceMode = false;
  String _rowFilter = 'all'; // all | new | duplicate
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadMaster();
  }

  Future<void> _loadMaster() async {
    setState(() => _loading = true);
    final accounts = await FinanceService.instance.getAccounts();
    final expCats = await FinanceService.instance.getCategories(type: 'expense');
    final incCats = await FinanceService.instance.getCategories(type: 'income');
    if (!mounted) return;
    setState(() {
      _accounts = accounts;
      _expenseCats = expCats;
      _incomeCats = incCats;
      _selectedAccountId = widget.initialAccountId ??
          (accounts.isNotEmpty ? accounts.first.id : null);
      _defaultExpenseCatId = _pickFallbackCategoryId(expCats);
      _defaultIncomeCatId = _pickFallbackCategoryId(incCats);
      _loading = false;
    });
  }

  int? _pickFallbackCategoryId(List<CategoryModel> cats) {
    if (cats.isEmpty) return null;
    for (final c in cats) {
      if (RegExp(r'lain-?lain|other|umum', caseSensitive: false)
          .hasMatch(c.name)) {
        return c.id;
      }
    }
    return cats.first.id;
  }

  AccountModel? get _selectedAccount {
    if (_selectedAccountId == null) return null;
    for (final a in _accounts) {
      if (a.id == _selectedAccountId) return a;
    }
    return null;
  }

  Future<void> _pickAndParseFile() async {
    if (_selectedAccount == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih dompet target terlebih dahulu.')),
      );
      return;
    }

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'csv'],
      allowMultiple: true,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;

    setState(() => _busy = true);
    try {
      final parsedList = <ParsedStatementResult>[];
      String? lastPwd;

      for (final file in picked.files) {
        Uint8List bytes;
        if (file.bytes != null) {
          bytes = file.bytes!;
        } else if (file.path != null) {
          bytes = await File(file.path!).readAsBytes();
        } else {
          continue;
        }

        final ext = (file.extension ?? '').toLowerCase();
        ParsedStatementResult single;

        if (ext == 'pdf') {
          try {
            single = StatementParserService.parsePdfBytes(
              bytes,
              password: lastPwd,
            );
          } on PdfPasswordRequiredException {
            if (!mounted) return;
            final pwd = await _askPdfPasswordDialog();
            if (pwd == null) {
              setState(() => _busy = false);
              return;
            }
            lastPwd = pwd;
            single = StatementParserService.parsePdfBytes(bytes, password: pwd);
          }
        } else {
          final text = utf8.decode(bytes, allowMalformed: true);
          single = StatementParserService.parseCsvText(text);
        }
        parsedList.add(single);
      }

      if (parsedList.isEmpty) {
        throw Exception('Tidak dapat membaca isi file yang dipilih.');
      }

      final result = StatementParserService.mergeMultipleStatements(parsedList);

      // Cocokkan dengan transaksi eksisting pada dompet terpilih agar anti-duplikat!
      await _rematchDuplicates(result);

      if (!mounted) return;
      setState(() {
        _fileName = picked.files.length == 1
            ? picked.files.first.name
            : '${picked.files.length} file (${picked.files.first.name} + ...)';
        _parsed = result;
        _rowFilter = 'all';
      });

      if (result.rows.isEmpty && result.closingBalance == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Tidak ditemukan tabel mutasi di file ini. Pastikan file adalah e-Statement PDF asli (bukan hasil scan gambar) atau file CSV.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal membaca file: ${e.toString().replaceFirst('Exception: ', '')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rematchDuplicates(ParsedStatementResult result) async {
    final accId = _selectedAccountId;
    final acc = _selectedAccount;
    if (accId == null || acc == null) return;

    // Simpan nomor rekening otomatis jika terbaca di PDF & belum tersimpan di dompet
    if (result.accountNumber != null &&
        result.accountNumber!.length >= 6 &&
        acc.accountNumber.isEmpty) {
      await DbAccountHelper.saveAccountNumber(accId, result.accountNumber!);
    }

    final existing = await FinanceService.instance.getTransactions(
      accountId: accId,
      limit: 5000,
    );
    StatementParserService.markExistingDuplicates(result.rows, existing);

    // Deteksi transaksi Opname / Selisih Kas lama di rentang tanggal PDF (risiko potong ganda!)
    String? minDate;
    String? maxDate;
    for (final r in result.rows) {
      if (minDate == null || r.date.compareTo(minDate) < 0) minDate = r.date;
      if (maxDate == null || r.date.compareTo(maxDate) > 0) maxDate = r.date;
    }
    _overlappingOpnameTxs = existing.where((tx) {
      final desc = tx.description.toLowerCase();
      final cat = (tx.categoryName ?? '').toLowerCase();
      final isOpname = desc.contains('[opname]') ||
          desc.contains('opname') ||
          cat.contains('selisih') ||
          cat.contains('opname');
      if (!isOpname) return false;
      if (minDate != null && maxDate != null) {
        return tx.date.compareTo(minDate) >= 0 && tx.date.compareTo(maxDate) <= 0;
      }
      return true;
    }).toList();

    // Deteksi catatan manual di HP yang TIDAK ada di mutasi PDF bank
    _outsideBankTxs = StatementParserService.findManualTransactionsOutsideStatement(
      parsedRows: result.rows,
      existingAccountTxs: existing,
    );
    _outsideDeleteIds.removeWhere(
      (id) => !_outsideBankTxs.any((t) => t.id == id),
    );

    // Fase 1: Terapkan Aturan Pintar (Smart Rules) milik pengguna
    final rules = await SmartRuleService.instance.getRules(activeOnly: true);
    SmartRuleService.applyRulesToRows(
      rows: result.rows,
      rules: rules,
      accountId: accId,
    );

    // Fase 1b: Saran Kategori Bawaan Otomatis (merchant Indonesia) + penandaan QRIS tanpa nama
    StatementParserService.applyBuiltInCategorySuggestions(
      rows: result.rows,
      expenseCats: _expenseCats,
      incomeCats: _incomeCats,
    );

    // Fase 2: Deteksi Pindah Saldo Antar Rekening Sendiri + Admin BI-Fast
    final allTxs = await FinanceService.instance.getTransactions(limit: 5000);
    StatementParserService.detectCrossBankTransfersAndFees(
      parsedRows: result.rows,
      sourceAccount: acc,
      allAccounts: _accounts,
      otherAccountsTxs: allTxs,
    );

    // Fase 2b: Deteksi Tarik Tunai ATM -> Transfer Otomatis ke Dompet Tunai (+ admin ATM)
    StatementParserService.detectAtmWithdrawalsToCash(
      parsedRows: result.rows,
      sourceAccount: acc,
      allAccounts: _accounts,
    );
  }

  String? _categoryNameById(int? id, String type) {
    if (id == null) return null;
    final list = type == 'income' ? _incomeCats : _expenseCats;
    for (final c in list) {
      if (c.id == id) return c.name;
    }
    return null;
  }

  Future<void> _editRowCategoryAndNote(StatementMutationRow row) async {
    final cats = row.type == 'income' ? _incomeCats : _expenseCats;
    final descCtrl = TextEditingController(text: row.description);
    int? chosenCatId = row.categoryId ??
        (row.type == 'income' ? _defaultIncomeCatId : _defaultExpenseCatId);
    bool saveAsRule = false;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            decoration: BoxDecoration(
              color: AppColors.cardBg(ctx),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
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
                        color: AppColors.cardBorder(ctx),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Atur Kategori & Catatan',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.titleText(ctx),
                        ),
                      ),
                      Text(
                        '${row.type == 'income' ? '+' : '-'}${RupiahFormatter.format(row.amount)}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: row.type == 'income'
                              ? AppColors.income
                              : AppColors.expense,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    decoration: InputDecoration(
                      labelText: row.isOpaqueQris
                          ? 'Ganti Kode QRIS dengan Catatan (opsional)'
                          : 'Keterangan Transaksi',
                      hintText: 'Contoh: Makan Siang / Kopi / Parkir',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Pilih Kategori (${row.type == 'income' ? 'Pemasukan' : 'Pengeluaran'}):',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.mutedText(ctx),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: cats.map((c) {
                      final active = chosenCatId == c.id;
                      return ChoiceChip(
                        label: Text(c.name, style: const TextStyle(fontSize: 11.5)),
                        selected: active,
                        onSelected: (_) => setSheet(() => chosenCatId = c.id),
                      );
                    }).toList(),
                  ),
                  if (!row.isOpaqueQris) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: saveAsRule,
                      onChanged: (v) => setSheet(() => saveAsRule = v ?? false),
                      title: const Text(
                        'Ingat kategori ini untuk merchant serupa bulan depan',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Terapkan ke Baris Ini'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (applied == true) {
      final newDesc = descCtrl.text.trim();
      setState(() {
        if (newDesc.isNotEmpty) {
          row.description = newDesc;
          row.isOpaqueQris = StatementParserService.isOpaqueQrisDescription(newDesc);
        }
        row.categoryId = chosenCatId;
        row.isAutoCategorized = false;
      });
      if (saveAsRule && chosenCatId != null && !row.isOpaqueQris) {
        final kw = SmartRuleService.suggestKeywordFromDescription(row.description);
        if (kw.isNotEmpty) {
          await SmartRuleService.instance.saveRule(
            keyword: kw,
            accountId: _selectedAccountId,
            direction: row.type,
            categoryId: chosenCatId,
          );
          if (_parsed != null) await _rematchDuplicates(_parsed!);
          if (mounted) {
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Aturan "$kw" disimpan untuk impor berikutnya ✓')),
            );
          }
        }
      }
    }
  }

  Future<void> _quickCreateRuleForRow(StatementMutationRow row) async {
    final kwCtrl = TextEditingController(
      text: SmartRuleService.suggestKeywordFromDescription(row.description),
    );
    final cats = row.type == 'income' ? _incomeCats : _expenseCats;
    int? selectedCatId = row.categoryId ??
        (row.type == 'income' ? _defaultIncomeCatId : _defaultExpenseCatId);
    String selectedBook = row.bookType ?? '';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Ingat Aturan Pintar?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: kwCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kata Kunci Merchant / Deskripsi',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: selectedCatId,
                  decoration: const InputDecoration(labelText: 'Kategori Otomatis'),
                  items: cats
                      .map((c) => DropdownMenuItem<int?>(
                            value: c.id,
                            child: Text(c.name, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setDlg(() => selectedCatId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedBook,
                  decoration: const InputDecoration(labelText: 'Buku Kas'),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Ikuti bawaan dompet')),
                    DropdownMenuItem(value: 'personal', child: Text('Pribadi')),
                    DropdownMenuItem(value: 'custodial', child: Text('Dana Kos / Titipan')),
                    DropdownMenuItem(value: 'business', child: Text('Buku Bisnis')),
                  ],
                  onChanged: (v) => setDlg(() => selectedBook = v ?? ''),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (kwCtrl.text.trim().isEmpty) return;
                await SmartRuleService.instance.saveRule(
                  keyword: kwCtrl.text.trim(),
                  accountId: _selectedAccountId,
                  direction: row.type,
                  categoryId: selectedCatId,
                  bookType: selectedBook.isEmpty ? null : selectedBook,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Simpan Aturan'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && _parsed != null) {
      await _rematchDuplicates(_parsed!);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aturan pintar disimpan & diterapkan ke daftar mutasi ✓'),
          ),
        );
      }
    }
  }

  Future<String?> _askPdfPasswordDialog() async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PDF Terkunci Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan password PDF e-Statement bank Anda (biasanya DDMMYYYY tanggal lahir):',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Password PDF',
                prefixIcon: Icon(Icons.lock_outline_rounded),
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
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Buka PDF'),
          ),
        ],
      ),
    );
  }

  Future<void> _opnameToClosingBalance() async {
    final acc = _selectedAccount;
    final closing = _parsed?.closingBalance;
    if (acc == null || closing == null) return;

    final diff = closing - acc.balance;
    if (diff == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saldo dompet sudah 100% cocok dengan PDF/CSV ✓')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Opname ke Saldo Akhir e-Statement?'),
        content: Text(
          'Dompet: ${acc.name}\n'
          'Saldo Aplikasi: ${RupiahFormatter.format(acc.balance)}\n'
          'Saldo Akhir ${_parsed!.bankLabel}: ${RupiahFormatter.format(closing)}\n'
          'Selisih: ${diff >= 0 ? '+' : '-'}${RupiahFormatter.format(diff.abs())}\n\n'
          'Selisih akan dicatat sebagai transaksi Penyesuaian Opname agar riwayat tetap berjejak.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Sesuaikan Saldo'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await FinanceService.instance.opnameAccountBalance(
        account: acc,
        actualPhysicalBalance: closing,
        note: 'Opname e-Statement ${_parsed!.bankLabel} (${_fileName ?? ''})',
      );
      await _loadMaster();
      if (_parsed != null) await _rematchDuplicates(_parsed!);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saldo ${acc.name} berhasil disesuaikan ke ${RupiahFormatter.format(closing)} ✓',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelOverlappingOpnames() async {
    if (_overlappingOpnameTxs.isEmpty) return;
    final total = _overlappingOpnameTxs.fold<int>(0, (s, t) => s + t.amount);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Opname / Selisih Lama?'),
        content: Text(
          'Ditemukan ${_overlappingOpnameTxs.length} transaksi Opname / Selisih Kas (total ${RupiahFormatter.format(total)}) pada rentang tanggal PDF ini.\n\n'
          'Membatalkan opname lama sebelum mengimpor mutasi PDF mencegah saldo terpotong 2 kali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Batalkan Opname Lama'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      for (final tx in _overlappingOpnameTxs) {
        if (tx.id != null) {
          await FinanceService.instance.deleteTransaction(tx.id!);
        }
      }
      await _loadMaster();
      if (_parsed != null) await _rematchDuplicates(_parsed!);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Opname lama dibatalkan & saldo dikembalikan ✓'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _executeReplacePeriodImport(
    AccountModel acc,
    ParsedStatementResult parsed,
  ) async {
    final activeRows =
        parsed.rows.where((r) => !r.isAbsorbedAdminFee).toList();
    if (activeRows.isEmpty) return;

    String minDate = activeRows.first.date;
    String maxDate = activeRows.first.date;
    for (final r in activeRows) {
      if (r.date.compareTo(minDate) < 0) minDate = r.date;
      if (r.date.compareTo(maxDate) > 0) maxDate = r.date;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Replace Periode dengan PDF Bank?'),
        content: Text(
          'Dompet: ${acc.name}\n'
          'Periode PDF: $minDate s/d $maxDate\n'
          '• Opname/Selisih lama periode ini (${_overlappingOpnameTxs.length} tx) dibersihkan.\n'
          '• Catatan di luar PDF yang ditandai hapus (${_outsideDeleteIds.length} tx) dihapus.\n'
          '• Mutasi periode ini diganti bersih dengan ${activeRows.length} baris resmi dari PDF.\n\n'
          'Semua aksi tercatat di Log & bisa di-Undo (Ctrl+Z).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Replace Sekarang'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      final balanceBefore = acc.balance;
      final existing = await FinanceService.instance.getTransactions(
        accountId: acc.id!,
        limit: 5000,
      );
      final outsideKeepIds = _outsideBankTxs
          .where((t) => t.id != null && !_outsideDeleteIds.contains(t.id!))
          .map((t) => t.id!)
          .toSet();

      // 1. Bersihkan transaksi lama pada rentang tanggal PDF (kecuali catatan manual luar bank yang dipertahankan)
      for (final tx in existing) {
        if (tx.id == null) continue;
        if (tx.date.compareTo(minDate) < 0 || tx.date.compareTo(maxDate) > 0) {
          continue;
        }
        if (outsideKeepIds.contains(tx.id!)) continue;
        await FinanceService.instance.deleteTransaction(tx.id!);
      }

      // 2. Masukkan seluruh baris resmi dari PDF Bank secara ACID
      final createdIds = <int>[];
      for (final row in activeRows) {
        final isTransfer =
            row.importAsTransfer && row.suggestedTransferAccountId != null;
        final catId = isTransfer
            ? null
            : (row.categoryId ??
                (row.type == 'income'
                    ? _defaultIncomeCatId
                    : _defaultExpenseCatId));
        final txId = await FinanceService.instance.addTransaction(
          accountId: acc.id!,
          toAccountId: isTransfer ? row.suggestedTransferAccountId : null,
          categoryId: catId,
          type: isTransfer ? 'transfer' : row.type,
          amount: row.amount,
          adminFee: isTransfer ? row.pairedAdminFee : 0,
          bookType: row.bookType ?? acc.bookType,
          date: row.date,
          description: row.description,
        );
        createdIds.add(txId);
      }

      // 3. Jika PDF memiliki Saldo Akhir, selaraskan sisa selisih saldo awal (sebelum minDate) via Opname Murni
      final updatedAccounts = await FinanceService.instance.getAccounts();
      final freshAcc = updatedAccounts.firstWhere(
        (a) => a.id == acc.id,
        orElse: () => acc,
      );
      int finalBalance = freshAcc.balance;
      if (parsed.closingBalance != null &&
          freshAcc.balance != parsed.closingBalance!) {
        await FinanceService.instance.opnameAccountBalance(
          account: freshAcc,
          actualPhysicalBalance: parsed.closingBalance!,
          note: 'Penyelarasan saldo akhir PDF ${parsed.bankLabel} ($minDate..$maxDate)',
        );
        finalBalance = parsed.closingBalance!;
      }

      await ReconcileLogService.instance.recordLog(
        accountId: acc.id!,
        accountName: acc.name,
        actionType: parsed.sourceType == 'csv' ? 'import_csv' : 'import_pdf',
        fileName: _fileName ?? parsed.bankLabel,
        txIds: createdIds,
        balanceBefore: balanceBefore,
        balanceAfter: finalBalance,
        note: 'Replace Periode ($minDate s/d $maxDate) · ${createdIds.length} mutasi',
      );

      await _loadMaster();
      await _rematchDuplicates(parsed);
      if (!mounted) return;
      setState(() => _replaceMode = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Replace Periode selesai! ${createdIds.length} mutasi resmi diterapkan & saldo ${acc.name} = ${RupiahFormatter.format(finalBalance)} ✓',
          ),
          action: SnackBarAction(
            label: 'Riwayat / Undo',
            onPressed: _openHistorySheet,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal Replace Periode: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openHistorySheet() async {
    final acc = _selectedAccount;
    await ReconcileHistorySheet.show(
      context,
      accountId: acc?.id,
      accountName: acc?.name,
      onChanged: () async {
        await _loadMaster();
        if (_parsed != null) await _rematchDuplicates(_parsed!);
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _importSelectedRows() async {
    final acc = _selectedAccount;
    final parsed = _parsed;
    if (acc == null || parsed == null) return;

    if (_replaceMode) {
      await _executeReplacePeriodImport(acc, parsed);
      return;
    }

    final selectedRows = parsed.rows.where((r) => r.selected).toList();
    if (selectedRows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Centang minimal 1 mutasi untuk diimpor.')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Impor ${selectedRows.length} Mutasi?'),
        content: Text(
          'Sebanyak ${selectedRows.length} transaksi terpilih akan ditambahkan ke dompet ${acc.name} dan otomatis memperbarui saldo dompet secara ACID.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Impor Sekarang'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      final balanceBefore = acc.balance;
      final createdTxIds = <int>[];
      int netDelta = 0;

      for (final row in selectedRows) {
        if (row.isAbsorbedAdminFee) continue;
        final isTransfer =
            row.importAsTransfer && row.suggestedTransferAccountId != null;
        final catId = isTransfer
            ? null
            : (row.categoryId ??
                (row.type == 'income'
                    ? _defaultIncomeCatId
                    : _defaultExpenseCatId));
        final txId = await FinanceService.instance.addTransaction(
          accountId: acc.id!,
          toAccountId: isTransfer ? row.suggestedTransferAccountId : null,
          categoryId: catId,
          type: isTransfer ? 'transfer' : row.type,
          amount: row.amount,
          adminFee: isTransfer ? row.pairedAdminFee : 0,
          bookType: row.bookType ?? acc.bookType,
          date: row.date,
          description: row.description,
        );
        createdTxIds.add(txId);
        if (isTransfer) {
          netDelta -= (row.amount + row.pairedAdminFee);
        } else if (row.type == 'income') {
          netDelta += row.amount;
        } else {
          netDelta -= row.amount;
        }
      }

      if (createdTxIds.isNotEmpty) {
        await ReconcileLogService.instance.recordLog(
          accountId: acc.id!,
          accountName: acc.name,
          actionType: parsed.sourceType == 'csv' ? 'import_csv' : 'import_pdf',
          fileName: _fileName ?? parsed.bankLabel,
          txIds: createdTxIds,
          balanceBefore: balanceBefore,
          balanceAfter: balanceBefore + netDelta,
          note: 'Impor ${createdTxIds.length} mutasi ${parsed.bankLabel}',
        );
      }

      await _loadMaster();
      await _rematchDuplicates(parsed);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${createdTxIds.length} mutasi berhasil diimpor ke ${acc.name} ✓',
          ),
          action: SnackBarAction(
            label: 'Riwayat / Undo',
            onPressed: _openHistorySheet,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengimpor mutasi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final acc = _selectedAccount;
    final parsed = _parsed;
    final allRows = parsed?.rows ?? [];
    final newCount = allRows.where((r) => !r.isDuplicate).length;
    final dupCount = allRows.where((r) => r.isDuplicate).length;
    final selectedCount = allRows.where((r) => r.selected).length;

    final visibleRows = allRows.where((r) {
      if (_rowFilter == 'new') return !r.isDuplicate;
      if (_rowFilter == 'duplicate') return r.isDuplicate;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Opname & Import PDF / CSV'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Riwayat & Undo (Ctrl+Z)',
            onPressed: _openHistorySheet,
          ),
          IconButton(
            icon: const Icon(Icons.auto_awesome_rounded),
            tooltip: 'Kelola Aturan Pintar',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SmartRulesScreen()),
              );
              if (_parsed != null) {
                await _rematchDuplicates(_parsed!);
                if (mounted) setState(() {});
              }
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                // 1. PILIH DOMPET & FILE PDF/CSV
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: AppColors.orangeSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.picture_as_pdf_rounded,
                                color: AppColors.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Rekonsiliasi Mutasi Bank (Offline)',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.titleText(context),
                                    ),
                                  ),
                                  Text(
                                    'Mendukung PDF e-Statement BRI/BRImo, Bank Jago, blu BCA Digital, Ollin Bank Nagari, BCA, Mandiri, BNI, BSI, SeaBank & CSV (anti-duplikat).',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.mutedText(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedAccountId,
                          decoration: const InputDecoration(
                            labelText: 'Dompet Target',
                            prefixIcon: Icon(Icons.account_balance_wallet_outlined),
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
                          onChanged: (v) async {
                            setState(() => _selectedAccountId = v);
                            if (_parsed != null) {
                              await _rematchDuplicates(_parsed!);
                              if (mounted) setState(() {});
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _busy ? null : _pickAndParseFile,
                            icon: _busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.upload_file_rounded),
                            label: Text(
                              _fileName == null
                                  ? 'Pilih 1 atau Banyak File PDF / CSV (mis. Nov + Des)'
                                  : 'Ganti File: $_fileName',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (parsed != null && acc != null) ...[
                  const SizedBox(height: 12),

                  // 2. RINGKASAN SALDO & OPNAME CEPAT DARI PDF/CSV
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ringkasan ${parsed.bankLabel}${parsed.period != null ? ' · ${parsed.period}' : ''}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.titleText(context),
                            ),
                          ),
                          if (parsed.accountNumber != null)
                            Text(
                              'No. Rekening: ${parsed.accountNumber}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.mutedText(context),
                              ),
                            ),
                          const Divider(height: 18),
                          // Pilihan Mode Impor: Tambah Baru vs Replace Periode PDF
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ChoiceChip(
                                label: const Text('➕ Tambah yg Baru',
                                    style: TextStyle(fontSize: 11.5)),
                                selected: !_replaceMode,
                                onSelected: (_) =>
                                    setState(() => _replaceMode = false),
                              ),
                              ChoiceChip(
                                label: const Text('🔄 Replace Periode PDF',
                                    style: TextStyle(fontSize: 11.5)),
                                selected: _replaceMode,
                                onSelected: (_) =>
                                    setState(() => _replaceMode = true),
                              ),
                            ],
                          ),
                          if (_replaceMode) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.transfer.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.transfer.withValues(alpha: 0.35),
                                ),
                              ),
                              child: const Text(
                                'Mode Replace: mengganti seluruh mutasi pada periode PDF dengan data resmi bank + menyelaraskan saldo akhir otomatis (Opname lama dibersihkan).',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          if (_outsideBankTxs.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.warning.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.warning.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '📝 ${_outsideBankTxs.length} Catatan Manual di Luar PDF Bank',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.warning,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Tercatat di HP pada periode ini namun tidak ada di mutasi bank. Centang jika ingin ikut dihapus saat Replace:',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.mutedText(context),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ..._outsideBankTxs.take(10).map((tx) {
                                    final tid = tx.id;
                                    final markedDel = tid != null &&
                                        _outsideDeleteIds.contains(tid);
                                    return CheckboxListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      controlAffinity:
                                          ListTileControlAffinity.leading,
                                      value: markedDel,
                                      onChanged: tid == null
                                          ? null
                                          : (v) {
                                              setState(() {
                                                if (v == true) {
                                                  _outsideDeleteIds.add(tid);
                                                } else {
                                                  _outsideDeleteIds.remove(tid);
                                                }
                                              });
                                            },
                                      title: Text(
                                        '${tx.categoryName ?? tx.type} · ${RupiahFormatter.format(tx.amount)}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${tx.date}${tx.description.isNotEmpty ? ' · ${tx.description}' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 10.5),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          _StatRow(
                            'Saldo Aplikasi (${acc.name})',
                            RupiahFormatter.format(acc.balance),
                          ),
                          if (parsed.closingBalance != null) ...[
                            const SizedBox(height: 6),
                            _StatRow(
                              'Saldo Akhir di File',
                              RupiahFormatter.format(parsed.closingBalance!),
                              valueColor: AppColors.primary,
                            ),
                            const SizedBox(height: 6),
                            _StatRow(
                              'Selisih (File − Aplikasi)',
                              '${(parsed.closingBalance! - acc.balance) >= 0 ? '+' : '-'}${RupiahFormatter.format((parsed.closingBalance! - acc.balance).abs())}',
                              valueColor:
                                  parsed.closingBalance! == acc.balance
                                      ? AppColors.income
                                      : AppColors.expense,
                            ),
                            const SizedBox(height: 10),
                            // Simulasi saldo setelah impor mutasi terpilih
                            Builder(
                              builder: (_) {
                                int selectedDelta = 0;
                                int effCount = 0;
                                for (final r in allRows) {
                                  if (!r.selected || r.isAbsorbedAdminFee) {
                                    continue;
                                  }
                                  effCount++;
                                  if (r.importAsTransfer &&
                                      r.suggestedTransferAccountId != null) {
                                    selectedDelta -=
                                        (r.amount + r.pairedAdminFee);
                                  } else if (r.type == 'income') {
                                    selectedDelta += r.amount;
                                  } else {
                                    selectedDelta -= r.amount;
                                  }
                                }
                                if (effCount == 0) {
                                  return const SizedBox.shrink();
                                }
                                final estimatedAfter =
                                    acc.balance + selectedDelta;
                                final isNegative = estimatedAfter < 0;
                                final matchesPdf = parsed.closingBalance !=
                                        null &&
                                    estimatedAfter == parsed.closingBalance!;
                                return Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: (isNegative
                                            ? AppColors.expense
                                            : (matchesPdf
                                                ? AppColors.income
                                                : AppColors.warning))
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: (isNegative
                                              ? AppColors.expense
                                              : (matchesPdf
                                                  ? AppColors.income
                                                  : AppColors.warning))
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _StatRow(
                                        'Estimasi Saldo Setelah Impor ($effCount tx)',
                                        RupiahFormatter.format(estimatedAfter),
                                        valueColor: isNegative
                                            ? AppColors.expense
                                            : (matchesPdf
                                                ? AppColors.income
                                                : AppColors.primary),
                                      ),
                                      if (isNegative) ...[
                                        const SizedBox(height: 4),
                                        const Text(
                                          '⚠️ Peringatan: Estimasi saldo menjadi MINUS! Periksa apakah ada transaksi Opname/Selisih Kas lama atau mutasi dobel sebelum klik Impor.',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.expense,
                                          ),
                                        ),
                                      ] else if (matchesPdf) ...[
                                        const SizedBox(height: 4),
                                        const Text(
                                          '✓ Estimasi saldo 100% cocok dengan Saldo Akhir di PDF!',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.income,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                            if (_overlappingOpnameTxs.isNotEmpty) ...[
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.expense.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.expense.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '⚠️ Terdeteksi ${_overlappingOpnameTxs.length} Opname / Selisih Kas Lama di Periode Ini',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.expense,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Total ${RupiahFormatter.format(_overlappingOpnameTxs.fold<int>(0, (s, t) => s + t.amount))}. Jika tetap mengimpor PDF tanpa membatalkan opname lama, saldo bisa terpotong 2 kali.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.titleText(context),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.expense,
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : _cancelOverlappingOpnames,
                                        icon: const Icon(
                                          Icons.delete_sweep_outlined,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Batalkan Opname Lama Dulu',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _opnameToClosingBalance,
                                icon: const Icon(Icons.fact_check_outlined, size: 18),
                                label: Text(
                                  'Opname Saldo ke ${RupiahFormatter.format(parsed.closingBalance!)}',
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. KATEGORI DEFAULT & FILTER BARIS MUTASI
                  if (allRows.isNotEmpty) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daftar Mutasi Terbaca (${allRows.length} baris)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.titleText(context),
                              ),
                            ),
                            const SizedBox(height: 8),
                            // Ringkasan pembagian kategori otomatis untuk baris terpilih
                            Builder(
                              builder: (_) {
                                final sel = allRows
                                    .where((r) =>
                                        r.selected &&
                                        !r.isAbsorbedAdminFee &&
                                        !r.importAsTransfer)
                                    .toList();
                                final counts = <String, int>{};
                                for (final r in sel) {
                                  final cid = r.categoryId ??
                                      (r.type == 'income'
                                          ? _defaultIncomeCatId
                                          : _defaultExpenseCatId);
                                  final cname =
                                      _categoryNameById(cid, r.type) ??
                                          'Lain-lain';
                                  counts[cname] = (counts[cname] ?? 0) + 1;
                                }
                                final sortedEntries = counts.entries.toList()
                                  ..sort((a, b) => b.value.compareTo(a.value));
                                if (sortedEntries.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                return Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.subtleBg(context),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.cardBorder(context),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '✨ Kategori Otomatis (${sel.length} mutasi terpilih · ketuk baris jika ingin ubah):',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.mutedText(context),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 5,
                                        children: sortedEntries
                                            .map(
                                              (e) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppColors.primary
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  '${e.value}× ${e.key}',
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: AppColors.primary,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            Theme(
                              data: Theme.of(context)
                                  .copyWith(dividerColor: Colors.transparent),
                              child: ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(
                                  'Kategori Cadangan (hanya jika tidak terdeteksi)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.mutedText(context),
                                  ),
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: DropdownButtonFormField<int>(
                                            initialValue: _defaultExpenseCatId,
                                            isDense: true,
                                            decoration: const InputDecoration(
                                              labelText: 'Cadangan Keluar',
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 8,
                                              ),
                                            ),
                                            items: _expenseCats
                                                .map((c) => DropdownMenuItem(
                                                      value: c.id,
                                                      child: Text(
                                                        c.name,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                            fontSize: 12),
                                                      ),
                                                    ))
                                                .toList(),
                                            onChanged: (v) => setState(() =>
                                                _defaultExpenseCatId = v),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: DropdownButtonFormField<int>(
                                            initialValue: _defaultIncomeCatId,
                                            isDense: true,
                                            decoration: const InputDecoration(
                                              labelText: 'Cadangan Masuk',
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 8,
                                              ),
                                            ),
                                            items: _incomeCats
                                                .map((c) => DropdownMenuItem(
                                                      value: c.id,
                                                      child: Text(
                                                        c.name,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                            fontSize: 12),
                                                      ),
                                                    ))
                                                .toList(),
                                            onChanged: (v) => setState(() =>
                                                _defaultIncomeCatId = v),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ChoiceChip(
                                  label: Text('Semua (${allRows.length})'),
                                  selected: _rowFilter == 'all',
                                  onSelected: (_) =>
                                      setState(() => _rowFilter = 'all'),
                                ),
                                ChoiceChip(
                                  label: Text('Belum Tercatat ($newCount)'),
                                  selected: _rowFilter == 'new',
                                  onSelected: (_) =>
                                      setState(() => _rowFilter = 'new'),
                                ),
                                ChoiceChip(
                                  label: Text('Sudah Ada ($dupCount)'),
                                  selected: _rowFilter == 'duplicate',
                                  onSelected: (_) =>
                                      setState(() => _rowFilter = 'duplicate'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      for (final r in allRows) {
                                        r.selected = !r.isDuplicate;
                                      }
                                    });
                                  },
                                  child: const Text('Pilih yg Baru Saja',
                                      style: TextStyle(fontSize: 11.5)),
                                ),
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      for (final r in allRows) {
                                        r.selected = false;
                                      }
                                    });
                                  },
                                  child: const Text('Batal Semua',
                                      style: TextStyle(fontSize: 11.5)),
                                ),
                              ],
                            ),
                            const Divider(height: 8),
                            ...visibleRows.map((row) {
                              final isInc = row.type == 'income';
                              final isTrf = row.importAsTransfer &&
                                  row.suggestedTransferAccountId != null;
                              return CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                controlAffinity: ListTileControlAffinity.leading,
                                value: row.selected,
                                onChanged: row.isAbsorbedAdminFee
                                    ? null
                                    : (v) => setState(
                                          () => row.selected = v ?? false,
                                        ),
                                title: Text(
                                  row.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    decoration: row.isAbsorbedAdminFee
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 2),
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          row.date,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: row.isAbsorbedAdminFee
                                                ? Colors.blueGrey
                                                    .withValues(alpha: 0.16)
                                                : (row.isDuplicate
                                                    ? AppColors.income
                                                        .withValues(alpha: 0.14)
                                                    : AppColors.primary
                                                        .withValues(alpha: 0.14)),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            row.isAbsorbedAdminFee
                                                ? 'Digabung Admin Transfer'
                                                : (row.isDuplicate
                                                    ? 'Sudah Ada'
                                                    : 'Baru'),
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: row.isAbsorbedAdminFee
                                                  ? Colors.blueGrey
                                                  : (row.isDuplicate
                                                      ? AppColors.income
                                                      : AppColors.primary),
                                            ),
                                          ),
                                        ),
                                        if (row.matchedRuleKeyword != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.purple
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '✨ ${row.matchedRuleKeyword}',
                                              style: const TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.purple,
                                              ),
                                            ),
                                          ),
                                        if (row.suggestedTransferAccountId !=
                                            null)
                                          InkWell(
                                            onTap: () => setState(() =>
                                                row.importAsTransfer =
                                                    !row.importAsTransfer),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: (isTrf
                                                        ? AppColors.transfer
                                                        : Colors.grey)
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                isTrf
                                                    ? '🔄 Transfer → ${row.suggestedTransferAccountName}${row.pairedAdminFee > 0 ? ' (+Admin ${RupiahFormatter.format(row.pairedAdminFee)})' : ''}'
                                                    : 'Ubah ke Transfer?',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: isTrf
                                                      ? AppColors.transfer
                                                      : Colors.blueGrey,
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (!row.isAbsorbedAdminFee && !isTrf)
                                          InkWell(
                                            borderRadius: BorderRadius.circular(6),
                                            onTap: () => _editRowCategoryAndNote(row),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: (row.isOpaqueQris
                                                        ? AppColors.warning
                                                        : (row.categoryId != null
                                                            ? (row.isAutoCategorized
                                                                ? AppColors.income
                                                                : AppColors.primary)
                                                            : Colors.blueGrey))
                                                    .withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                row.isOpaqueQris
                                                    ? '⚠️ QRIS → ${_categoryNameById(row.categoryId, row.type) ?? 'Lain-lain'} ▾'
                                                    : (row.categoryId != null
                                                        ? '🏷️ ${_categoryNameById(row.categoryId, row.type) ?? 'Kategori'}${row.isAutoCategorized ? ' (Auto)' : ''} ▾'
                                                        : '🏷️ Cadangan · Ubah ▾'),
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: row.isOpaqueQris
                                                      ? AppColors.warning
                                                      : (row.categoryId != null
                                                          ? (row.isAutoCategorized
                                                              ? AppColors.income
                                                              : AppColors.primary)
                                                          : Colors.blueGrey),
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (!row.isAbsorbedAdminFee)
                                          InkWell(
                                            onTap: () =>
                                                _quickCreateRuleForRow(row),
                                            child: const Text(
                                              '+ Aturan',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                                secondary: Text(
                                  '${isTrf ? '⇄' : (isInc ? '+' : '-')}${RupiahFormatter.format(row.amount)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: isTrf
                                        ? AppColors.transfer
                                        : (isInc
                                            ? AppColors.income
                                            : AppColors.expense),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
      bottomNavigationBar: (parsed != null && (_replaceMode || selectedCount > 0))
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : _importSelectedRows,
                  icon: Icon(_replaceMode
                      ? Icons.sync_rounded
                      : Icons.download_done_rounded),
                  label: Text(_replaceMode
                      ? 'Replace Periode (${allRows.where((r) => !r.isAbsorbedAdminFee).length} Mutasi Resmi)'
                      : 'Impor $selectedCount Mutasi Terpilih'),
                ),
              ),
            )
          : null,
    );
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _StatRow(this.label, this.value, {this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: AppColors.mutedText(context)),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: valueColor ?? AppColors.titleText(context),
          ),
        ),
      ],
    );
  }
}
