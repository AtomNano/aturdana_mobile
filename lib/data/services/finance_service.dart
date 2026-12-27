import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../db/database_helper.dart';
import '../models/models.dart';
import 'reconcile_log_service.dart';

class FinancialHealthScore {
  final int score; // 0 - 100
  final int level; // 1 - 5
  final String label;
  final String breakdown;

  const FinancialHealthScore({
    required this.score,
    required this.level,
    required this.label,
    required this.breakdown,
  });
}

class MonthlyTrendPoint {
  final int year;
  final int month;
  final String label;
  final int income;
  final int expense;

  const MonthlyTrendPoint({
    required this.year,
    required this.month,
    required this.label,
    required this.income,
    required this.expense,
  });

  int get net => income - expense;
}

class CategoryBreakdownItem {
  final String categoryName;
  final int totalAmount;
  final double percentage;

  const CategoryBreakdownItem({
    required this.categoryName,
    required this.totalAmount,
    required this.percentage,
  });
}

class AccountCashflowItem {
  final int accountId;
  final String accountName;
  final String accountType;
  final int currentBalance;
  final int realIncome;
  final int realExpense;
  final String? topExpenseCategory;
  final int topExpenseAmount;

  const AccountCashflowItem({
    required this.accountId,
    required this.accountName,
    required this.accountType,
    required this.currentBalance,
    required this.realIncome,
    required this.realExpense,
    this.topExpenseCategory,
    this.topExpenseAmount = 0,
  });

  int get netCashflow => realIncome - realExpense;
}

class MomTrendInfo {
  final double? incomeChangePct; // null jika bulan lalu 0
  final double? expenseChangePct;

  const MomTrendInfo({
    this.incomeChangePct,
    this.expenseChangePct,
  });
}

class AccountDetailStats {
  final AccountModel account;
  final int totalIn;
  final int totalOut;
  final List<CategoryBreakdownItem> expenseByCategory;
  final List<CategoryBreakdownItem> incomeByCategory;
  final List<TransactionModel> transactions;

  const AccountDetailStats({
    required this.account,
    required this.totalIn,
    required this.totalOut,
    required this.expenseByCategory,
    required this.incomeByCategory,
    required this.transactions,
  });

  int get netMutation => totalIn - totalOut;
}

class LocalNotificationItem {
  final String id;
  final String title;
  final String subtitle;
  final String severity; // danger | warning | info
  final String targetRoute; // recurring | budgets | debts

  const LocalNotificationItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.severity,
    required this.targetRoute,
  });
}

class DashboardSummary {
  final int totalAssets; // Semua dompet aktif (kecuali custodial/exclude)
  final int totalUsableOperational; // Saldo siap pakai dompet operasional
  final int totalSavingBalance; // Tabungan dingin
  final int totalBusinessBalance; // Dompet bisnis
  final int totalHeldBalance; // Total saldo ditahan
  final int totalCustodialAndHeld; // Total dana kos/titipan + saldo ditahan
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
  final FinancialHealthScore healthScore;

  const DashboardSummary({
    required this.totalAssets,
    required this.totalUsableOperational,
    required this.totalSavingBalance,
    required this.totalBusinessBalance,
    required this.totalHeldBalance,
    required this.totalCustodialAndHeld,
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
    required this.healthScore,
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
    if (bookType != null && bookType != 'all' && bookType.isNotEmpty) {
      where.add('book_type = ?');
      args.add(bookType);
    }
    final rows = await db.query(
      'accounts',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'balance DESC, id ASC',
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

  /// Opname Cepat Berjejak: tidak menimpa saldo diam-diam,
  /// melainkan mencatat transaksi penyesuaian selisih agar riwayat tetap transparan.
  static const String _notOpnameSql =
      "LOWER(COALESCE(t.description, '')) NOT LIKE '%[opname]%' "
      "AND LOWER(COALESCE(c.name, '')) NOT LIKE '%opname%' "
      "AND LOWER(COALESCE(c.name, '')) NOT LIKE '%selisih kas%'";

  /// Deteksi transaksi penyesuaian / opname saldo (koreksi neraca, bukan pemasukan/pengeluaran riil).
  static bool isOpnameTransaction(TransactionModel t) {
    final d = t.description.toLowerCase();
    final c = (t.categoryName ?? '').toLowerCase();
    return d.contains('[opname]') ||
        c.contains('opname') ||
        c.contains('selisih kas');
  }

  /// Opname Pintar Dompet Tunai: pecah selisih ke beberapa kategori pengeluaran riil + sisa lupa masuk Opname Murni.
  /// Seluruh transaksi tercatat dalam 1 entri Log Riwayat agar bisa di-Undo (Ctrl+Z) 1-klik.
  Future<int> splitCashOpname({
    required AccountModel account,
    required int actualPhysicalBalance,
    required List<({int? categoryId, int amount, String note})> splitExpenses,
    String remainderNote = 'Sisa selisih opname tunai',
  }) async {
    final balanceBefore = account.balance;
    final diff = actualPhysicalBalance - balanceBefore; // negatif jika uang berkurang
    if (diff == 0) return 0;

    final today = DateTime.now().toIso8601String().substring(0, 10);
    final createdIds = <int>[];
    int splitTotal = 0;

    // 1. Catat pecahan pengeluaran riil yang diingat pengguna
    if (diff < 0) {
      for (final item in splitExpenses) {
        if (item.amount <= 0) continue;
        final id = await addTransaction(
          accountId: account.id!,
          categoryId: item.categoryId,
          type: 'expense',
          amount: item.amount,
          bookType: account.bookType,
          date: today,
          description: item.note.trim().isEmpty
              ? 'Pecahan Opname Tunai'
              : item.note.trim(),
        );
        createdIds.add(id);
        splitTotal += item.amount;
      }
    }

    // 2. Jika masih ada sisa selisih, catat sebagai Opname Murni (tidak mengotori Uang Masuk/Keluar)
    final remainingDiff = diff + splitTotal;
    if (remainingDiff != 0) {
      final remType = remainingDiff > 0 ? 'income' : 'expense';
      final cats = await getCategories(type: remType);
      final opnameCat = cats
              .where((c) => c.name.toLowerCase().contains('opname'))
              .firstOrNull ??
          cats
              .where((c) => c.name.toLowerCase().contains('lain'))
              .firstOrNull ??
          cats.firstOrNull;
      final id = await addTransaction(
        accountId: account.id!,
        categoryId: opnameCat?.id,
        type: remType,
        amount: remainingDiff.abs(),
        bookType: account.bookType,
        date: today,
        description: '[Opname] $remainderNote',
      );
      createdIds.add(id);
    }

    if (createdIds.isNotEmpty) {
      await ReconcileLogService.instance.recordLog(
        accountId: account.id!,
        accountName: account.name,
        actionType: 'opname',
        txIds: createdIds,
        balanceBefore: balanceBefore,
        balanceAfter: actualPhysicalBalance,
        note: splitExpenses.isEmpty
            ? remainderNote
            : 'Split Opname (${splitExpenses.length} pos + sisa)',
      );
    }
    return createdIds.length;
  }

  Future<void> opnameAccountBalance({
    required AccountModel account,
    required int actualPhysicalBalance,
    String note = 'Opname saldo fisik',
  }) async {
    final diff = actualPhysicalBalance - account.balance;
    if (diff == 0) return;
    final type = diff > 0 ? 'income' : 'expense';
    final cats = await getCategories(type: type);
    final opnameCat = cats.where((c) => c.name.toLowerCase().contains('opname')).firstOrNull ??
        cats.firstOrNull;

    final txId = await addTransaction(
      accountId: account.id!,
      categoryId: opnameCat?.id,
      type: type,
      amount: diff.abs(),
      bookType: account.bookType,
      date: DateTime.now().toIso8601String().substring(0, 10),
      description: '[Opname] $note',
    );
    await ReconcileLogService.instance.recordLog(
      accountId: account.id!,
      accountName: account.name,
      actionType: 'opname',
      txIds: [txId],
      balanceBefore: account.balance,
      balanceAfter: actualPhysicalBalance,
      note: note,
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
      'color': type == 'income' ? '#059669' : '#F97316',
      'updated_at': _nowUtc(),
      'is_dirty': 1,
    });
  }

  Future<void> updateCategory(int id, String name) async {
    final db = await _db;
    await db.update(
      'categories',
      {
        'name': name.trim(),
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteCategory(int id) async {
    final db = await _db;
    await db.update(
      'categories',
      {'deleted_at': _nowUtc(), 'updated_at': _nowUtc(), 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ======================== TRANSACTIONS (ACID) ========================

  Future<int> addTransaction({
    required int accountId,
    int? toAccountId,
    int? categoryId,
    required String type,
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

  Future<void> updateTransaction({
    required int id,
    required int accountId,
    int? toAccountId,
    int? categoryId,
    required String type,
    required int amount,
    int adminFee = 0,
    String bookType = 'personal',
    required String date,
    String description = '',
  }) async {
    if (amount <= 0) {
      throw ArgumentError('Nominal transaksi harus lebih dari Rp 0');
    }
    if (type == 'transfer' && (toAccountId == null || toAccountId == accountId)) {
      throw ArgumentError('Dompet tujuan transfer harus berbeda dari dompet asal');
    }

    final db = await _db;
    await db.transaction((txn) async {
      final oldRows = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (oldRows.isEmpty) return;
      final oldAccId = oldRows.first['account_id'] as int;
      final oldToAccId = oldRows.first['to_account_id'] as int?;

      await txn.update(
        'transactions',
        {
          'account_id': accountId,
          'to_account_id': type == 'transfer' ? toAccountId : null,
          'category_id': type == 'transfer' ? null : categoryId,
          'type': type,
          'amount': amount,
          'admin_fee': type == 'transfer' ? adminFee : 0,
          'book_type': bookType,
          'date': date,
          'description': description.trim(),
          'updated_at': _nowUtc(),
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [id],
      );

      final affected = <int>{
        oldAccId,
        accountId,
        if (oldToAccId != null) oldToAccId,
        if (type == 'transfer' && toAccountId != null) toAccountId,
      };
      for (final aid in affected) {
        await recalculateAccountBalance(txn, aid);
      }
    });
  }

  Future<void> bulkDeleteTransactions(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await _db;
    await db.transaction((txn) async {
      final affected = <int>{};
      final now = _nowUtc();
      for (final id in ids) {
        final rows = await txn.query(
          'transactions',
          columns: ['account_id', 'to_account_id'],
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty) continue;
        affected.add(rows.first['account_id'] as int);
        final toId = rows.first['to_account_id'] as int?;
        if (toId != null) affected.add(toId);

        await txn.update(
          'transactions',
          {'deleted_at': now, 'updated_at': now, 'is_dirty': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      for (final aid in affected) {
        await recalculateAccountBalance(txn, aid);
      }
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

    if (bookType != null && bookType != 'all' && bookType.isNotEmpty) {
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

  // ======================== JADWAL RUTIN (RECURRING) ========================

  Future<List<RecurringItemModel>> getRecurringItems({
    bool includeInactive = false,
  }) async {
    final db = await _db;
    final activeClause = includeInactive ? '' : 'AND r.is_active = 1';
    final rows = await db.rawQuery('''
      SELECT r.*, a.name AS account_name, c.name AS category_name
      FROM recurring_items r
      LEFT JOIN accounts a ON a.id = r.account_id
      LEFT JOIN categories c ON c.id = r.category_id
      WHERE r.deleted_at IS NULL $activeClause
      ORDER BY r.is_active DESC, r.day_of_month ASC
    ''');
    return rows.map(RecurringItemModel.fromMap).toList();
  }

  Future<void> updateRecurringItem({
    required int id,
    required String title,
    required String type,
    required int amount,
    required int accountId,
    int? categoryId,
    required int dayOfMonth,
    required bool isActive,
  }) async {
    final db = await _db;
    await db.update(
      'recurring_items',
      {
        'title': title.trim(),
        'type': type,
        'amount': amount,
        'account_id': accountId,
        'category_id': categoryId,
        'day_of_month': dayOfMonth.clamp(1, 28),
        'is_active': isActive ? 1 : 0,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> toggleRecurringActive(int id, bool isActive) async {
    final db = await _db;
    await db.update(
      'recurring_items',
      {
        'is_active': isActive ? 1 : 0,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<RecurringItemModel>> getDueRecurringItems({DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final all = await getRecurringItems();
    return all.where((r) {
      if (r.isExecutedThisMonth(ref)) return false;
      return r.daysUntilDue(ref) <= 3; // H-3, Hari ini, atau Terlambat
    }).toList();
  }

  Future<int> createRecurringItem({
    required String title,
    required String type,
    required int amount,
    required int accountId,
    int? categoryId,
    String bookType = 'personal',
    required int dayOfMonth,
  }) async {
    final db = await _db;
    return db.insert('recurring_items', {
      'sync_uuid': _uuid.v4(),
      'title': title.trim(),
      'type': type,
      'amount': amount,
      'account_id': accountId,
      'category_id': categoryId,
      'book_type': bookType,
      'day_of_month': dayOfMonth.clamp(1, 28),
      'is_active': 1,
      'updated_at': _nowUtc(),
      'is_dirty': 1,
    });
  }

  Future<void> executeRecurringItem(RecurringItemModel item) async {
    final now = DateTime.now();
    final ym = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    await addTransaction(
      accountId: item.accountId,
      categoryId: item.categoryId,
      type: item.type,
      amount: item.amount,
      bookType: item.bookType,
      date: now.toIso8601String().substring(0, 10),
      description: '[Rutin] ${item.title}',
    );
    final db = await _db;
    await db.update(
      'recurring_items',
      {
        'last_executed_ym': ym,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteRecurringItem(int id) async {
    final db = await _db;
    await db.update(
      'recurring_items',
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
      SELECT t.category_id, COALESCE(SUM(t.amount), 0) AS spent
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.deleted_at IS NULL
        AND t.type = 'expense'
        AND t.date LIKE ?
        AND $_notOpnameSql
      GROUP BY t.category_id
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

  /// Detektor pengeluaran pribadi bulan ini pada kategori yang belum punya pos budget.
  Future<List<Map<String, dynamic>>> getUnbudgetedExpenses({
    required int month,
    required int year,
  }) async {
    final db = await _db;
    final prefix = '$year-${month.toString().padLeft(2, '0')}';
    final rows = await db.rawQuery('''
      SELECT t.category_id, COALESCE(c.name, 'Lainnya') AS category_name,
             COALESCE(SUM(t.amount), 0) AS total_spent,
             COUNT(t.id) AS tx_count
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.deleted_at IS NULL
        AND t.type = 'expense'
        AND t.book_type = 'personal'
        AND t.date LIKE ?
        AND t.category_id IS NOT NULL
        AND t.category_id NOT IN (
          SELECT category_id FROM budget_pockets
          WHERE deleted_at IS NULL AND month = ? AND year = ?
        )
      GROUP BY t.category_id, c.name
      ORDER BY total_spent DESC
    ''', ['$prefix%', month, year]);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  /// Kunci / Lepas saldo virtual di pos budget.
  Future<void> adjustBudgetLock({
    required int budgetId,
    required int newLockedAmount,
  }) async {
    final db = await _db;
    final safe = newLockedAmount < 0 ? 0 : newLockedAmount;
    await db.update(
      'budget_pockets',
      {
        'locked_amount': safe,
        'is_locked': safe > 0 ? 1 : 0,
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [budgetId],
    );
  }

  /// Pindah jatah limit antar dua pos budget dalam 1 transaksi atomik.
  Future<void> transferBudgetLimit({
    required int fromBudgetId,
    required int toBudgetId,
    required int amount,
  }) async {
    if (amount <= 0 || fromBudgetId == toBudgetId) return;
    final db = await _db;
    await db.transaction((txn) async {
      final fromRows = await txn.query('budget_pockets',
          where: 'id = ?', whereArgs: [fromBudgetId], limit: 1);
      final toRows = await txn.query('budget_pockets',
          where: 'id = ?', whereArgs: [toBudgetId], limit: 1);
      if (fromRows.isEmpty || toRows.isEmpty) return;

      final fromLimit = (fromRows.first['limit_amount'] as num).round();
      final toLimit = (toRows.first['limit_amount'] as num).round();
      final moved = amount > fromLimit ? fromLimit : amount;
      final now = _nowUtc();

      await txn.update(
        'budget_pockets',
        {'limit_amount': fromLimit - moved, 'updated_at': now, 'is_dirty': 1},
        where: 'id = ?',
        whereArgs: [fromBudgetId],
      );
      await txn.update(
        'budget_pockets',
        {'limit_amount': toLimit + moved, 'updated_at': now, 'is_dirty': 1},
        where: 'id = ?',
        whereArgs: [toBudgetId],
      );
    });
  }

  /// Toggle 1-Klik Pemetaan Dompet Bisnis vs Pribadi
  Future<void> toggleAccountBusinessBook(int accountId, bool isBusiness) async {
    final db = await _db;
    await db.update(
      'accounts',
      {
        'book_type': isBusiness ? 'business' : 'personal',
        'wallet_role': isBusiness ? 'business' : 'operational',
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [accountId],
    );
  }

  /// Toggle 1-Klik Pindah Transaksi ke/dari Buku Bisnis
  Future<void> toggleTransactionBusinessBook(int txId, bool isBusiness) async {
    final db = await _db;
    await db.update(
      'transactions',
      {
        'book_type': isBusiness ? 'business' : 'personal',
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [txId],
    );
  }

  // ======================== MASTER: SUMBER DANA & KLIEN/VENDOR ========================

  Future<List<IncomeSourceModel>> getIncomeSources() async {
    final db = await _db;
    final rows = await db.query(
      'income_sources',
      where: 'deleted_at IS NULL',
      orderBy: 'id DESC',
    );
    return rows.map(IncomeSourceModel.fromMap).toList();
  }

  Future<int> createIncomeSource(String name, {String description = ''}) async {
    final db = await _db;
    return db.insert('income_sources', {
      'sync_uuid': _uuid.v4(),
      'name': name.trim(),
      'description': description.trim(),
      'updated_at': _nowUtc(),
      'is_dirty': 1,
    });
  }

  Future<void> updateIncomeSource(int id, String name,
      {String description = ''}) async {
    final db = await _db;
    await db.update(
      'income_sources',
      {
        'name': name.trim(),
        'description': description.trim(),
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteIncomeSource(int id) async {
    final db = await _db;
    await db.update(
      'income_sources',
      {'deleted_at': _nowUtc(), 'updated_at': _nowUtc(), 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<PersonModel>> getPeople() async {
    final db = await _db;
    final rows = await db.query(
      'people',
      where: 'deleted_at IS NULL',
      orderBy: 'id DESC',
    );
    return rows.map(PersonModel.fromMap).toList();
  }

  Future<int> createPerson({
    required String name,
    String role = 'personal',
    String phone = '',
    String notes = '',
  }) async {
    final db = await _db;
    return db.insert('people', {
      'sync_uuid': _uuid.v4(),
      'name': name.trim(),
      'role': role,
      'phone': phone.trim(),
      'notes': notes.trim(),
      'updated_at': _nowUtc(),
      'is_dirty': 1,
    });
  }

  Future<void> updatePerson({
    required int id,
    required String name,
    required String role,
    String phone = '',
    String notes = '',
  }) async {
    final db = await _db;
    await db.update(
      'people',
      {
        'name': name.trim(),
        'role': role,
        'phone': phone.trim(),
        'notes': notes.trim(),
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deletePerson(int id) async {
    final db = await _db;
    await db.update(
      'people',
      {'deleted_at': _nowUtc(), 'updated_at': _nowUtc(), 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ======================== TARGETS, PLANS & DANA DARURAT ========================

  Future<List<TargetModel>> getTargets({String? kind, String? status}) async {
    final db = await _db;
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (kind != null) {
      where.add('kind = ?');
      args.add(kind);
    }
    if (status != null) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await db.query(
      'targets',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: "CASE WHEN kind = 'emergency' THEN 0 ELSE 1 END, id DESC",
    );
    return rows.map(TargetModel.fromMap).toList();
  }

  Future<void> updateTarget({
    required int id,
    required String name,
    required int targetAmount,
    String? deadline,
    String notes = '',
  }) async {
    final db = await _db;
    await db.update(
      'targets',
      {
        'name': name.trim(),
        'target_amount': targetAmount,
        'deadline': deadline,
        'notes': notes.trim(),
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<TargetTransactionModel>> getTargetTransactions(int targetId) async {
    final db = await _db;
    final rows = await db.query(
      'target_transactions',
      where: 'target_id = ? AND deleted_at IS NULL',
      whereArgs: [targetId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(TargetTransactionModel.fromMap).toList();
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
    required String direction,
    int? linkedAccountId,
    String notes = '',
  }) async {
    final db = await _db;
    String targetName = 'Target';
    await db.transaction((txn) async {
      final rows = await txn.query(
        'targets',
        where: 'id = ?',
        whereArgs: [targetId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      targetName = (rows.first['name'] as String?) ?? 'Target';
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

    if (linkedAccountId != null && deltaAmount > 0) {
      await addTransaction(
        accountId: linkedAccountId,
        type: direction == 'withdraw' ? 'income' : 'expense',
        amount: deltaAmount,
        bookType: 'personal',
        date: DateTime.now().toIso8601String().substring(0, 10),
        description: direction == 'withdraw'
            ? '[Tarik Target] $targetName'
            : '[Setor Target] $targetName',
      );
    }
  }

  /// Realisasi Rencana Belanja: catat pengeluaran & tandai status='completed' (tidak hilang).
  Future<void> realizeShoppingPlan({
    required TargetModel plan,
    required int accountId,
    required int actualAmount,
    int? categoryId,
  }) async {
    await addTransaction(
      accountId: accountId,
      categoryId: categoryId,
      type: 'expense',
      amount: actualAmount,
      bookType: 'personal',
      date: DateTime.now().toIso8601String().substring(0, 10),
      description: '[Realisasi Belanja] ${plan.name}',
    );
    if (plan.id != null) {
      final db = await _db;
      await db.update(
        'targets',
        {
          'status': 'completed',
          'current_amount': actualAmount,
          'updated_at': _nowUtc(),
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [plan.id],
      );
    }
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

  Future<void> updateDebtOrReceivable({
    required String kind,
    required int id,
    required String personName,
    required int totalAmount,
    String? dueDate,
    String notes = '',
  }) async {
    final db = await _db;
    final table = kind == 'debt' ? 'debts' : 'receivables';
    await db.update(
      table,
      {
        'person_name': personName.trim(),
        'total_amount': totalAmount,
        'due_date': dueDate,
        'notes': notes.trim(),
        'updated_at': _nowUtc(),
        'is_dirty': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<DebtPaymentModel>> getDebtPayments(
      String kind, int parentId) async {
    final db = await _db;
    final rows = await db.query(
      'debt_payments',
      where: 'kind = ? AND parent_id = ? AND deleted_at IS NULL',
      whereArgs: [kind, parentId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(DebtPaymentModel.fromMap).toList();
  }

  Future<void> payDebtOrReceivable({
    required String kind,
    required int id,
    required int paymentAmount,
    int? linkedAccountId,
    String notes = '',
  }) async {
    final db = await _db;
    final table = kind == 'debt' ? 'debts' : 'receivables';
    final rows = await db.query(table, where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    final personName = (rows.first['person_name'] as String?) ?? '';
    final total = (rows.first['total_amount'] as num).round();
    final paid = (rows.first['paid_amount'] as num).round();
    final nextPaid = (paid + paymentAmount).clamp(0, total);
    final status =
        nextPaid >= total ? 'paid' : (nextPaid > 0 ? 'partial' : 'open');
    final now = _nowUtc();

    await db.transaction((txn) async {
      await txn.update(
        table,
        {
          'paid_amount': nextPaid,
          'status': status,
          'updated_at': now,
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('debt_payments', {
        'sync_uuid': _uuid.v4(),
        'kind': kind,
        'parent_id': id,
        'amount': paymentAmount,
        'account_id': linkedAccountId,
        'date': DateTime.now().toIso8601String().substring(0, 10),
        'notes': notes.trim(),
        'updated_at': now,
        'is_dirty': 1,
      });
    });

    if (linkedAccountId != null && paymentAmount > 0) {
      await addTransaction(
        accountId: linkedAccountId,
        type: kind == 'debt' ? 'expense' : 'income',
        amount: paymentAmount,
        bookType: 'personal',
        date: DateTime.now().toIso8601String().substring(0, 10),
        description: kind == 'debt'
            ? '[Bayar Hutang] $personName'
            : '[Terima Piutang] $personName',
      );
    }
  }

  Future<void> voidDebtPayment(DebtPaymentModel payment) async {
    if (payment.id == null) return;
    final db = await _db;
    final table = payment.kind == 'debt' ? 'debts' : 'receivables';
    final now = _nowUtc();
    await db.transaction((txn) async {
      await txn.update(
        'debt_payments',
        {'deleted_at': now, 'updated_at': now, 'is_dirty': 1},
        where: 'id = ?',
        whereArgs: [payment.id],
      );
      final rows = await txn.query(table,
          where: 'id = ?', whereArgs: [payment.parentId], limit: 1);
      if (rows.isEmpty) return;
      final total = (rows.first['total_amount'] as num).round();
      final paid = (rows.first['paid_amount'] as num).round();
      final nextPaid = (paid - payment.amount).clamp(0, total);
      final status =
          nextPaid >= total ? 'paid' : (nextPaid > 0 ? 'partial' : 'open');
      await txn.update(
        table,
        {
          'paid_amount': nextPaid,
          'status': status,
          'updated_at': now,
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [payment.parentId],
      );
    });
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

  // ======================== DASHBOARD SUMMARY + SKOR KESEHATAN ========================

  Future<DashboardSummary> getDashboardSummary({
    required String bookType,
    DateTime? referenceDate,
    int monthlyLivingCost = 0,
  }) async {
    final now = referenceDate ?? DateTime.now();
    final accounts = await getAccounts(bookType: bookType);

    int totalAssets = 0;
    int totalUsableOperational = 0;
    int totalSaving = 0;
    int totalBusiness = 0;
    int totalHeld = 0;
    int totalCustodialAndHeld = 0;

    for (final a in accounts) {
      totalHeld += a.heldBalance;
      final isCustodial =
          a.walletRole == 'entrusted' || a.bookType == 'custodial' || a.excludeFromTotal;

      if (isCustodial) {
        totalCustodialAndHeld += a.balance;
      } else {
        totalAssets += a.balance;
        if (a.heldBalance > 0) {
          totalCustodialAndHeld += a.heldBalance;
        }
        if (a.walletRole == 'operational') {
          totalUsableOperational += a.usableBalance;
        } else if (a.walletRole == 'cold_saving') {
          totalSaving += a.balance;
        } else if (a.walletRole == 'business') {
          totalBusiness += a.balance;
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
      if (isOpnameTransaction(t)) continue; // Opname = koreksi saldo, bukan arus kas riil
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
    final daysLeft = (now.year == DateTime.now().year &&
            now.month == DateTime.now().month)
        ? (lastDayOfMonth - DateTime.now().day + 1).clamp(1, 31)
        : lastDayOfMonth;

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

    // Skor Kesehatan Keuangan (0 - 100, Level 1 - 5) dengan rumus transparan
    int cashflowPts = 0;
    if (monthIncome > 0) {
      final rate = (monthIncome - monthExpense) / monthIncome;
      cashflowPts = rate >= 0.20
          ? 30
          : (rate >= 0.10 ? 22 : (rate >= 0 ? 14 : 4));
    } else if (totalUsableOperational > 0) {
      cashflowPts = 15;
    }

    int budgetPts = 15;
    if (totalBudgetLimit > 0) {
      final ratio = totalBudgetSpent / totalBudgetLimit;
      budgetPts = ratio <= 0.85 ? 25 : (ratio <= 1.0 ? 18 : 6);
    }

    final estLiving = monthlyLivingCost > 0
        ? monthlyLivingCost
        : (monthExpense > 0 ? monthExpense : 1);
    final efMonths = emergencyFundTotal / estLiving;
    final efPts = efMonths >= 6
        ? 25
        : (efMonths >= 3 ? 18 : (efMonths >= 1 ? 10 : 4));

    final debtRatio = totalAssets > 0
        ? totalDebtRemaining / totalAssets
        : (totalDebtRemaining > 0 ? 1.0 : 0.0);
    final debtPts = debtRatio == 0
        ? 20
        : (debtRatio <= 0.3 ? 15 : (debtRatio <= 0.6 ? 9 : 3));

    final score = (cashflowPts + budgetPts + efPts + debtPts).clamp(0, 100);
    final level = score >= 85
        ? 5
        : (score >= 70 ? 4 : (score >= 55 ? 3 : (score >= 40 ? 2 : 1)));
    final label = switch (level) {
      5 => 'Level 5 · Sangat Sehat',
      4 => 'Level 4 · Sehat & Stabil',
      3 => 'Level 3 · Cukup Baik',
      2 => 'Level 2 · Perlu Waspada',
      _ => 'Level 1 · Kritis',
    };
    final breakdown =
        'Arus Kas $cashflowPts/30 · Disiplin Budget $budgetPts/25 · Dana Darurat $efPts/25 · Beban Hutang $debtPts/20';

    return DashboardSummary(
      totalAssets: totalAssets,
      totalUsableOperational: totalUsableOperational,
      totalSavingBalance: totalSaving,
      totalBusinessBalance: totalBusiness,
      totalHeldBalance: totalHeld,
      totalCustodialAndHeld: totalCustodialAndHeld,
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
      healthScore: FinancialHealthScore(
        score: score,
        level: level,
        label: label,
        breakdown: breakdown,
      ),
    );
  }

  // ======================== ANALITIK GRAFIK & EKSPOR CSV ========================

  Future<List<MonthlyTrendPoint>> getMonthlyTrend({
    required String bookType,
    int months = 6,
    DateTime? referenceDate,
  }) async {
    final db = await _db;
    final ref = referenceDate ?? DateTime.now();
    const shortMonths = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];

    final points = <MonthlyTrendPoint>[];
    for (int i = months - 1; i >= 0; i--) {
      final d = DateTime(ref.year, ref.month - i, 1);
      final prefix = '${d.year}-${d.month.toString().padLeft(2, '0')}';
      final where = <String>[
        't.deleted_at IS NULL',
        't.date LIKE ?',
        _notOpnameSql,
      ];
      final args = <Object?>['$prefix%'];
      if (bookType != 'all' && bookType.isNotEmpty) {
        where.add('t.book_type = ?');
        args.add(bookType);
      }

      final rows = await db.rawQuery('''
        SELECT
          COALESCE(SUM(CASE WHEN t.type = 'income' THEN t.amount ELSE 0 END), 0) AS inc,
          COALESCE(SUM(CASE WHEN t.type = 'expense' THEN t.amount ELSE 0 END), 0) AS exp
        FROM transactions t
        LEFT JOIN categories c ON c.id = t.category_id
        WHERE ${where.join(' AND ')}
      ''', args);

      final r = rows.first;
      points.add(MonthlyTrendPoint(
        year: d.year,
        month: d.month,
        label: shortMonths[d.month],
        income: (r['inc'] as num).round(),
        expense: (r['exp'] as num).round(),
      ));
    }
    return points;
  }

  Future<List<CategoryBreakdownItem>> getExpenseByCategory({
    required String bookType,
    required int month,
    required int year,
  }) async {
    final db = await _db;
    final prefix = '$year-${month.toString().padLeft(2, '0')}';
    final where = <String>[
      't.deleted_at IS NULL',
      "t.type = 'expense'",
      't.date LIKE ?',
      _notOpnameSql,
    ];
    final args = <Object?>['$prefix%'];
    if (bookType != 'all' && bookType.isNotEmpty) {
      where.add('t.book_type = ?');
      args.add(bookType);
    }

    final rows = await db.rawQuery('''
      SELECT COALESCE(c.name, 'Lainnya') AS category_name,
             COALESCE(SUM(t.amount), 0) AS total
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE ${where.join(' AND ')}
      GROUP BY COALESCE(c.name, 'Lainnya')
      ORDER BY total DESC
    ''', args);

    final grandTotal = rows.fold<int>(
      0,
      (s, r) => s + (r['total'] as num).round(),
    );
    if (grandTotal <= 0) return [];

    return rows.map((r) {
      final total = (r['total'] as num).round();
      return CategoryBreakdownItem(
        categoryName: r['category_name'] as String,
        totalAmount: total,
        percentage: (total / grandTotal) * 100,
      );
    }).toList();
  }

  /// Ringkasan arus kas riil per bank/dompet (bersih dari Opname & transfer antar rekening sendiri).
  Future<List<AccountCashflowItem>> getRealCashflowByAccount({
    required String bookType,
    required int month,
    required int year,
  }) async {
    final accounts = await getAccounts(bookType: bookType);
    final txs = await getTransactions(
      bookType: bookType,
      month: month,
      year: year,
      limit: 5000,
    );

    final incByAcc = <int, int>{};
    final expByAcc = <int, int>{};
    final catExpByAcc = <int, Map<String, int>>{};

    for (final t in txs) {
      if (t.type == 'transfer' || isOpnameTransaction(t)) continue;
      if (t.type == 'income') {
        incByAcc[t.accountId] = (incByAcc[t.accountId] ?? 0) + t.amount;
      } else if (t.type == 'expense') {
        expByAcc[t.accountId] = (expByAcc[t.accountId] ?? 0) + t.amount;
        final catName = t.categoryName ?? 'Lainnya';
        final map = catExpByAcc.putIfAbsent(t.accountId, () => {});
        map[catName] = (map[catName] ?? 0) + t.amount;
      }
    }

    final result = <AccountCashflowItem>[];
    for (final a in accounts) {
      final aid = a.id!;
      final inc = incByAcc[aid] ?? 0;
      final exp = expByAcc[aid] ?? 0;
      if (inc == 0 && exp == 0 && a.balance == 0) continue;

      String? topCat;
      int topAmt = 0;
      final cats = catExpByAcc[aid];
      if (cats != null && cats.isNotEmpty) {
        for (final e in cats.entries) {
          if (e.value > topAmt) {
            topAmt = e.value;
            topCat = e.key;
          }
        }
      }

      result.add(AccountCashflowItem(
        accountId: aid,
        accountName: a.name,
        accountType: a.type,
        currentBalance: a.balance,
        realIncome: inc,
        realExpense: exp,
        topExpenseCategory: topCat,
        topExpenseAmount: topAmt,
      ));
    }

    result.sort((a, b) => b.realExpense.compareTo(a.realExpense));
    return result;
  }

  Future<File> exportMonthlyCsvReport({
    required String bookType,
    required int month,
    required int year,
  }) async {
    final txs = await getTransactions(
      bookType: bookType,
      month: month,
      year: year,
      limit: 5000,
    );
    final buf = StringBuffer();
    buf.writeln('Tanggal,Jenis,Buku,Kategori,Dompet,Dompet Tujuan,Nominal,Admin,Catatan');
    for (final t in txs) {
      final desc = t.description.replaceAll('"', '""');
      final cat = (t.categoryName ?? '-').replaceAll('"', '""');
      final acc = (t.accountName ?? '-').replaceAll('"', '""');
      final toAcc = (t.toAccountName ?? '-').replaceAll('"', '""');
      buf.writeln(
        '${t.date},${t.type},${t.bookType},"$cat","$acc","$toAcc",${t.amount},${t.adminFee},"$desc"',
      );
    }

    final dir = await getApplicationDocumentsDirectory();
    final reportDir = Directory(p.join(dir.path, 'AturDana_Reports'));
    if (!await reportDir.exists()) {
      await reportDir.create(recursive: true);
    }
    final file = File(
      p.join(
        reportDir.path,
        'laporan_aturdana_${year}_${month.toString().padLeft(2, '0')}_$bookType.csv',
      ),
    );
    return file.writeAsString(buf.toString());
  }

  // ======================== DETAIL REKENING, MOM TREND & NOTIFIKASI ========================

  Future<AccountDetailStats?> getAccountDetailStats(
    int accountId, {
    int? month,
    int? year,
  }) async {
    final db = await _db;
    final accRows = await db.query(
      'accounts',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [accountId],
      limit: 1,
    );
    if (accRows.isEmpty) return null;
    final acc = AccountModel.fromMap(accRows.first);

    final txs = await getTransactions(
      accountId: accountId,
      month: month,
      year: year,
      limit: 1000,
    );

    int totalIn = 0;
    int totalOut = 0;
    final expMap = <String, int>{};
    final incMap = <String, int>{};

    for (final t in txs) {
      if (t.type == 'income' && t.accountId == accountId) {
        totalIn += t.amount;
        final key = t.categoryName ?? 'Pemasukan';
        incMap[key] = (incMap[key] ?? 0) + t.amount;
      } else if (t.type == 'expense' && t.accountId == accountId) {
        totalOut += t.amount;
        final key = t.categoryName ?? 'Pengeluaran';
        expMap[key] = (expMap[key] ?? 0) + t.amount;
      } else if (t.type == 'transfer') {
        if (t.accountId == accountId) {
          final outAmt = t.amount + t.adminFee;
          totalOut += outAmt;
          final key = 'Transfer ke ${t.toAccountName ?? 'Dompet Lain'}';
          expMap[key] = (expMap[key] ?? 0) + outAmt;
        }
        if (t.toAccountId == accountId) {
          totalIn += t.amount;
          final key = 'Transfer dari ${t.accountName ?? 'Dompet Lain'}';
          incMap[key] = (incMap[key] ?? 0) + t.amount;
        }
      }
    }

    List<CategoryBreakdownItem> toList(Map<String, int> m, int grand) {
      if (grand <= 0) return [];
      final entries = m.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return entries
          .map((e) => CategoryBreakdownItem(
                categoryName: e.key,
                totalAmount: e.value,
                percentage: (e.value / grand) * 100,
              ))
          .toList();
    }

    return AccountDetailStats(
      account: acc,
      totalIn: totalIn,
      totalOut: totalOut,
      expenseByCategory: toList(expMap, totalOut),
      incomeByCategory: toList(incMap, totalIn),
      transactions: txs,
    );
  }

  Future<MomTrendInfo> getMomComparison({
    required String bookType,
    required int month,
    required int year,
  }) async {
    final cur = await getDashboardSummary(
      bookType: bookType,
      referenceDate: DateTime(year, month, 1),
    );
    final prevDate = DateTime(year, month - 1, 1);
    final prev = await getDashboardSummary(
      bookType: bookType,
      referenceDate: prevDate,
    );

    final incPct = prev.monthIncome > 0
        ? ((cur.monthIncome - prev.monthIncome) / prev.monthIncome) * 100
        : null;
    final expPct = prev.monthExpense > 0
        ? ((cur.monthExpense - prev.monthExpense) / prev.monthExpense) * 100
        : null;

    return MomTrendInfo(
      incomeChangePct: incPct,
      expenseChangePct: expPct,
    );
  }

  Future<List<LocalNotificationItem>> getLocalNotifications() async {
    final items = <LocalNotificationItem>[];
    final now = DateTime.now();

    // 1. Pengingat Jadwal Rutin H-3 / Terlambat
    final dueRec = await getDueRecurringItems(now: now);
    for (final r in dueRec) {
      final d = r.daysUntilDue(now);
      items.add(LocalNotificationItem(
        id: 'rec_${r.id}',
        title: 'Jadwal Rutin: ${r.title}',
        subtitle: d < 0
            ? 'Terlambat ${d.abs()} hari · Nominal Rp ${r.amount}'
            : (d == 0
                ? 'Jatuh tempo hari ini · Nominal Rp ${r.amount}'
                : 'Jatuh tempo H-$d · Nominal Rp ${r.amount}'),
        severity: d <= 0 ? 'danger' : 'warning',
        targetRoute: 'recurring',
      ));
    }

    // 2. Budget >= 80% atau Overbudget
    final budgets = await getBudgets(month: now.month, year: now.year);
    for (final b in budgets) {
      if (b.remainingAmount < 0) {
        items.add(LocalNotificationItem(
          id: 'bgt_${b.id}',
          title: 'Budget ${b.categoryName} Melebihi Batas',
          subtitle: 'Lebih Rp ${b.remainingAmount.abs()} dari limit bulanan',
          severity: 'danger',
          targetRoute: 'budgets',
        ));
      } else if (b.usageRatio >= 0.8) {
        items.add(LocalNotificationItem(
          id: 'bgt_${b.id}',
          title: 'Budget ${b.categoryName} Hampir Habis (${(b.usageRatio * 100).round()}%)',
          subtitle: 'Sisa jatah bulan ini tinggal Rp ${b.remainingAmount}',
          severity: 'warning',
          targetRoute: 'budgets',
        ));
      }
    }

    // 3. Hutang / Piutang aktif belum lunas
    final debts = await getDebtsOrReceivables('debt');
    final activeDebts = debts.where((d) => d.status != 'paid').toList();
    if (activeDebts.isNotEmpty) {
      final tot = activeDebts.fold<int>(0, (s, d) => s + d.remainingAmount);
      items.add(LocalNotificationItem(
        id: 'debt_summary',
        title: '${activeDebts.length} Hutang Aktif Belum Lunas',
        subtitle: 'Total sisa kewajiban Rp $tot',
        severity: 'info',
        targetRoute: 'debts',
      ));
    }

    return items;
  }

  Future<void> resetAllData() async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.execute('PRAGMA foreign_keys = OFF');
      for (final t in [
        'recurring_items',
        'target_transactions',
        'transactions',
        'budget_pockets',
        'targets',
        'debts',
        'receivables',
        'categories',
        'accounts',
      ]) {
        await txn.delete(t);
      }
      await txn.execute('PRAGMA foreign_keys = ON');
    });
    await DatabaseHelper.seedDefaultCategories(db);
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
      'debt_payments',
      'recurring_items',
      'income_sources',
      'people',
    ];
    final payload = <String, dynamic>{
      'app': 'AturDana Mobile',
      'schema_version': 4,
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
        'debt_payments',
        'income_sources',
        'people',
        'recurring_items',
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
