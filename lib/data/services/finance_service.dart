import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../db/database_helper.dart';
import '../models/models.dart';

class DashboardSummary {
  final int totalAssets; // Semua dompet aktif (kecuali exclude_from_total)
  final int totalUsableOperational; // Saldo siap pakai dompet operasional
  final int totalHeldBalance; // Total saldo ditahan
  final int totalEntrustedExcluded; // Dana titipan yang dipisahkan
  final int totalDebtRemaining;
  final int totalReceivableRemaining;
  final int netWorth; // totalAssets + totalReceivable - totalDebt
  final int monthIncome;
  final int monthExpense;
  final int totalBudgetLimit;
  final int totalBudgetSpent;
  final int safeToSpendPerDay;
  final int daysLeftInMonth;
  final int emergencyFundTotal;

  const DashboardSummary({
    required this.totalAssets,
    required this.totalUsableOperational,
    required this.totalHeldBalance,
    required this.totalEntrustedExcluded,
    required this.totalDebtRemaining,
    required this.totalReceivableRemaining,
    required this.netWorth,
    required this.monthIncome,
    required this.monthExpense,
    required this.totalBudgetLimit,
    required this.totalBudgetSpent,
    required this.safeToSpendPerDay,
    required this.daysLeftInMonth,
    required this.emergencyFundTotal,
  });
}

class FinanceService {
  static final FinanceService instance = FinanceService._internal();
  static const _uuid = Uuid();

  FinanceService._internal();

  Future<Database> get _db => DatabaseHelper.instance.database;

  String _nowUtc() => DateTime.now().toUtc().toIso8601String();

  // ======================== ACCOUNTS / DOMPET ========================

  Future<List<AccountModel>> getAccounts({String? bookType}) async {
    final db = await _db;
    final where = <String>['deleted_at IS NULL', 'is_active = 1'];
    final args = <Object?>[];
    if (bookType != null && bookType != 'all') {
      where.add('book_type = ?');
      args.add(bookType);
    }
    final rows = await db.query(
      'accounts',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'id ASC',
    );
    return rows.map(AccountModel.fromMap).toList();
  }

  Future<int> createAccount({
    required String name,
    required String type,
    required String walletRole,
    required String bookType,
    required int initialBalance,
    int heldBalance = 0,
    bool excludeFromTotal = false,
  }) async {
    final db = await _db;
    final now = _nowUtc();
    return db.insert('accounts', {
      'sync_uuid': _uuid.v4(),
      'name': name.trim(),
      'type': type,
      'wallet_role': walletRole,
      'book_type': bookType,
      'initial_balance': initialBalance,
      'balance': initialBalance,
      'held_balance': heldBalance,
      'exclude_from_total': excludeFromTotal ? 1 : 0,
      'is_active': 1,
      'updated_at': now,
      'is_dirty': 1,
    });
  }

  Future<void> updateAccount({
    required int id,
    required String name,
    required String type,
    required String walletRole,
    required String bookType,
    required int heldBalance,
    required bool excludeFromTotal,
  }) async {
    final db = await _db;
    await db.update(
      'accounts',
      {
        'name': name.trim(),
        'type': type,
        'wallet_role': walletRole,
        'book_type': bookType,
        'held_balance': heldBalance,
        'exclude_from_total': excludeFromTotal ? 1 : 0,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteAccount(int id) async {
    final db = await _db;
    await db.update(
      'accounts',
      {
        'is_active': 0,
        'deleted_at': _nowUtc(),
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Recalculate saldo dompet secara deterministik dari initial_balance + transaksi aktif.
  /// Mencegah balance drift dan menjaga integritas saldo 100%.
  Future<int> recalculateAccountBalance(Transaction txn, int accountId) async {
    final accRows = await txn.query(
      'accounts',
      columns: ['initial_balance'],
      where: 'id = ?',
      whereArgs: [accountId],
      limit: 1,
    );
    if (accRows.isEmpty) return 0;
    final initial = (accRows.first['initial_balance'] as num).round();

    final sumRows = await txn.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' AND account_id = ? THEN amount ELSE 0 END), 0) AS total_in,
        COALESCE(SUM(CASE WHEN type = 'expense' AND account_id = ? THEN amount ELSE 0 END), 0) AS total_out,
        COALESCE(SUM(CASE WHEN type = 'transfer' AND account_id = ? THEN (amount + admin_fee) ELSE 0 END), 0) AS transfer_out,
        COALESCE(SUM(CASE WHEN type = 'transfer' AND to_account_id = ? THEN amount ELSE 0 END), 0) AS transfer_in
      FROM transactions
      WHERE deleted_at IS NULL
        AND (account_id = ? OR to_account_id = ?)
    ''', [accountId, accountId, accountId, accountId, accountId, accountId]);

    final row = sumRows.first;
    final totalIn = (row['total_in'] as num).round();
    final totalOut = (row['total_out'] as num).round();
    final transferOut = (row['transfer_out'] as num).round();
    final transferIn = (row['transfer_in'] as num).round();

    final computed = initial + totalIn - totalOut - transferOut + transferIn;
    await txn.update(
      'accounts',
      {
        'balance': computed,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [accountId],
    );
    return computed;
  }

  Future<int> getTotalSumBalance() async {
    final db = await _db;
    final res = await db.rawQuery(
      'SELECT COALESCE(SUM(balance), 0) AS total FROM accounts WHERE deleted_at IS NULL AND is_active = 1',
    );
    return (res.first['total'] as num).round();
  }

  // ======================== CATEGORIES ========================

  Future<List<CategoryModel>> getCategories({String? type}) async {
    final db = await _db;
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (type != null) {
      where.add('type = ?');
      args.add(type);
    }
    final rows = await db.query(
      'categories',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'id ASC',
    );
    return rows.map(CategoryModel.fromMap).toList();
  }

  Future<int> createCategory({
    required String name,
    required String type,
  }) async {
    final db = await _db;
    return db.insert('categories', {
      'sync_uuid': _uuid.v4(),
      'name': name.trim(),
      'type': type,
      'icon': type == 'income' ? 'payments' : 'label',
      'color': type == 'income' ? '#059669' : '#0F766E',
      'updated_at': _nowUtc(),
      'is_dirty': 1,
    });
  }

  // ======================== TRANSACTIONS (ACID) ========================

  Future<int> addTransaction({
    required int accountId,
    int? toAccountId,
    int? categoryId,
    required String type, // income, expense, transfer
    required int amount,
    int adminFee = 0,
    String bookType = 'personal',
    required String date,
    String description = '',
    String? receiptPath,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('Nominal transaksi harus lebih dari Rp 0');
    }
    if (type == 'transfer') {
      if (toAccountId == null || toAccountId == accountId) {
        throw ArgumentError('Dompet tujuan transfer harus berbeda dari dompet asal');
      }
    }

    final db = await _db;
    return db.transaction((txn) async {
      final id = await txn.insert('transactions', {
        'sync_uuid': _uuid.v4(),
        'account_id': accountId,
        'to_account_id': type == 'transfer' ? toAccountId : null,
        'category_id': type == 'transfer' ? null : categoryId,
        'type': type,
        'amount': amount,
        'admin_fee': type == 'transfer' ? adminFee : 0,
        'book_type': bookType,
        'date': date,
        'description': description.trim(),
        'receipt_path': receiptPath,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      });

      await recalculateAccountBalance(txn, accountId);
      if (type == 'transfer' && toAccountId != null) {
        await recalculateAccountBalance(txn, toAccountId);
      }
      return id;
    });
  }

  Future<void> deleteTransaction(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final row = rows.first;
      final accountId = row['account_id'] as int;
      final toAccountId = row['to_account_id'] as int?;

      await txn.update(
        'transactions',
        {
          'deleted_at': _nowUtc(),
          'updated_at': _nowUtc(),
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [id],
      );

      await recalculateAccountBalance(txn, accountId);
      if (toAccountId != null) {
        await recalculateAccountBalance(txn, toAccountId);
      }
    });
  }

  Future<List<TransactionModel>> getTransactions({
    String? bookType,
    String? typeFilter,
    int? accountId,
    int? month,
    int? year,
    String? search,
    int limit = 200,
  }) async {
    final db = await _db;
    final where = <String>['t.deleted_at IS NULL'];
    final args = <Object?>[];

    if (bookType != null && bookType != 'all') {
      where.add('t.book_type = ?');
      args.add(bookType);
    }
    if (typeFilter != null && typeFilter != 'all') {
      where.add('t.type = ?');
      args.add(typeFilter);
    }
    if (accountId != null) {
      where.add('(t.account_id = ? OR t.to_account_id = ?)');
      args.add(accountId);
      args.add(accountId);
    }
    if (month != null && year != null) {
      final prefix = '$year-${month.toString().padLeft(2, '0')}';
      where.add('t.date LIKE ?');
      args.add('$prefix%');
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = '%${search.trim().toLowerCase()}%';
      where.add('(LOWER(t.description) LIKE ? OR LOWER(COALESCE(c.name, \'\')) LIKE ? OR LOWER(a.name) LIKE ?)');
      args.addAll([q, q, q]);
    }

    final rows = await db.rawQuery('''
      SELECT t.*,
             a.name AS account_name,
             a2.name AS to_account_name,
             c.name AS category_name
      FROM transactions t
      LEFT JOIN accounts a ON a.id = t.account_id
      LEFT JOIN accounts a2 ON a2.id = t.to_account_id
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE ${where.join(' AND ')}
      ORDER BY t.date DESC, t.id DESC
      LIMIT ?
    ''', [...args, limit]);

    return rows.map(TransactionModel.fromMap).toList();
  }

  // ======================== BUDGET TRACKER ========================

  Future<List<BudgetPocketModel>> getBudgets({
    required int month,
    required int year,
  }) async {
    final db = await _db;
    final prefix = '$year-${month.toString().padLeft(2, '0')}';

    final rows = await db.rawQuery('''
      SELECT b.*, c.name AS category_name
      FROM budget_pockets b
      INNER JOIN categories c ON c.id = b.category_id
      WHERE b.deleted_at IS NULL AND b.month = ? AND b.year = ?
      ORDER BY b.id ASC
    ''', [month, year]);

    final spentRows = await db.rawQuery('''
      SELECT category_id, COALESCE(SUM(amount), 0) AS spent
      FROM transactions
      WHERE deleted_at IS NULL
        AND type = 'expense'
        AND date LIKE ?
      GROUP BY category_id
    ''', ['$prefix%']);

    final spentMap = <int, int>{};
    for (final r in spentRows) {
      final cid = r['category_id'] as int?;
      if (cid != null) {
        spentMap[cid] = (r['spent'] as num).round();
      }
    }

    return rows
        .map(
          (r) => BudgetPocketModel.fromMap(
            r,
            spent: spentMap[r['category_id'] as int] ?? 0,
          ),
        )
        .toList();
  }

  Future<BudgetPocketModel?> getBudgetForCategory({
    required int categoryId,
    required int month,
    required int year,
  }) async {
    final list = await getBudgets(month: month, year: year);
    for (final b in list) {
      if (b.categoryId == categoryId) return b;
    }
    return null;
  }

  Future<void> upsertBudget({
    required int categoryId,
    required int month,
    required int year,
    required int limitAmount,
  }) async {
    final db = await _db;
    final existing = await db.query(
      'budget_pockets',
      where: 'category_id = ? AND month = ? AND year = ? AND deleted_at IS NULL',
      whereArgs: [categoryId, month, year],
      limit: 1,
    );
    final now = _nowUtc();
    if (existing.isNotEmpty) {
      await db.update(
        'budget_pockets',
        {
          'limit_amount': limitAmount,
          'updated_at': now,
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('budget_pockets', {
        'sync_uuid': _uuid.v4(),
        'category_id': categoryId,
        'month': month,
        'year': year,
        'limit_amount': limitAmount,
        'is_locked': 0,
        'updated_at': now,
        'is_dirty': 1,
      });
    }
  }

  Future<void> deleteBudget(int id) async {
    final db = await _db;
    await db.update(
      'budget_pockets',
      {
        'deleted_at': _nowUtc(),
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ======================== TARGETS & DANA DARURAT ========================

  Future<List<TargetModel>> getTargets() async {
    final db = await _db;
    final rows = await db.query(
      'targets',
      where: 'deleted_at IS NULL',
      orderBy: "CASE WHEN kind = 'emergency' THEN 0 ELSE 1 END, id DESC",
    );
    return rows.map(TargetModel.fromMap).toList();
  }

  Future<int> createTarget({
    required String name,
    required String kind,
    required int targetAmount,
    int currentAmount = 0,
    String? deadline,
    String notes = '',
  }) async {
    final db = await _db;
    return db.insert('targets', {
      'sync_uuid': _uuid.v4(),
      'name': name.trim(),
      'kind': kind,
      'target_amount': targetAmount,
      'current_amount': currentAmount,
      'deadline': deadline,
      'notes': notes.trim(),
      'updated_at': _nowUtc(),
      'is_dirty': 1,
    });
  }

  Future<void> updateTargetAmount({
    required int targetId,
    required int deltaAmount,
    required String direction, // deposit or withdraw
    String notes = '',
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'targets',
        where: 'id = ?',
        whereArgs: [targetId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final current = (rows.first['current_amount'] as num).round();
      final next = direction == 'withdraw'
          ? (current - deltaAmount).clamp(0, 999999999999)
          : current + deltaAmount;

      final now = _nowUtc();
      await txn.update(
        'targets',
        {
          'current_amount': next,
          'updated_at': now,
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [targetId],
      );

      await txn.insert('target_transactions', {
        'sync_uuid': _uuid.v4(),
        'target_id': targetId,
        'amount': deltaAmount,
        'direction': direction,
        'date': DateTime.now().toIso8601String().substring(0, 10),
        'notes': notes.trim(),
        'updated_at': now,
        'is_dirty': 1,
      });
    });
  }

  Future<void> deleteTarget(int id) async {
    final db = await _db;
    await db.update(
      'targets',
      {'deleted_at': _nowUtc(), 'updated_at': _nowUtc(), 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ======================== HUTANG & PIUTANG ========================

  Future<List<DebtReceivableModel>> getDebtsOrReceivables(String kind) async {
    final db = await _db;
    final table = kind == 'debt' ? 'debts' : 'receivables';
    final rows = await db.query(
      table,
      where: 'deleted_at IS NULL',
      orderBy: "CASE WHEN status = 'paid' THEN 1 ELSE 0 END, id DESC",
    );
    return rows.map((r) => DebtReceivableModel.fromMap(r, kind)).toList();
  }

  Future<int> createDebtOrReceivable({
    required String kind,
    required String personName,
    required int totalAmount,
    String? dueDate,
    String notes = '',
  }) async {
    final db = await _db;
    final table = kind == 'debt' ? 'debts' : 'receivables';
    return db.insert(table, {
      'sync_uuid': _uuid.v4(),
      'person_name': personName.trim(),
      'total_amount': totalAmount,
      'paid_amount': 0,
      'due_date': dueDate,
      'notes': notes.trim(),
      'status': 'open',
      'updated_at': _nowUtc(),
      'is_dirty': 1,
    });
  }

  Future<void> payDebtOrReceivable({
    required String kind,
    required int id,
    required int paymentAmount,
  }) async {
    final db = await _db;
    final table = kind == 'debt' ? 'debts' : 'receivables';
    final rows = await db.query(table, where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    final total = (rows.first['total_amount'] as num).round();
    final paid = (rows.first['paid_amount'] as num).round();
    final nextPaid = (paid + paymentAmount).clamp(0, total);
    final status = nextPaid >= total ? 'paid' : (nextPaid > 0 ? 'partial' : 'open');

    await db.update(
      table,
      {
        'paid_amount': nextPaid,
        'status': status,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteDebtOrReceivable(String kind, int id) async {
    final db = await _db;
    final table = kind == 'debt' ? 'debts' : 'receivables';
    await db.update(
      table,
      {'deleted_at': _nowUtc(), 'updated_at': _nowUtc(), 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ======================== DASHBOARD SUMMARY ========================

  Future<DashboardSummary> getDashboardSummary({
    required String bookType,
    DateTime? referenceDate,
  }) async {
    final now = referenceDate ?? DateTime.now();
    final accounts = await getAccounts(bookType: bookType);

    int totalAssets = 0;
    int totalUsableOperational = 0;
    int totalHeld = 0;
    int totalEntrustedExcluded = 0;

    for (final a in accounts) {
      totalHeld += a.heldBalance;
      if (a.excludeFromTotal) {
        totalEntrustedExcluded += a.balance;
      } else {
        totalAssets += a.balance;
        if (a.walletRole == 'operational' || a.walletRole == 'business') {
          totalUsableOperational += a.usableBalance;
        }
      }
    }

    final txs = await getTransactions(
      bookType: bookType,
      month: now.month,
      year: now.year,
      limit: 5000,
    );
    int monthIncome = 0;
    int monthExpense = 0;
    for (final t in txs) {
      if (t.type == 'income') monthIncome += t.amount;
      if (t.type == 'expense') monthExpense += t.amount;
    }

    final budgets = await getBudgets(month: now.month, year: now.year);
    int totalBudgetLimit = 0;
    int totalBudgetSpent = 0;
    for (final b in budgets) {
      totalBudgetLimit += b.limitAmount;
      totalBudgetSpent += b.spentAmount;
    }

    final debts = await getDebtsOrReceivables('debt');
    final receivables = await getDebtsOrReceivables('receivable');
    final totalDebtRemaining =
        debts.fold<int>(0, (sum, d) => sum + d.remainingAmount);
    final totalReceivableRemaining =
        receivables.fold<int>(0, (sum, r) => sum + r.remainingAmount);

    final targets = await getTargets();
    final emergencyFundTotal = targets
        .where((t) => t.kind == 'emergency')
        .fold<int>(0, (sum, t) => sum + t.currentAmount);

    final lastDayOfMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysLeft = (lastDayOfMonth - now.day + 1).clamp(1, 31);

    // Rumus transparan Safe-to-Spend / Hari:
    // Jika user sudah menetapkan budget bulan ini -> Sisa Budget / Sisa Hari (dibatasi saldo operasional siap pakai)
    // Jika belum menetapkan budget -> Saldo Operasional Siap Pakai / Sisa Hari
    final int baseForSafe;
    if (totalBudgetLimit > 0) {
      final remainingBudget =
          (totalBudgetLimit - totalBudgetSpent).clamp(0, totalBudgetLimit);
      baseForSafe = remainingBudget < totalUsableOperational
          ? remainingBudget
          : totalUsableOperational;
    } else {
      baseForSafe = totalUsableOperational;
    }
    final safePerDay = (baseForSafe / daysLeft).floor();

    return DashboardSummary(
      totalAssets: totalAssets,
      totalUsableOperational: totalUsableOperational,
      totalHeldBalance: totalHeld,
      totalEntrustedExcluded: totalEntrustedExcluded,
      totalDebtRemaining: totalDebtRemaining,
      totalReceivableRemaining: totalReceivableRemaining,
      netWorth: totalAssets + totalReceivableRemaining - totalDebtRemaining,
      monthIncome: monthIncome,
      monthExpense: monthExpense,
      totalBudgetLimit: totalBudgetLimit,
      totalBudgetSpent: totalBudgetSpent,
      safeToSpendPerDay: safePerDay,
      daysLeftInMonth: daysLeft,
      emergencyFundTotal: emergencyFundTotal,
    );
  }

  // ======================== BACKUP & RESTORE JSON LOKAL ========================

  Future<String> exportBackupJsonString() async {
    final db = await _db;
    final tables = [
      'accounts',
      'categories',
      'transactions',
      'budget_pockets',
      'targets',
      'target_transactions',
      'debts',
      'receivables',
    ];
    final payload = <String, dynamic>{
      'app': 'AturDana Mobile',
      'schema_version': 1,
      'exported_at': _nowUtc(),
      'checksum_total_balance': await getTotalSumBalance(),
      'tables': <String, dynamic>{},
    };
    for (final t in tables) {
      payload['tables'][t] = await db.query(t);
    }
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<File> exportBackupToFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(dir.path, 'AturDana_Backups'));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .substring(0, 19);
    final file = File(p.join(backupDir.path, 'aturdana_backup_$stamp.json'));
    final content = await exportBackupJsonString();
    return file.writeAsString(content);
  }

  Future<void> importBackupFromJsonString(String jsonStr) async {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final tablesMap = decoded['tables'] as Map<String, dynamic>?;
    if (tablesMap == null) {
      throw const FormatException('Format file backup AturDana tidak valid');
    }

    final db = await _db;
    await db.transaction((txn) async {
      await txn.execute('PRAGMA foreign_keys = OFF');
      final order = [
        'target_transactions',
        'transactions',
        'budget_pockets',
        'targets',
        'debts',
        'receivables',
        'categories',
        'accounts',
      ];
      for (final t in order) {
        await txn.delete(t);
      }

      final insertOrder = order.reversed.toList();
      for (final t in insertOrder) {
        final rows = (tablesMap[t] as List?) ?? [];
        for (final row in rows) {
          await txn.insert(t, Map<String, dynamic>.from(row as Map));
        }
      }
      await txn.execute('PRAGMA foreign_keys = ON');
    });
  }
}
