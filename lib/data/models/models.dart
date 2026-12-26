class AccountModel {
  final int? id;
  final String syncUuid;
  final String name;
  final String accountNumber;
  final String type; // cash, bank, ewallet, investment
  final String walletRole; // operational, cold_saving, business, entrusted
  final String bookType; // personal, business, custodial
  final int initialBalance;
  final int balance;
  final int heldBalance;
  final bool excludeFromTotal;
  final bool isActive;
  final String updatedAt;
  final String? deletedAt;

  const AccountModel({
    this.id,
    required this.syncUuid,
    required this.name,
    this.accountNumber = '',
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
        return 'Kos / Titipan';
      default:
        return 'Siap Pakai';
    }
  }

  String get typeShortLabel {
    switch (type) {
      case 'bank':
        return 'Bank';
      case 'ewallet':
        return 'E-Wallet';
      case 'investment':
        return 'Investasi';
      default:
        return 'Tunai';
    }
  }

  factory AccountModel.fromMap(Map<String, dynamic> map) {
    return AccountModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      name: map['name'] as String,
      accountNumber: (map['account_number'] as String?) ?? '',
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
    this.color = '#F97316',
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
      color: (map['color'] as String?) ?? '#F97316',
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }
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
  final String bookType; // personal, business, custodial
  final String date; // YYYY-MM-DD
  final String description;
  final String? receiptPath;
  final String updatedAt;
  final String? deletedAt;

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
}

class BudgetPocketModel {
  final int? id;
  final String syncUuid;
  final int categoryId;
  final int month;
  final int year;
  final int limitAmount;
  final int lockedAmount;
  final bool isLocked;
  final String updatedAt;
  final String? deletedAt;
  final String? categoryName;
  final int spentAmount;

  const BudgetPocketModel({
    this.id,
    required this.syncUuid,
    required this.categoryId,
    required this.month,
    required this.year,
    required this.limitAmount,
    this.lockedAmount = 0,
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
      lockedAmount: (map['locked_amount'] as num?)?.round() ?? 0,
      isLocked: ((map['is_locked'] as int?) ?? 0) == 1,
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
      categoryName: map['category_name'] as String?,
      spentAmount: spent,
    );
  }
}

class TargetModel {
  final int? id;
  final String syncUuid;
  final String name;
  final String kind; // saving, emergency, plan
  final String status; // active, completed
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
    this.status = 'active',
    required this.targetAmount,
    this.currentAmount = 0,
    this.deadline,
    this.notes = '',
    required this.updatedAt,
    this.deletedAt,
  });

  double get progress =>
      targetAmount > 0 ? (currentAmount / targetAmount).clamp(0.0, 1.0) : 0.0;

  int get remainingAmount {
    final rem = targetAmount - currentAmount;
    return rem < 0 ? 0 : rem;
  }

  factory TargetModel.fromMap(Map<String, dynamic> map) {
    return TargetModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      name: map['name'] as String,
      kind: (map['kind'] as String?) ?? 'saving',
      status: (map['status'] as String?) ?? 'active',
      targetAmount: (map['target_amount'] as num).round(),
      currentAmount: (map['current_amount'] as num?)?.round() ?? 0,
      deadline: map['deadline'] as String?,
      notes: (map['notes'] as String?) ?? '',
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }
}

class TargetTransactionModel {
  final int? id;
  final int targetId;
  final int amount;
  final String direction; // deposit | withdraw
  final String date;
  final String notes;

  const TargetTransactionModel({
    this.id,
    required this.targetId,
    required this.amount,
    required this.direction,
    required this.date,
    this.notes = '',
  });

  factory TargetTransactionModel.fromMap(Map<String, dynamic> map) {
    return TargetTransactionModel(
      id: map['id'] as int?,
      targetId: map['target_id'] as int,
      amount: (map['amount'] as num).round(),
      direction: (map['direction'] as String?) ?? 'deposit',
      date: (map['date'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
    );
  }
}

class DebtPaymentModel {
  final int? id;
  final String kind; // debt | receivable
  final int parentId;
  final int amount;
  final int? accountId;
  final String date;
  final String notes;

  const DebtPaymentModel({
    this.id,
    required this.kind,
    required this.parentId,
    required this.amount,
    this.accountId,
    required this.date,
    this.notes = '',
  });

  factory DebtPaymentModel.fromMap(Map<String, dynamic> map) {
    return DebtPaymentModel(
      id: map['id'] as int?,
      kind: (map['kind'] as String?) ?? 'debt',
      parentId: map['parent_id'] as int,
      amount: (map['amount'] as num).round(),
      accountId: map['account_id'] as int?,
      date: (map['date'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
    );
  }
}

class DebtReceivableModel {
  final int? id;
  final String syncUuid;
  final String kind; // debt, receivable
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
}

class RecurringItemModel {
  final int? id;
  final String syncUuid;
  final String title;
  final String type; // expense, income
  final int amount;
  final int accountId;
  final int? categoryId;
  final String bookType;
  final int dayOfMonth; // 1..28
  final String? lastExecutedYm; // YYYY-MM
  final bool isActive;
  final String updatedAt;
  final String? deletedAt;

  final String? accountName;
  final String? categoryName;

  const RecurringItemModel({
    this.id,
    required this.syncUuid,
    required this.title,
    this.type = 'expense',
    required this.amount,
    required this.accountId,
    this.categoryId,
    this.bookType = 'personal',
    required this.dayOfMonth,
    this.lastExecutedYm,
    this.isActive = true,
    required this.updatedAt,
    this.deletedAt,
    this.accountName,
    this.categoryName,
  });

  int daysUntilDue(DateTime now) {
    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    final targetDay = dayOfMonth.clamp(1, lastDay);
    return targetDay - now.day;
  }

  bool isExecutedThisMonth(DateTime now) {
    final ym = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    return lastExecutedYm == ym;
  }

  factory RecurringItemModel.fromMap(Map<String, dynamic> map) {
    return RecurringItemModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      title: map['title'] as String,
      type: (map['type'] as String?) ?? 'expense',
      amount: (map['amount'] as num).round(),
      accountId: map['account_id'] as int,
      categoryId: map['category_id'] as int?,
      bookType: (map['book_type'] as String?) ?? 'personal',
      dayOfMonth: (map['day_of_month'] as num?)?.round() ?? 1,
      lastExecutedYm: map['last_executed_ym'] as String?,
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
      accountName: map['account_name'] as String?,
      categoryName: map['category_name'] as String?,
    );
  }
}

class IncomeSourceModel {
  final int? id;
  final String syncUuid;
  final String name;
  final String description;
  final String updatedAt;
  final String? deletedAt;

  const IncomeSourceModel({
    this.id,
    required this.syncUuid,
    required this.name,
    this.description = '',
    required this.updatedAt,
    this.deletedAt,
  });

  factory IncomeSourceModel.fromMap(Map<String, dynamic> map) {
    return IncomeSourceModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      name: map['name'] as String,
      description: (map['description'] as String?) ?? '',
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }
}

class PersonModel {
  final int? id;
  final String syncUuid;
  final String name;
  final String role; // client | vendor | personal
  final String phone;
  final String notes;
  final String updatedAt;
  final String? deletedAt;

  const PersonModel({
    this.id,
    required this.syncUuid,
    required this.name,
    this.role = 'personal',
    this.phone = '',
    this.notes = '',
    required this.updatedAt,
    this.deletedAt,
  });

  String get roleLabel => switch (role) {
        'client' => 'Klien',
        'vendor' => 'Vendor',
        _ => 'Personal',
      };

  factory PersonModel.fromMap(Map<String, dynamic> map) {
    return PersonModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      name: map['name'] as String,
      role: (map['role'] as String?) ?? 'personal',
      phone: (map['phone'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }
}

class SmartRuleModel {
  final int? id;
  final String syncUuid;
  final String keyword;
  final int? accountId;
  final String direction; // any | expense | income
  final int? categoryId;
  final String? bookType; // null | personal | business | custodial
  final int priority;
  final bool isActive;
  final String updatedAt;
  final String? deletedAt;

  final String? accountName;
  final String? categoryName;

  const SmartRuleModel({
    this.id,
    required this.syncUuid,
    required this.keyword,
    this.accountId,
    this.direction = 'any',
    this.categoryId,
    this.bookType,
    this.priority = 10,
    this.isActive = true,
    required this.updatedAt,
    this.deletedAt,
    this.accountName,
    this.categoryName,
  });

  factory SmartRuleModel.fromMap(Map<String, dynamic> map) {
    return SmartRuleModel(
      id: map['id'] as int?,
      syncUuid: map['sync_uuid'] as String,
      keyword: map['keyword'] as String,
      accountId: map['account_id'] as int?,
      direction: (map['direction'] as String?) ?? 'any',
      categoryId: map['category_id'] as int?,
      bookType: map['book_type'] as String?,
      priority: (map['priority'] as num?)?.round() ?? 10,
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      updatedAt: map['updated_at'] as String,
      deletedAt: map['deleted_at'] as String?,
      accountName: map['account_name'] as String?,
      categoryName: map['category_name'] as String?,
    );
  }
}

class BankFeeByAccountItem {
  final int accountId;
  final String accountName;
  final int adminAndCardFee;
  final int transferFee;
  final int penaltyFee;
  final int interestIncome;

  const BankFeeByAccountItem({
    required this.accountId,
    required this.accountName,
    this.adminAndCardFee = 0,
    this.transferFee = 0,
    this.penaltyFee = 0,
    this.interestIncome = 0,
  });

  int get totalGrossFee => adminAndCardFee + transferFee + penaltyFee;
  int get netFee => totalGrossFee - interestIncome;
}

class BankFeeAuditSummary {
  final int adminAndCardFee;
  final int transferFee;
  final int penaltyFee;
  final int interestIncome;
  final int feeTxCount;
  final List<BankFeeByAccountItem> perAccount;

  const BankFeeAuditSummary({
    this.adminAndCardFee = 0,
    this.transferFee = 0,
    this.penaltyFee = 0,
    this.interestIncome = 0,
    this.feeTxCount = 0,
    this.perAccount = const [],
  });

  int get totalGrossFee => adminAndCardFee + transferFee + penaltyFee;
  int get netFee => totalGrossFee - interestIncome;
}
