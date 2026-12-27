import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  static const _uuid = Uuid();

  Database? _db;

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<void> initForTest(Database db) async {
    _db = db;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'aturdana_local_v1.db');
    return openDatabase(
      fullPath,
      version: 6,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await createSchema(db);
        await seedDefaultCategories(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createRecurringTable(db);
        }
        if (oldVersion < 3) {
          await _upgradeToV3(db);
        }
        if (oldVersion < 4) {
          await _upgradeToV4(db);
        }
        if (oldVersion < 5) {
          await _upgradeToV5(db);
        }
        if (oldVersion < 6) {
          await _createReconcileLogsTable(db);
        }
      },
    );
  }

  static Future<void> _createReconcileLogsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reconcile_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_id INTEGER NOT NULL,
        account_name TEXT NOT NULL,
        action_type TEXT NOT NULL,
        file_name TEXT NOT NULL DEFAULT '',
        tx_count INTEGER NOT NULL DEFAULT 0,
        tx_ids_json TEXT NOT NULL DEFAULT '[]',
        balance_before INTEGER NOT NULL DEFAULT 0,
        balance_after INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        undone_at TEXT
      )
    ''');
  }

  static Future<void> _upgradeToV5(Database db) async {
    try {
      await db.execute(
        "ALTER TABLE accounts ADD COLUMN account_number TEXT NOT NULL DEFAULT ''",
      );
    } catch (_) {}
    await _createSmartRulesTable(db);
  }

  static Future<void> _createSmartRulesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS smart_rules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        keyword TEXT NOT NULL,
        account_id INTEGER,
        direction TEXT NOT NULL DEFAULT 'any',
        category_id INTEGER,
        book_type TEXT,
        priority INTEGER NOT NULL DEFAULT 10,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (account_id) REFERENCES accounts(id),
        FOREIGN KEY (category_id) REFERENCES categories(id)
      )
    ''');
  }

  static Future<void> _upgradeToV4(Database db) async {
    try {
      await db.execute(
        "ALTER TABLE targets ADD COLUMN status TEXT NOT NULL DEFAULT 'active'",
      );
    } catch (_) {}
    await _createDebtPaymentsTable(db);
  }

  static Future<void> _createDebtPaymentsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS debt_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        kind TEXT NOT NULL,
        parent_id INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        account_id INTEGER,
        date TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');
  }

  static Future<void> _upgradeToV3(Database db) async {
    try {
      await db.execute(
        'ALTER TABLE budget_pockets ADD COLUMN locked_amount INTEGER NOT NULL DEFAULT 0',
      );
    } catch (_) {}
    await _createMasterRelationTables(db);
  }

  static Future<void> _createMasterRelationTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS income_sources (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS people (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'personal',
        phone TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');
  }

  static Future<void> _createRecurringTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        type TEXT NOT NULL DEFAULT 'expense',
        amount INTEGER NOT NULL,
        account_id INTEGER NOT NULL,
        category_id INTEGER,
        book_type TEXT NOT NULL DEFAULT 'personal',
        day_of_month INTEGER NOT NULL DEFAULT 1,
        last_executed_ym TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (account_id) REFERENCES accounts(id),
        FOREIGN KEY (category_id) REFERENCES categories(id)
      )
    ''');
  }

  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        account_number TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL DEFAULT 'bank',
        wallet_role TEXT NOT NULL DEFAULT 'operational',
        book_type TEXT NOT NULL DEFAULT 'personal',
        initial_balance INTEGER NOT NULL DEFAULT 0,
        balance INTEGER NOT NULL DEFAULT 0,
        held_balance INTEGER NOT NULL DEFAULT 0,
        exclude_from_total INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        icon TEXT NOT NULL DEFAULT 'category',
        color TEXT NOT NULL DEFAULT '#F97316',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        account_id INTEGER NOT NULL,
        to_account_id INTEGER,
        category_id INTEGER,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        admin_fee INTEGER NOT NULL DEFAULT 0,
        book_type TEXT NOT NULL DEFAULT 'personal',
        date TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        receipt_path TEXT,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (account_id) REFERENCES accounts(id),
        FOREIGN KEY (to_account_id) REFERENCES accounts(id),
        FOREIGN KEY (category_id) REFERENCES categories(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE budget_pockets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        category_id INTEGER NOT NULL,
        month INTEGER NOT NULL,
        year INTEGER NOT NULL,
        limit_amount INTEGER NOT NULL,
        locked_amount INTEGER NOT NULL DEFAULT 0,
        is_locked INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (category_id) REFERENCES categories(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE targets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'saving',
        status TEXT NOT NULL DEFAULT 'active',
        target_amount INTEGER NOT NULL,
        current_amount INTEGER NOT NULL DEFAULT 0,
        deadline TEXT,
        notes TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE target_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        target_id INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        direction TEXT NOT NULL DEFAULT 'deposit',
        date TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (target_id) REFERENCES targets(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE debts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        person_name TEXT NOT NULL,
        total_amount INTEGER NOT NULL,
        paid_amount INTEGER NOT NULL DEFAULT 0,
        due_date TEXT,
        notes TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'open',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE receivables (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_uuid TEXT NOT NULL UNIQUE,
        person_name TEXT NOT NULL,
        total_amount INTEGER NOT NULL,
        paid_amount INTEGER NOT NULL DEFAULT 0,
        due_date TEXT,
        notes TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'open',
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        is_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await _createRecurringTable(db);
    await _createMasterRelationTables(db);
    await _createDebtPaymentsTable(db);
    await _createSmartRulesTable(db);
    await _createReconcileLogsTable(db);

    await db.execute(
      'CREATE INDEX idx_tx_date ON transactions(date DESC, id DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_tx_account ON transactions(account_id, deleted_at)',
    );
    await db.execute(
      'CREATE INDEX idx_tx_book ON transactions(book_type, deleted_at)',
    );
    await db.execute(
      'CREATE INDEX idx_budget_period ON budget_pockets(year, month, deleted_at)',
    );
  }

  /// Kategori spesifik satu-satu sesuai standar wajib AturDana (tidak digabung).
  static Future<void> seedDefaultCategories(Database db) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final expenseCategories = [
      ('Makan Harian', 'restaurant', '#EA580C'),
      ('Jajan, Kopi & Minuman', 'local_cafe', '#D97706'),
      ('Belanja Dapur & Sembako', 'shopping_basket', '#65A30D'),
      ('Listrik', 'bolt', '#CA8A04'),
      ('Air', 'water_drop', '#0284C7'),
      ('Paket Data & Pulsa', 'smartphone', '#2563EB'),
      ('WiFi & Internet Rumah', 'wifi', '#4F46E5'),
      ('Bensin & BBM', 'local_gas_station', '#DC2626'),
      ('Transportasi & Ojol', 'directions_bike', '#0891B2'),
      ('Kos / Sewa Rumah', 'home', '#7C3AED'),
      ('Kesehatan & Obat', 'medical_services', '#E11D48'),
      ('Pakaian & Perawatan', 'checkroom', '#DB2777'),
      ('Sedekah & Sosial', 'volunteer_activism', '#059669'),
      ('Hiburan & Hobi', 'movie', '#9333EA'),
      ('Cicilan & Tagihan', 'receipt_long', '#B91C1C'),
      ('Operasional Bisnis', 'storefront', '#059669'),
      ('Penyesuaian Opname', 'tune', '#64748B'),
      ('Lainnya', 'more_horiz', '#64748B'),
    ];

    final incomeCategories = [
      ('Gaji', 'payments', '#059669'),
      ('Bonus & THR', 'card_giftcard', '#10B981'),
      ('Omset Bisnis', 'store', '#059669'),
      ('Freelance & Proyek', 'work', '#F97316'),
      ('Hadiah & Pemberian', 'redeem', '#16A34A'),
      ('Dividen & Bunga', 'trending_up', '#0284C7'),
      ('Penyesuaian Opname', 'tune', '#64748B'),
      ('Pemasukan Lainnya', 'add_circle', '#475569'),
    ];

    final batch = db.batch();
    for (final c in expenseCategories) {
      batch.insert('categories', {
        'sync_uuid': _uuid.v4(),
        'name': c.$1,
        'type': 'expense',
        'icon': c.$2,
        'color': c.$3,
        'updated_at': now,
        'is_dirty': 1,
      });
    }
    for (final c in incomeCategories) {
      batch.insert('categories', {
        'sync_uuid': _uuid.v4(),
        'name': c.$1,
        'type': 'income',
        'icon': c.$2,
        'color': c.$3,
        'updated_at': now,
        'is_dirty': 1,
      });
    }
    await batch.commit(noResult: true);
  }
}
