import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/services/reconcile_log_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';

class ReconcileHistorySheet extends StatefulWidget {
  final int? accountId;
  final String? accountName;
  final VoidCallback? onChanged;

  const ReconcileHistorySheet({
    super.key,
    this.accountId,
    this.accountName,
    this.onChanged,
  });

  static Future<void> show(
    BuildContext context, {
    int? accountId,
    String? accountName,
    VoidCallback? onChanged,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReconcileHistorySheet(
        accountId: accountId,
        accountName: accountName,
        onChanged: onChanged,
      ),
    );
  }

  @override
  State<ReconcileHistorySheet> createState() => _ReconcileHistorySheetState();
}

class _ReconcileHistorySheetState extends State<ReconcileHistorySheet> {
  List<ReconcileLogModel> _logs = [];
  bool _loading = true;
  int? _undoingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await ReconcileLogService.instance.getLogs(
      accountId: widget.accountId,
      limit: 40,
    );
    if (mounted) {
      setState(() {
        _logs = list;
        _loading = false;
      });
    }
  }

  Future<void> _confirmUndo(ReconcileLogModel log) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo Sesi Ini (Ctrl+Z)?'),
        content: Text(
          'Aksi: ${log.actionLabel} (${log.accountName})\n'
          'Jumlah transaksi: ${log.txCount} transaksi\n'
          'Saldo akan dikembalikan dari ${RupiahFormatter.format(log.balanceAfter)} → ${RupiahFormatter.format(log.balanceBefore)} (jika tidak ada mutasi lain).\n\n'
          'Seluruh transaksi yang dibuat pada sesi ini akan dibatalkan sekaligus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Undo Sekarang'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _undoingId = log.id);
    try {
      final count = await ReconcileLogService.instance.undoLog(log);
      widget.onChanged?.call();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Undo berhasil! $count transaksi dibatalkan & saldo dompet dikembalikan ✓',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _undoingId = null);
    }
  }

  String _fmtDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.82;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        decoration: BoxDecoration(
          color: AppColors.cardBg(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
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
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.orangeSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.history_rounded,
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
                          widget.accountName != null
                              ? 'Log Impor & Opname · ${widget.accountName}'
                              : 'Log Riwayat Impor & Opname',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.titleText(context),
                          ),
                        ),
                        Text(
                          'Pantau perubahan saldo per sesi & batalkan 1-klik (Ctrl+Z).',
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
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_logs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'Belum ada riwayat Impor PDF/CSV atau Opname tercatat.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.mutedText(context),
                      ),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _logs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final log = _logs[i];
                      final isUndoing = _undoingId == log.id;
                      final delta = log.balanceDelta;
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.subtleBg(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: log.isUndone
                                ? AppColors.cardBorder(context)
                                : AppColors.primary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${log.actionLabel} · ${log.accountName}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.titleText(context),
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (log.isUndone
                                            ? Colors.blueGrey
                                            : AppColors.income)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    log.isUndone ? 'Dibatalkan' : '${log.txCount} tx',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: log.isUndone
                                          ? Colors.blueGrey
                                          : AppColors.income,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _fmtDate(log.createdAt) +
                                  (log.fileName.isNotEmpty
                                      ? ' · ${log.fileName}'
                                      : ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.mutedText(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${RupiahFormatter.format(log.balanceBefore)} → ${RupiahFormatter.format(log.balanceAfter)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: delta >= 0
                                        ? AppColors.income
                                        : AppColors.expense,
                                  ),
                                ),
                                if (!log.isUndone)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.expense,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: isUndoing
                                        ? null
                                        : () => _confirmUndo(log),
                                    icon: isUndoing
                                        ? const SizedBox(
                                            width: 12,
                                            height: 12,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.undo_rounded,
                                            size: 15),
                                    label: const Text(
                                      'Undo (Ctrl+Z)',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
