class AccountModel {
  final int? id;
  final String syncUuid;
  final String name;
  final String type; // cash, bank, ewallet, investment
  final String walletRole; // operational, cold_saving, business, entrusted
  final String bookType; // personal, business
  final int initialBalance;
  final int balance;
  final int heldBalance; // Saldo ditahan di dalam 1 rekening (mis. dana titipan)
  final bool excludeFromTotal; // Pisahkan dari aset siap pakai (mis. dana titipan)
  final bool isActive;
  final String updatedAt;
  final String? deletedAt;

  const AccountModel({
    this.id,
    required this.syncUuid,
    required this.name,
    this.type = 'bank',
    this.walletRole = 'operational',
    this.bookType = 'personal',
    this.initialBalance = 0,
    this.balance = 0,
    this.heldBalance = 0,
    this.excludeFromTotal = false,
    this.isActive = true,
    required this.updatedAt,
    this.deletedAt,
  });

  int get usableBalance {
    final usable = balance - heldBalance;
    return usable < 0 ? 0 : usable;
  }

  String get walletRoleLabel {
    switch (walletRole) {
      case 'cold_saving':
        return 'Tabungan Dingin';
      case 'business':
        return 'Buku Bisnis';
      case 'entrusted':
        return 'Dana Titipan';
      default:
        return 'Operasional';
    }
  }

  factory AccountModel.fromMap(Map<String, dynamic> map) {
    return AccountModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      name: map['name'] as String,
      type: (map['type'] as String?) ?? 'bank',
      walletRole: (map['wallet_role'] as String?) ?? 'operational',
      bookType: (map['book_type'] as String?) ?? 'personal',
      initialBalance: (map['initial_balance'] as num?)?.round() ?? 0,
      balance: (map['balance'] as num?)?.round() ?? 0,
      heldBalance: (map['held_balance'] as num?)?.round() ?? 0,
      excludeFromTotal: ((map['exclude_from_total'] as int?) ?? 0) == 1,
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'sync_uuid': syncUuid,
        'name': name,
        'type': type,
        'wallet_role': walletRole,
        'book_type': bookType,
        'initial_balance': initialBalance,
        'balance': balance,
        'held_balance': heldBalance,
        'exclude_from_total': excludeFromTotal ? 1 : 0,
        'is_active': isActive ? 1 : 0,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class CategoryModel {
  final int? id;
  final String syncUuid;
  final String name;
  final String type; // income, expense
  final String icon;
  final String color;
  final String updatedAt;
  final String? deletedAt;

  const CategoryModel({
    this.id,
    required this.syncUuid,
    required this.name,
    required this.type,
    this.icon = 'category',
    this.color = '#0F766E',
    required this.updatedAt,
    this.deletedAt,
  });

  factory CategoryModel.fromMap(Map<String, dynamic> map) {
    return CategoryModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      name: map['name'] as String,
      type: map['type'] as String,
      icon: (map['icon'] as String?) ?? 'category',
      color: (map['color'] as String?) ?? '#0F766E',
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'sync_uuid': syncUuid,
        'name': name,
        'type': type,
        'icon': icon,
        'color': color,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class TransactionModel {
  final int? id;
  final String syncUuid;
  final int accountId;
  final int? toAccountId;
  final int? categoryId;
  final String type; // income, expense, transfer
  final int amount;
  final int adminFee;
  final String bookType; // personal, business (selalu eksplisit)
  final String date; // YYYY-MM-DD
  final String description;
  final String? receiptPath;
  final String updatedAt;
  final String? deletedAt;

  // Joined display fields (opsional)
  final String? accountName;
  final String? toAccountName;
  final String? categoryName;

  const TransactionModel({
    this.id,
    required this.syncUuid,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.type,
    required this.amount,
    this.adminFee = 0,
    this.bookType = 'personal',
    required this.date,
    this.description = '',
    this.receiptPath,
    required this.updatedAt,
    this.deletedAt,
    this.accountName,
    this.toAccountName,
    this.categoryName,
  });

  factory TransactionModel.fromMap(Map<String, dynamic> map) {
    return TransactionModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      accountId: map['account_id'] as int,
      toAccountId: map['to_account_id'] as int?,
      categoryId: map['category_id'] as int?,
      type: map['type'] as String,
      amount: (map['amount'] as num).round(),
      adminFee: (map['admin_fee'] as num?)?.round() ?? 0,
      bookType: (map['book_type'] as String?) ?? 'personal',
      date: map['date'] as String,
      description: (map['description'] as String?) ?? '',
      receiptPath: map['receipt_path'] as String?,
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
      accountName: map['account_name'] as String?,
      toAccountName: map['to_account_name'] as String?,
      categoryName: map['category_name'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'sync_uuid': syncUuid,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'category_id': categoryId,
        'type': type,
        'amount': amount,
        'admin_fee': adminFee,
        'book_type': bookType,
        'date': date,
        'description': description,
        'receipt_path': receiptPath,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class BudgetPocketModel {
  final int? id;
  final String syncUuid;
  final int categoryId;
  final int month;
  final int year;
  final int limitAmount;
  final bool isLocked;
  final String updatedAt;
  final String? deletedAt;

  // Joined / computed
  final String? categoryName;
  final int spentAmount;

  const BudgetPocketModel({
    this.id,
    required this.syncUuid,
    required this.categoryId,
    required this.month,
    required this.year,
    required this.limitAmount,
    this.isLocked = false,
    required this.updatedAt,
    this.deletedAt,
    this.categoryName,
    this.spentAmount = 0,
  });

  int get remainingAmount => limitAmount - spentAmount;
  double get usageRatio =>
      limitAmount > 0 ? (spentAmount / limitAmount).clamp(0.0, 2.0) : 0.0;

  factory BudgetPocketModel.fromMap(Map<String, dynamic> map, {int spent = 0}) {
    return BudgetPocketModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      categoryId: map['category_id'] as int,
      month: map['month'] as int,
      year: map['year'] as int,
      limitAmount: (map['limit_amount'] as num).round(),
      isLocked: ((map['is_locked'] as int?) ?? 0) == 1,
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
      categoryName: map['category_name'] as String?,
      spentAmount: spent,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'sync_uuid': syncUuid,
        'category_id': categoryId,
        'month': month,
        'year': year,
        'limit_amount': limitAmount,
        'is_locked': isLocked ? 1 : 0,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class TargetModel {
  final int? id;
  final String syncUuid;
  final String name;
  final String kind; // saving, emergency, plan
  final int targetAmount;
  final int currentAmount;
  final String? deadline;
  final String notes;
  final String updatedAt;
  final String? deletedAt;

  const TargetModel({
    this.id,
    required this.syncUuid,
    required this.name,
    this.kind = 'saving',
    required this.targetAmount,
    this.currentAmount = 0,
    this.deadline,
    this.notes = '',
    required this.updatedAt,
    this.deletedAt,
  });

  double get progress =>
      targetAmount > 0 ? (currentAmount / targetAmount).clamp(0.0, 1.0) : 0.0;

  factory TargetModel.fromMap(Map<String, dynamic> map) {
    return TargetModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      name: map['name'] as String,
      kind: (map['kind'] as String?) ?? 'saving',
      targetAmount: (map['target_amount'] as num).round(),
      currentAmount: (map['current_amount'] as num?)?.round() ?? 0,
      deadline: map['deadline'] as String?,
      notes: (map['notes'] as String?) ?? '',
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'sync_uuid': syncUuid,
        'name': name,
        'kind': kind,
        'target_amount': targetAmount,
        'current_amount': currentAmount,
        'deadline': deadline,
        'notes': notes,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

class DebtReceivableModel {
  final int? id;
  final String syncUuid;
  final String kind; // debt (hutang), receivable (piutang)
  final String personName;
  final int totalAmount;
  final int paidAmount;
  final String? dueDate;
  final String notes;
  final String status; // open, partial, paid
  final String updatedAt;
  final String? deletedAt;

  const DebtReceivableModel({
    this.id,
    required this.syncUuid,
    required this.kind,
    required this.personName,
    required this.totalAmount,
    this.paidAmount = 0,
    this.dueDate,
    this.notes = '',
    this.status = 'open',
    required this.updatedAt,
    this.deletedAt,
  });

  int get remainingAmount {
    final rem = totalAmount - paidAmount;
    return rem < 0 ? 0 : rem;
  }

  factory DebtReceivableModel.fromMap(Map<String, dynamic> map, String kind) {
    return DebtReceivableModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      kind: kind,
      personName: map['person_name'] as String,
      totalAmount: (map['total_amount'] as num).round(),
      paidAmount: (map['paid_amount'] as num?)?.round() ?? 0,
      dueDate: map['due_date'] as String?,
      notes: (map['notes'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'open',
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'sync_uuid': syncUuid,
        'person_name': personName,
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'due_date': dueDate,
        'notes': notes,
        'status': status,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}
