import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';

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
    final list = await FinanceService.instance.getTransactions(
      bookType: widget.bookType,
      typeFilter: _typeFilter,
      search: _searchCtrl.text,
      limit: 300,
    );
    if (mounted) {
      setState(() {
        _items = list;
        _loading = false;
      });
    }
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
                RichText(
                  text: TextSpan(
                    style: TextStyle(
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
                const SizedBox(height: 10),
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
                    ? const Center(
                        child: Text(
                          'Belum ada transaksi yang sesuai filter.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      )
                    : RefreshIndicator(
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
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    date,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textSecondary,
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

                                      return ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor:
                                              color.withValues(alpha: 0.12),
                                          child: Icon(
                                            isIncome
                                                ? Icons.south_west_rounded
                                                : (isTransfer
                                                    ? Icons.swap_horiz_rounded
                                                    : Icons.north_east_rounded),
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
                                                  fontSize: 14,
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
                                                  color: AppColors.businessBg,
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
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '$sign${RupiahFormatter.format(t.amount)}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                                color: color,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 19,
                                                color: AppColors.textMuted,
                                              ),
                                              onPressed: () => _confirmDelete(t),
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
