import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';
import 'finance_service.dart';

class SyncConfig {
  final String serverUrl;
  final String? token;
  final String? userEmail;
  final String? userName;
  final String? lastSyncAt;
  final bool autoSyncEnabled;
  final bool initialMerged;

  const SyncConfig({
    required this.serverUrl,
    this.token,
    this.userEmail,
    this.userName,
    this.lastSyncAt,
    required this.autoSyncEnabled,
    required this.initialMerged,
  });

  bool get isConnected => token != null && token!.isNotEmpty;
}

class ServerAccountBrief {
  final int id;
  final String syncUuid;
  final String name;
  final String type;
  final String walletRole;
  final String bookType;
  final int balance;

  const ServerAccountBrief({
    required this.id,
    required this.syncUuid,
    required this.name,
    required this.type,
    required this.walletRole,
    required this.bookType,
    required this.balance,
  });

  factory ServerAccountBrief.fromJson(Map<String, dynamic> m) =>
      ServerAccountBrief(
        id: (m['id'] as num).toInt(),
        syncUuid: m['sync_uuid'] as String,
        name: (m['name'] as String?) ?? 'Dompet',
        type: (m['type'] as String?) ?? 'bank',
        walletRole: (m['wallet_role'] as String?) ?? 'operational',
        bookType: (m['book_type'] as String?) ?? 'personal',
        balance: (m['balance'] as num?)?.round() ?? 0,
      );
}

class ServerSyncOverview {
  final String serverTime;
  final String userEmail;
  final int totalBalance;
  final int transactionCount;
  final String? firstTxDate;
  final String? lastTxDate;
  final List<ServerAccountBrief> accounts;

  const ServerSyncOverview({
    required this.serverTime,
    required this.userEmail,
    required this.totalBalance,
    required this.transactionCount,
    this.firstTxDate,
    this.lastTxDate,
    required this.accounts,
  });
}

class SyncRunResult {
  final int pushedTransactions;
  final int pulledTransactions;
  final int syncedAccounts;
  final String? backupPath;
  final String syncedAt;

  const SyncRunResult({
    required this.pushedTransactions,
    required this.pulledTransactions,
    required this.syncedAccounts,
    this.backupPath,
    required this.syncedAt,
  });
}

class SyncService {
  static const defaultServerUrl = 'https://aturdana.lutechpadang.my.id';

  static const _kServerUrl = 'aturdana_sync_server_url';
  static const _kToken = 'aturdana_sync_token';
  static const _kEmail = 'aturdana_sync_email';
  static const _kName = 'aturdana_sync_name';
  static const _kLastSyncAt = 'aturdana_sync_last_at';
  static const _kAutoSync = 'aturdana_sync_auto_enabled';
  static const _kInitialMerged = 'aturdana_sync_initial_merged';

  static bool _isSyncing = false;

  static String normalizeServerUrl(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return defaultServerUrl;
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://$u';
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (u.endsWith('/api')) {
      u = u.substring(0, u.length - 4);
    }
    return u;
  }

  static Future<SyncConfig> getConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return SyncConfig(
      serverUrl: prefs.getString(_kServerUrl) ?? defaultServerUrl,
      token: prefs.getString(_kToken),
      userEmail: prefs.getString(_kEmail),
      userName: prefs.getString(_kName),
      lastSyncAt: prefs.getString(_kLastSyncAt),
      autoSyncEnabled: prefs.getBool(_kAutoSync) ?? true,
      initialMerged: prefs.getBool(_kInitialMerged) ?? false,
    );
  }

  static Future<void> setAutoSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoSync, enabled);
  }

  static Future<void> disconnect() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kEmail);
    await prefs.remove(_kName);
    await prefs.remove(_kLastSyncAt);
    await prefs.setBool(_kInitialMerged, false);
  }

  static Future<void> _saveAuthSession({
    required String serverUrl,
    required String token,
    required String email,
    required String name,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrl, normalizeServerUrl(serverUrl));
    await prefs.setString(_kToken, token);
    await prefs.setString(_kEmail, email);
    await prefs.setString(_kName, name);
  }

  /// Sambungkan HP menggunakan Kode Sambung 8 karakter dari halaman Pengaturan Website.
  static Future<void> connectWithPairingCode({
    required String serverUrl,
    required String code,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final res = await http
        .post(
          Uri.parse('$base/api/sync/exchange-code'),
          headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
          body: jsonEncode({'code': code.trim()}),
        )
        .timeout(const Duration(seconds: 15));

    final body = _decodeJson(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300 || body['success'] != true) {
      throw Exception(body['message'] ?? 'Gagal menukar kode sambung (${res.statusCode}).');
    }

    final data = body['data'] as Map<String, dynamic>;
    final user = (data['user'] as Map<String, dynamic>?) ?? {};
    await _saveAuthSession(
      serverUrl: base,
      token: data['token'] as String,
      email: (user['email'] as String?) ?? '',
      name: (user['name'] as String?) ?? 'Pengguna',
    );
  }

  /// Alternatif sambung menggunakan Email & Password Website.
  static Future<void> connectWithEmailPassword({
    required String serverUrl,
    required String email,
    required String password,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final res = await http
        .post(
          Uri.parse('$base/api/sync/login'),
          headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 15));

    final body = _decodeJson(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300 || body['success'] != true) {
      throw Exception(body['message'] ?? 'Login gagal (${res.statusCode}).');
    }

    final data = body['data'] as Map<String, dynamic>;
    final user = (data['user'] as Map<String, dynamic>?) ?? {};
    await _saveAuthSession(
      serverUrl: base,
      token: data['token'] as String,
      email: (user['email'] as String?) ?? email.trim(),
      name: (user['name'] as String?) ?? 'Pengguna',
    );
  }

  /// Ambil ringkasan data Website untuk Wizard Penggabungan Awal.
  static Future<ServerSyncOverview> fetchServerOverview() async {
    final cfg = await getConfig();
    if (!cfg.isConnected) {
      throw Exception('Belum terhubung ke Website AturDana.');
    }

    final res = await http
        .get(
          Uri.parse('${cfg.serverUrl}/api/sync/overview'),
          headers: {
            'Authorization': 'Bearer ${cfg.token}',
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 15));

    final body = _decodeJson(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300 || body['success'] != true) {
      throw Exception(body['message'] ?? 'Gagal memuat ringkasan Website (${res.statusCode}).');
    }

    final data = body['data'] as Map<String, dynamic>;
    final accs = ((data['accounts'] as List?) ?? [])
        .map((e) => ServerAccountBrief.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return ServerSyncOverview(
      serverTime: (data['server_time'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
      userEmail: (data['user_email'] as String?) ?? cfg.userEmail ?? '',
      totalBalance: (data['total_balance'] as num?)?.round() ?? 0,
      transactionCount: (data['transaction_count'] as num?)?.toInt() ?? 0,
      firstTxDate: data['first_tx_date'] as String?,
      lastTxDate: data['last_tx_date'] as String?,
      accounts: accs,
    );
  }

  /// Hitung jumlah baris lokal yang belum terkirim ke Website (`is_dirty = 1`).
  static Future<int> getPendingDirtyCount() async {
    final db = await DatabaseHelper.instance.database;
    int total = 0;
    for (final tbl in ['accounts', 'categories', 'transactions', 'targets', 'recurring_items']) {
      final r = await db.rawQuery('SELECT COUNT(*) AS c FROM $tbl WHERE is_dirty = 1');
      total += (r.first['c'] as num?)?.toInt() ?? 0;
    }
    return total;
  }

  /// Pencocokan otomatis nama dompet HP -> ID dompet Website untuk Wizard Merge Awal.
  static Map<String, dynamic> suggestWalletMapping({
    required List<Map<String, dynamic>> localAccounts,
    required List<ServerAccountBrief> serverAccounts,
  }) {
    final map = <String, dynamic>{};
    for (final local in localAccounts) {
      final uuid = local['sync_uuid'] as String;
      final localName = ((local['name'] as String?) ?? '').trim().toLowerCase();
      ServerAccountBrief? best;
      for (final s in serverAccounts) {
        final sName = s.name.trim().toLowerCase();
        if (sName == localName ||
            (localName.length >= 3 && sName.contains(localName)) ||
            (sName.length >= 3 && localName.contains(sName))) {
          best = s;
          break;
        }
      }
      map[uuid] = best != null ? best.id : 'CREATE_NEW';
    }
    return map;
  }

  /// Jalankan Penggabungan Awal (Initial Merge):
  /// 1. Backup JSON lokal otomatis
  /// 2. Push transaksi baru HP + pemetaan dompet ke Website (anti double-counting)
  /// 3. Pull seluruh riwayat lama Website ke SQLite HP & selaraskan saldo akhir.
  static Future<SyncRunResult> runInitialMerge({
    required Map<String, dynamic> walletMapping,
    required List<ServerAccountBrief> serverAccounts,
  }) async {
    if (_isSyncing) {
      throw Exception('Sinkronisasi sedang berlangsung, tunggu sebentar.');
    }
    _isSyncing = true;
    try {
      final cfg = await getConfig();
      if (!cfg.isConnected) throw Exception('Belum terhubung ke Website.');

      // 1. Backup lokal otomatis sebelum merge
      final backupFile = await FinanceService.instance.exportBackupToFile();

      // 2. Kumpulkan seluruh data lokal untuk push awal
      final db = await DatabaseHelper.instance.database;
      final pushPayload = await _buildPushPayload(db, onlyDirty: false);
      pushPayload['is_initial_merge'] = true;
      pushPayload['wallet_mapping'] = walletMapping;

      final pushRes = await http
          .post(
            Uri.parse('${cfg.serverUrl}/api/sync/push'),
            headers: {
              'Authorization': 'Bearer ${cfg.token}',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(pushPayload),
          )
          .timeout(const Duration(seconds: 30));

      final pushBody = _decodeJson(pushRes.body);
      if (pushRes.statusCode < 200 || pushRes.statusCode >= 300 || pushBody['success'] != true) {
        throw Exception(pushBody['message'] ?? 'Gagal mengirim data HP ke Website.');
      }
      final pushStats = ((pushBody['data'] as Map?)?['stats'] as Map?) ?? {};
      final pushedTxs = (pushStats['transactions_inserted'] as num?)?.toInt() ?? 0;

      // 3. Re-map sync_uuid dompet lokal yang dipetakan ke dompet Website agar tidak ganda di HP
      final serverAccById = {for (final a in serverAccounts) a.id: a};
      await db.transaction((txn) async {
        for (final entry in walletMapping.entries) {
          final localUuid = entry.key;
          final targetVal = entry.value;
          if (targetVal is int && serverAccById.containsKey(targetVal)) {
            final serverUuid = serverAccById[targetVal]!.syncUuid;
            if (serverUuid != localUuid) {
              // Hapus duplikat jika serverUuid sudah ada, atau ubah sync_uuid dompet lokal ke serverUuid
              final dup = await txn.query(
                'accounts',
                where: 'sync_uuid = ?',
                whereArgs: [serverUuid],
                limit: 1,
              );
              if (dup.isEmpty) {
                await txn.update(
                  'accounts',
                  {'sync_uuid': serverUuid, 'is_dirty': 0},
                  where: 'sync_uuid = ?',
                  whereArgs: [localUuid],
                );
              }
            }
          }
        }
      });

      // 4. Pull penuh dari Website & terapkan ke SQLite HP
      final pullData = await _pullFromServer(cfg, since: null);
      final pullResult = await applyPullToLocalDb(db, pullData);

      final prefs = await SharedPreferences.getInstance();
      final syncedAt = (pullData['server_time'] as String?) ?? DateTime.now().toUtc().toIso8601String();
      await prefs.setString(_kLastSyncAt, syncedAt);
      await prefs.setBool(_kInitialMerged, true);

      return SyncRunResult(
        pushedTransactions: pushedTxs,
        pulledTransactions: pullResult.transactionsCount,
        syncedAccounts: pullResult.accountsCount,
        backupPath: backupFile.path,
        syncedAt: syncedAt,
      );
    } finally {
      _isSyncing = false;
    }
  }

  /// Sinkronisasi 2 Arah Harian (Push dirty lokal -> Pull perubahan terbaru Website).
  static Future<SyncRunResult?> syncNow({bool silent = false}) async {
    if (_isSyncing) return null;
    final cfg = await getConfig();
    if (!cfg.isConnected || !cfg.initialMerged) {
      if (silent) return null;
      throw Exception('Selesaikan Wizard Penggabungan Awal terlebih dahulu.');
    }

    _isSyncing = true;
    try {
      final db = await DatabaseHelper.instance.database;

      // 1. Push perubahan lokal (is_dirty = 1)
      final pushPayload = await _buildPushPayload(db, onlyDirty: true);
      final hasDirty = (pushPayload['accounts'] as List).isNotEmpty ||
          (pushPayload['categories'] as List).isNotEmpty ||
          (pushPayload['transactions'] as List).isNotEmpty ||
          (pushPayload['targets'] as List).isNotEmpty ||
          (pushPayload['recurring_items'] as List).isNotEmpty;

      int pushedTxs = 0;
      if (hasDirty) {
        pushPayload['is_initial_merge'] = false;
        final pushRes = await http
            .post(
              Uri.parse('${cfg.serverUrl}/api/sync/push'),
              headers: {
                'Authorization': 'Bearer ${cfg.token}',
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode(pushPayload),
            )
            .timeout(const Duration(seconds: 25));

        final pushBody = _decodeJson(pushRes.body);
        if (pushRes.statusCode < 200 || pushRes.statusCode >= 300 || pushBody['success'] != true) {
          throw Exception(pushBody['message'] ?? 'Gagal push perubahan ke Website.');
        }
        final pushStats = ((pushBody['data'] as Map?)?['stats'] as Map?) ?? {};
        pushedTxs = ((pushStats['transactions_inserted'] as num?)?.toInt() ?? 0) +
            ((pushStats['transactions_updated'] as num?)?.toInt() ?? 0);

        // Tandai data yang sudah dikirim sebagai bersih (is_dirty = 0)
        await db.transaction((txn) async {
          for (final tbl in ['accounts', 'categories', 'transactions', 'targets', 'recurring_items']) {
            await txn.update(tbl, {'is_dirty': 0}, where: 'is_dirty = 1');
          }
        });
      }

      // 2. Pull perubahan terbaru dari Website
      final pullData = await _pullFromServer(cfg, since: cfg.lastSyncAt);
      final pullResult = await applyPullToLocalDb(db, pullData);

      final prefs = await SharedPreferences.getInstance();
      final syncedAt = (pullData['server_time'] as String?) ?? DateTime.now().toUtc().toIso8601String();
      await prefs.setString(_kLastSyncAt, syncedAt);

      return SyncRunResult(
        pushedTransactions: pushedTxs,
        pulledTransactions: pullResult.transactionsCount,
        syncedAccounts: pullResult.accountsCount,
        syncedAt: syncedAt,
      );
    } catch (e) {
      if (silent) return null;
      rethrow;
    } finally {
      _isSyncing = false;
    }
  }

  static Future<Map<String, dynamic>> _buildPushPayload(
    Database db, {
    required bool onlyDirty,
  }) async {
    final whereClause = onlyDirty ? 'is_dirty = 1' : null;

    final accounts = await db.query('accounts', where: whereClause);
    final categories = await db.query('categories', where: whereClause);
    final targets = await db.query('targets', where: whereClause);

    final txSql = '''
      SELECT t.*,
             a.sync_uuid AS account_sync_uuid,
             ta.sync_uuid AS to_account_sync_uuid,
             c.sync_uuid AS category_sync_uuid
      FROM transactions t
      LEFT JOIN accounts a ON a.id = t.account_id
      LEFT JOIN accounts ta ON ta.id = t.to_account_id
      LEFT JOIN categories c ON c.id = t.category_id
      ${onlyDirty ? 'WHERE t.is_dirty = 1' : ''}
      ORDER BY t.date ASC, t.id ASC
    ''';
    final transactions = await db.rawQuery(txSql);

    final recSql = '''
      SELECT r.*,
             a.sync_uuid AS account_sync_uuid,
             c.sync_uuid AS category_sync_uuid
      FROM recurring_items r
      LEFT JOIN accounts a ON a.id = r.account_id
      LEFT JOIN categories c ON c.id = r.category_id
      ${onlyDirty ? 'WHERE r.is_dirty = 1' : ''}
    ''';
    final recurring = await db.rawQuery(recSql);

    return {
      'accounts': accounts,
      'categories': categories,
      'transactions': transactions,
      'targets': targets,
      'recurring_items': recurring,
    };
  }

  static Future<Map<String, dynamic>> _pullFromServer(
    SyncConfig cfg, {
    String? since,
  }) async {
    final query = (since != null && since.isNotEmpty)
        ? '?since=${Uri.encodeQueryComponent(since)}'
        : '';
    final res = await http
        .get(
          Uri.parse('${cfg.serverUrl}/api/sync/pull$query'),
          headers: {
            'Authorization': 'Bearer ${cfg.token}',
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 30));

    final body = _decodeJson(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300 || body['success'] != true) {
      throw Exception(body['message'] ?? 'Gagal menarik data dari Website (${res.statusCode}).');
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  }

  static Future<({int accountsCount, int transactionsCount})> applyPullToLocalDb(
    Database db,
    Map<String, dynamic> data,
  ) async {
    final serverCats = (data['categories'] as List?) ?? [];
    final serverAccs = (data['accounts'] as List?) ?? [];
    final serverTxs = (data['transactions'] as List?) ?? [];
    final serverTargets = (data['targets'] as List?) ?? [];
    final serverDebts = (data['debts'] as List?) ?? [];
    final serverReceivables = (data['receivables'] as List?) ?? [];
    final serverRecurring = (data['recurring_items'] as List?) ?? [];

    await db.transaction((txn) async {
      // 1. Upsert categories
      final catUuidToLocalId = <String, int>{};
      final existingCats = await txn.query('categories');
      for (final c in existingCats) {
        catUuidToLocalId[c['sync_uuid'] as String] = (c['id'] as num).toInt();
      }

      for (final raw in serverCats) {
        final c = Map<String, dynamic>.from(raw as Map);
        final uuid = c['sync_uuid'] as String?;
        if (uuid == null || uuid.isEmpty) continue;
        final name = (c['name'] as String?) ?? 'Kategori';
        final type = (c['type'] as String?) == 'income' ? 'income' : 'expense';
        final upd = (c['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String();
        final del = c['deleted_at'] as String?;

        if (catUuidToLocalId.containsKey(uuid)) {
          await txn.update(
            'categories',
            {'name': name, 'type': type, 'updated_at': upd, 'deleted_at': del, 'is_dirty': 0},
            where: 'sync_uuid = ?',
            whereArgs: [uuid],
          );
        } else {
          // Cocokkan kategori bawaan lokal berdasarkan (nama, type) agar tidak duplikat
          final matched = await txn.query(
            'categories',
            where: 'LOWER(name) = LOWER(?) AND type = ?',
            whereArgs: [name, type],
            limit: 1,
          );
          if (matched.isNotEmpty) {
            final localId = (matched.first['id'] as num).toInt();
            await txn.update(
              'categories',
              {'sync_uuid': uuid, 'updated_at': upd, 'deleted_at': del, 'is_dirty': 0},
              where: 'id = ?',
              whereArgs: [localId],
            );
            catUuidToLocalId[uuid] = localId;
          } else {
            final newId = await txn.insert('categories', {
              'sync_uuid': uuid,
              'name': name,
              'type': type,
              'icon': 'category',
              'color': type == 'income' ? '#10B981' : '#F97316',
              'updated_at': upd,
              'deleted_at': del,
              'is_dirty': 0,
            });
            catUuidToLocalId[uuid] = newId;
          }
        }
      }

      // 2. Upsert accounts (dengan saldo resmi gabungan dari Website!)
      final accUuidToLocalId = <String, int>{};
      final existingAccs = await txn.query('accounts');
      for (final a in existingAccs) {
        accUuidToLocalId[a['sync_uuid'] as String] = (a['id'] as num).toInt();
      }

      for (final raw in serverAccs) {
        final a = Map<String, dynamic>.from(raw as Map);
        final uuid = a['sync_uuid'] as String?;
        if (uuid == null || uuid.isEmpty) continue;
        final balance = (a['balance'] as num?)?.round() ?? 0;
        final row = {
          'name': (a['name'] as String?) ?? 'Dompet',
          'type': (a['type'] as String?) ?? 'bank',
          'wallet_role': (a['wallet_role'] as String?) ?? 'operational',
          'book_type': (a['book_type'] as String?) ?? 'personal',
          'balance': balance,
          'held_balance': (a['held_balance'] as num?)?.round() ?? 0,
          'exclude_from_total': (a['exclude_from_total'] as num?)?.toInt() ?? 0,
          'is_active': a['deleted_at'] == null ? 1 : 0,
          'updated_at': (a['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
          'deleted_at': a['deleted_at'] as String?,
          'is_dirty': 0,
        };

        if (accUuidToLocalId.containsKey(uuid)) {
          await txn.update('accounts', row, where: 'sync_uuid = ?', whereArgs: [uuid]);
        } else {
          final newId = await txn.insert('accounts', {
            'sync_uuid': uuid,
            'initial_balance': balance,
            ...row,
          });
          accUuidToLocalId[uuid] = newId;
        }
      }

      // 3. Upsert transactions
      for (final raw in serverTxs) {
        final t = Map<String, dynamic>.from(raw as Map);
        final uuid = t['sync_uuid'] as String?;
        final accUuid = t['account_sync_uuid'] as String?;
        if (uuid == null || accUuid == null) continue;
        final localAccId = accUuidToLocalId[accUuid];
        if (localAccId == null) continue;

        final toAccUuid = t['to_account_sync_uuid'] as String?;
        final catUuid = t['category_sync_uuid'] as String?;
        final row = {
          'account_id': localAccId,
          'to_account_id': toAccUuid != null ? accUuidToLocalId[toAccUuid] : null,
          'category_id': catUuid != null ? catUuidToLocalId[catUuid] : null,
          'type': (t['type'] as String?) ?? 'expense',
          'amount': (t['amount'] as num?)?.round() ?? 0,
          'admin_fee': (t['admin_fee'] as num?)?.round() ?? 0,
          'date': (t['date'] as String?) ?? DateTime.now().toIso8601String().substring(0, 10),
          'description': (t['description'] as String?) ?? '',
          'book_type': (t['book_type'] as String?) ?? 'personal',
          'updated_at': (t['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
          'deleted_at': t['deleted_at'] as String?,
          'is_dirty': 0,
        };

        final ex = await txn.query('transactions', where: 'sync_uuid = ?', whereArgs: [uuid], limit: 1);
        if (ex.isNotEmpty) {
          await txn.update('transactions', row, where: 'sync_uuid = ?', whereArgs: [uuid]);
        } else {
          await txn.insert('transactions', {'sync_uuid': uuid, ...row});
        }
      }

      // 4. Upsert targets
      for (final raw in serverTargets) {
        final tg = Map<String, dynamic>.from(raw as Map);
        final uuid = tg['sync_uuid'] as String?;
        if (uuid == null) continue;
        final row = {
          'name': (tg['name'] as String?) ?? 'Target',
          'kind': (tg['kind'] as String?) ?? 'saving',
          'target_amount': (tg['target_amount'] as num?)?.round() ?? 0,
          'current_amount': (tg['current_amount'] as num?)?.round() ?? 0,
          'deadline': tg['deadline'] as String?,
          'status': (tg['status'] as String?) ?? 'active',
          'updated_at': (tg['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
          'deleted_at': tg['deleted_at'] as String?,
          'is_dirty': 0,
        };
        final ex = await txn.query('targets', where: 'sync_uuid = ?', whereArgs: [uuid], limit: 1);
        if (ex.isNotEmpty) {
          await txn.update('targets', row, where: 'sync_uuid = ?', whereArgs: [uuid]);
        } else {
          await txn.insert('targets', {'sync_uuid': uuid, ...row});
        }
      }

      // 5. Upsert debts & receivables (mapping remaining_amount -> paid_amount, description -> notes)
      for (final raw in serverDebts) {
        final d = Map<String, dynamic>.from(raw as Map);
        final uuid = d['sync_uuid'] as String?;
        if (uuid == null) continue;
        final totalAmt = (d['total_amount'] as num?)?.round() ?? 0;
        final remAmt = (d['remaining_amount'] as num?)?.round() ?? totalAmt;
        final paidAmt = (totalAmt - remAmt).clamp(0, totalAmt);
        final rawStatus = (d['status'] as String?) ?? 'unpaid';
        final row = {
          'person_name': (d['person_name'] as String?) ?? 'Tanpa Nama',
          'notes': (d['description'] as String?) ?? '',
          'total_amount': totalAmt,
          'paid_amount': paidAmt,
          'due_date': d['due_date'] as String?,
          'status': rawStatus == 'paid' ? 'paid' : 'open',
          'updated_at': (d['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
          'deleted_at': d['deleted_at'] as String?,
          'is_dirty': 0,
        };
        final ex = await txn.query('debts', where: 'sync_uuid = ?', whereArgs: [uuid], limit: 1);
        if (ex.isNotEmpty) {
          await txn.update('debts', row, where: 'sync_uuid = ?', whereArgs: [uuid]);
        } else {
          await txn.insert('debts', {'sync_uuid': uuid, ...row});
        }
      }

      for (final raw in serverReceivables) {
        final r = Map<String, dynamic>.from(raw as Map);
        final uuid = r['sync_uuid'] as String?;
        if (uuid == null) continue;
        final totalAmt = (r['total_amount'] as num?)?.round() ?? 0;
        final remAmt = (r['remaining_amount'] as num?)?.round() ?? totalAmt;
        final paidAmt = (totalAmt - remAmt).clamp(0, totalAmt);
        final rawStatus = (r['status'] as String?) ?? 'unpaid';
        final row = {
          'person_name': (r['person_name'] as String?) ?? 'Tanpa Nama',
          'notes': (r['description'] as String?) ?? '',
          'total_amount': totalAmt,
          'paid_amount': paidAmt,
          'due_date': r['due_date'] as String?,
          'status': rawStatus == 'paid' ? 'paid' : 'open',
          'updated_at': (r['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
          'deleted_at': r['deleted_at'] as String?,
          'is_dirty': 0,
        };
        final ex = await txn.query('receivables', where: 'sync_uuid = ?', whereArgs: [uuid], limit: 1);
        if (ex.isNotEmpty) {
          await txn.update('receivables', row, where: 'sync_uuid = ?', whereArgs: [uuid]);
        } else {
          await txn.insert('receivables', {'sync_uuid': uuid, ...row});
        }
      }

      // 6. Upsert recurring_items
      for (final raw in serverRecurring) {
        final r = Map<String, dynamic>.from(raw as Map);
        final uuid = r['sync_uuid'] as String?;
        final accUuid = r['account_sync_uuid'] as String?;
        if (uuid == null || accUuid == null) continue;
        final localAccId = accUuidToLocalId[accUuid];
        if (localAccId == null) continue;
        final catUuid = r['category_sync_uuid'] as String?;
        final row = {
          'title': (r['title'] as String?) ?? 'Jadwal Rutin',
          'type': (r['type'] as String?) ?? 'expense',
          'amount': (r['amount'] as num?)?.round() ?? 0,
          'account_id': localAccId,
          'category_id': catUuid != null ? catUuidToLocalId[catUuid] : null,
          'book_type': (r['book_type'] as String?) ?? 'personal',
          'day_of_month': (r['day_of_month'] as num?)?.toInt() ?? 1,
          'last_executed_ym': r['last_executed_ym'] as String?,
          'is_active': (r['is_active'] as num?)?.toInt() ?? 1,
          'updated_at': (r['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
          'deleted_at': r['deleted_at'] as String?,
          'is_dirty': 0,
        };
        final ex = await txn.query('recurring_items', where: 'sync_uuid = ?', whereArgs: [uuid], limit: 1);
        if (ex.isNotEmpty) {
          await txn.update('recurring_items', row, where: 'sync_uuid = ?', whereArgs: [uuid]);
        } else {
          await txn.insert('recurring_items', {'sync_uuid': uuid, ...row});
        }
      }
    });

    return (accountsCount: serverAccs.length, transactionsCount: serverTxs.length);
  }

  static Map<String, dynamic> _decodeJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {'success': false, 'message': 'Respon server tidak valid.'};
  }
}
