import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/transaction_sheet.dart';

class TransactionsScreen extends StatefulWidget {
  final String bookType;
  final int refreshToken;
  final VoidCallback onChanged;

  const TransactionsScreen({
    super.key,
    required this.bookType,
    required this.refreshToken,
    required this.onChanged,
  });

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _searchCtrl = TextEditingController();
  String _typeFilter = 'all';
  int? _accountFilterId;
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;
  bool _allPeriods = false;

  bool _selectionMode = false;
  final Set<int> _selectedIds = {};

  List<AccountModel> _accounts = [];
  List<TransactionModel> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TransactionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookType != widget.bookType ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final accs = await FinanceService.instance.getAccounts();
    final list = await FinanceService.instance.getTransactions(
      bookType: widget.bookType,
      typeFilter: _typeFilter,
      accountId: _accountFilterId,
      month: _allPeriods ? null : _month,
      year: _allPeriods ? null : _year,
      search: _searchCtrl.text,
      limit: 400,
    );
    if (mounted) {
      setState(() {
        _accounts = accs;
        _items = list;
        _loading = false;
      });
    }
  }

  Future<void> _openEdit(TransactionModel t) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionSheet(
        editTransaction: t,
        onSaved: () {
          widget.onChanged();
          _load();
        },
      ),
    );
  }

  Future<void> _confirmDelete(TransactionModel t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi?'),
        content: Text(
          'Transaksi ${RupiahFormatter.format(t.amount)} akan dihapus dan saldo dompet otomatis dikembalikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true && t.id != null) {
      await FinanceService.instance.deleteTransaction(t.id!);
      widget.onChanged();
      await _load();
    }
  }

  Future<void> _confirmBulkDelete() async {
    if (_selectedIds.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${_selectedIds.length} Transaksi?'),
        content: const Text(
          'Seluruh transaksi terpilih akan dihapus dan saldo dompet yang terpengaruh akan otomatis dihitung ulang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.expense,
              minimumSize: const Size(90, 40),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await FinanceService.instance
          .bulkDeleteTransactions(_selectedIds.toList());
      setState(() {
        _selectionMode = false;
        _selectedIds.clear();
      });
      widget.onChanged();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<TransactionModel>>{};
    for (final t in _items) {
      grouped.putIfAbsent(t.date, () => []).add(t);
    }
    final dates = grouped.keys.toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontFamily: AppColors.fontFamily,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.titleText(context),
                      ),
                      children: const [
                        TextSpan(text: 'Arus '),
                        TextSpan(
                          text: 'Kas',
                          style: TextStyle(color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
                  if (_selectionMode)
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setState(() {
                            _selectionMode = false;
                            _selectedIds.clear();
                          }),
                          child: const Text('Batal'),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.expense,
                            minimumSize: const Size(0, 36),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed:
                              _selectedIds.isEmpty ? null : _confirmBulkDelete,
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: Text('Hapus (${_selectedIds.length})',
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ],
                    )
                  else
                    TextButton.icon(
                      onPressed: _items.isEmpty
                          ? null
                          : () => setState(() => _selectionMode = true),
                      icon: const Icon(Icons.checklist_rounded, size: 17),
                      label: const Text('Pilih Massal',
                          style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              // Filter Periode & Dompet
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int?>(
                      initialValue: _allPeriods ? null : _month,
                      isDense: true,
                      decoration: const InputDecoration(
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Semua Bulan',
                              style: TextStyle(fontSize: 12)),
                        ),
                        ...List.generate(12, (i) {
                          final m = i + 1;
                          return DropdownMenuItem<int?>(
                            value: m,
                            child: Text(
                              DateFormat('MMM yyyy', 'id_ID')
                                  .format(DateTime(_year, m, 1)),
                              style: const TextStyle(fontSize: 12),
                            ),
                          );
                        }),
                      ],
                      onChanged: (v) {
                        setState(() {
                          if (v == null) {
                            _allPeriods = true;
                          } else {
                            _allPeriods = false;
                            _month = v;
                          }
                        });
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int?>(
                      initialValue: _accountFilterId,
                      isDense: true,
                      decoration: const InputDecoration(
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Semua Dompet',
                              style: TextStyle(fontSize: 12)),
                        ),
                        ..._accounts.map((a) => DropdownMenuItem<int?>(
                              value: a.id,
                              child: Text(
                                a.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            )),
                      ],
                      onChanged: (v) {
                        setState(() => _accountFilterId = v);
                        _load();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Cari catatan, kategori, atau dompet...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchCtrl.clear();
                            _load();
                          },
                        )
                      : null,
                ),
                onChanged: (_) => _load(),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final f in [
                ('all', 'Semua'),
                ('expense', 'Pengeluaran'),
                ('income', 'Pemasukan'),
                ('transfer', 'Transfer'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.$2),
                    selected: _typeFilter == f.$1,
                    onSelected: (_) {
                      setState(() => _typeFilter = f.$1);
                      _load();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? Center(
                      child: Text(
                        'Belum ada transaksi yang sesuai filter.',
                        style: TextStyle(color: AppColors.mutedText(context)),
                      ),
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
                        itemCount: dates.length,
                        itemBuilder: (_, idx) {
                          final date = dates[idx];
                          final list = grouped[date]!;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  date,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.mutedText(context),
                                  ),
                                ),
                              ),
                              Card(
                                child: Column(
                                  children: list.map((t) {
                                    final isIncome = t.type == 'income';
                                    final isTransfer = t.type == 'transfer';
                                    final color = isIncome
                                        ? AppColors.income
                                        : (isTransfer
                                            ? AppColors.transfer
                                            : AppColors.expense);
                                    final sign =
                                        isIncome ? '+' : (isTransfer ? '' : '-');
                                    final title = isTransfer
                                        ? '${t.accountName ?? '-'} → ${t.toAccountName ?? '-'}'
                                        : (t.categoryName ?? 'Transaksi');
                                    final isSelected = t.id != null &&
                                        _selectedIds.contains(t.id);

                                    return ListTile(
                                      onTap: () {
                                        if (_selectionMode && t.id != null) {
                                          setState(() {
                                            if (isSelected) {
                                              _selectedIds.remove(t.id);
                                            } else {
                                              _selectedIds.add(t.id!);
                                            }
                                          });
                                        } else {
                                          _openEdit(t);
                                        }
                                      },
                                      onLongPress: () {
                                        if (t.id != null) {
                                          setState(() {
                                            _selectionMode = true;
                                            _selectedIds.add(t.id!);
                                          });
                                        }
                                      },
                                      leading: _selectionMode
                                          ? Checkbox(
                                              value: isSelected,
                                              activeColor: AppColors.primary,
                                              onChanged: (_) {
                                                if (t.id == null) return;
                                                setState(() {
                                                  if (isSelected) {
                                                    _selectedIds.remove(t.id);
                                                  } else {
                                                    _selectedIds.add(t.id!);
                                                  }
                                                });
                                              },
                                            )
                                          : CircleAvatar(
                                              backgroundColor:
                                                  color.withValues(alpha: 0.12),
                                              child: Icon(
                                                isIncome
                                                    ? Icons.south_west_rounded
                                                    : (isTransfer
                                                        ? Icons
                                                            .swap_horiz_rounded
                                                        : Icons
                                                            .north_east_rounded),
                                                color: color,
                                                size: 18,
                                              ),
                                            ),
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              title,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                          if (t.bookType == 'business')
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.business
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                'Bisnis',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.business,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      subtitle: Text(
                                        '${t.accountName ?? ''}${t.adminFee > 0 ? ' · Admin ${RupiahFormatter.format(t.adminFee)}' : ''}${t.description.isNotEmpty ? ' · ${t.description}' : ''}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      trailing: _selectionMode
                                          ? Text(
                                              '$sign${RupiahFormatter.format(t.amount)}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13,
                                                color: color,
                                              ),
                                            )
                                          : Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '$sign${RupiahFormatter.format(t.amount)}',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13,
                                                    color: color,
                                                  ),
                                                ),
                                                IconButton(
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                    size: 18,
                                                    color: AppColors.textMuted,
                                                  ),
                                                  onPressed: () =>
                                                      _confirmDelete(t),
                                                ),
                                              ],
                                            ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
