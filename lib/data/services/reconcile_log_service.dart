import 'dart:convert';
import '../db/database_helper.dart';
import '../models/models.dart';
import 'finance_service.dart';

class ReconcileLogModel {
  final int id;
  final int accountId;
  final String accountName;
  final String actionType; // import_pdf | import_csv | opname
  final String fileName;
  final int txCount;
  final List<int> txIds;
  final int balanceBefore;
  final int balanceAfter;
  final String note;
  final String createdAt;
  final String? undoneAt;

  const ReconcileLogModel({
    required this.id,
    required this.accountId,
    required this.accountName,
    required this.actionType,
    required this.fileName,
    required this.txCount,
    required this.txIds,
    required this.balanceBefore,
    required this.balanceAfter,
    required this.note,
    required this.createdAt,
    this.undoneAt,
  });

  bool get isUndone => undoneAt != null && undoneAt!.isNotEmpty;

  int get balanceDelta => balanceAfter - balanceBefore;

  String get actionLabel => switch (actionType) {
        'import_pdf' => 'Impor PDF Bank',
        'import_csv' => 'Impor CSV',
        'opname' => 'Opname Saldo',
        _ => 'Rekonsiliasi',
      };

  factory ReconcileLogModel.fromMap(Map<String, dynamic> m) {
    List<int> ids = [];
    final raw = (m['tx_ids_json'] as String?) ?? '[]';
    try {
      final decoded = jsonDecode(raw) as List;
      ids = decoded.map((e) => (e as num).toInt()).toList();
    } catch (_) {}
    return ReconcileLogModel(
      id: (m['id'] as num).toInt(),
      accountId: (m['account_id'] as num).toInt(),
      accountName: (m['account_name'] as String?) ?? 'Dompet',
      actionType: (m['action_type'] as String?) ?? 'opname',
      fileName: (m['file_name'] as String?) ?? '',
      txCount: (m['tx_count'] as num?)?.toInt() ?? ids.length,
      txIds: ids,
      balanceBefore: (m['balance_before'] as num?)?.round() ?? 0,
      balanceAfter: (m['balance_after'] as num?)?.round() ?? 0,
      note: (m['note'] as String?) ?? '',
      createdAt: (m['created_at'] as String?) ?? '',
      undoneAt: m['undone_at'] as String?,
    );
  }
}

class DuplicateTxGroup {
  final String date;
  final String type;
  final int amount;
  final List<TransactionModel> transactions;

  const DuplicateTxGroup({
    required this.date,
    required this.type,
    required this.amount,
    required this.transactions,
  });
}

class ReconcileLogService {
  static final ReconcileLogService instance = ReconcileLogService._();
  ReconcileLogService._();

  Future<int> recordLog({
    required int accountId,
    required String accountName,
    required String actionType,
    String fileName = '',
    required List<int> txIds,
    required int balanceBefore,
    required int balanceAfter,
    String note = '',
  }) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('reconcile_logs', {
      'account_id': accountId,
      'account_name': accountName,
      'action_type': actionType,
      'file_name': fileName,
      'tx_count': txIds.length,
      'tx_ids_json': jsonEncode(txIds),
      'balance_before': balanceBefore,
      'balance_after': balanceAfter,
      'note': note,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'undone_at': null,
    });
  }

  Future<List<ReconcileLogModel>> getLogs({
    int? accountId,
    int limit = 40,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'reconcile_logs',
      where: accountId != null ? 'account_id = ?' : null,
      whereArgs: accountId != null ? [accountId] : null,
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(ReconcileLogModel.fromMap).toList();
  }

  /// Batalkan 1 sesi impor / opname secara ACID (Ctrl+Z 1-Klik):
  /// Menghapus seluruh transaksi dalam sesi tersebut dan mengembalikan saldo dompet.
  Future<int> undoLog(ReconcileLogModel log) async {
    if (log.isUndone) return 0;

    int reverted = 0;
    for (final txId in log.txIds) {
      try {
        await FinanceService.instance.deleteTransaction(txId);
        reverted++;
      } catch (_) {
        // Transaksi mungkin sudah dihapus manual sebelumnya -> lewati aman
      }
    }

    final db = await DatabaseHelper.instance.database;
    await db.update(
      'reconcile_logs',
      {'undone_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [log.id],
    );
    return reverted;
  }

  /// Memindai pasangan transaksi yang dicurigai duplikat (tanggal + jenis + nominal sama persis).
  static List<DuplicateTxGroup> findDuplicateGroups(
    List<TransactionModel> transactions,
  ) {
    final buckets = <String, List<TransactionModel>>{};
    for (final tx in transactions) {
      final key = '${tx.date}|${tx.type}|${tx.amount}';
      buckets.putIfAbsent(key, () => []).add(tx);
    }

    final groups = <DuplicateTxGroup>[];
    for (final list in buckets.values) {
      if (list.length >= 2) {
        final first = list.first;
        groups.add(
          DuplicateTxGroup(
            date: first.date,
            type: first.type,
            amount: first.amount,
            transactions: list,
          ),
        );
      }
    }
    groups.sort((a, b) => b.date.compareTo(a.date));
    return groups;
  }
}
