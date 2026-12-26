import 'package:uuid/uuid.dart';
import '../db/database_helper.dart';
import '../models/models.dart';
import 'statement_parser_service.dart';

class SmartRuleService {
  SmartRuleService._();
  static final SmartRuleService instance = SmartRuleService._();
  static const _uuid = Uuid();

  Future<List<SmartRuleModel>> getRules({bool activeOnly = false}) async {
    final db = await DatabaseHelper.instance.database;
    final where = activeOnly
        ? 'r.deleted_at IS NULL AND r.is_active = 1'
        : 'r.deleted_at IS NULL';
    final rows = await db.rawQuery('''
      SELECT r.*,
             a.name AS account_name,
             c.name AS category_name
      FROM smart_rules r
      LEFT JOIN accounts a ON a.id = r.account_id
      LEFT JOIN categories c ON c.id = r.category_id
      WHERE $where
      ORDER BY r.priority ASC, r.id DESC
    ''');
    return rows.map(SmartRuleModel.fromMap).toList();
  }

  Future<int> saveRule({
    int? id,
    required String keyword,
    int? accountId,
    String direction = 'any',
    int? categoryId,
    String? bookType,
    int priority = 10,
    bool isActive = true,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final cleanKw = keyword.trim();
    if (cleanKw.isEmpty) {
      throw ArgumentError('Kata kunci aturan tidak boleh kosong.');
    }

    if (id != null) {
      await db.update(
        'smart_rules',
        {
          'keyword': cleanKw,
          'account_id': accountId,
          'direction': direction,
          'category_id': categoryId,
          'book_type': (bookType == null || bookType.isEmpty) ? null : bookType,
          'priority': priority,
          'is_active': isActive ? 1 : 0,
          'updated_at': now,
          'is_dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    }

    return db.insert('smart_rules', {
      'sync_uuid': _uuid.v4(),
      'keyword': cleanKw,
      'account_id': accountId,
      'direction': direction,
      'category_id': categoryId,
      'book_type': (bookType == null || bookType.isEmpty) ? null : bookType,
      'priority': priority,
      'is_active': isActive ? 1 : 0,
      'updated_at': now,
      'is_dirty': 1,
    });
  }

  Future<void> toggleRule(int id, bool active) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'smart_rules',
      {'is_active': active ? 1 : 0, 'updated_at': now, 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteRule(int id) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'smart_rules',
      {'deleted_at': now, 'updated_at': now, 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Cari aturan pintar terbaik yang cocok untuk sebuah deskripsi transaksi.
  static SmartRuleModel? matchRule({
    required List<SmartRuleModel> rules,
    required String description,
    required String direction, // expense | income
    int? accountId,
  }) {
    final descLow = description.toLowerCase();
    // Urutkan: aturan spesifik dompet diutamakan, lalu priority terkecil
    final sorted = List<SmartRuleModel>.from(rules.where((r) => r.isActive))
      ..sort((a, b) {
        final aSpec = (a.accountId != null && a.accountId == accountId) ? 0 : 1;
        final bSpec = (b.accountId != null && b.accountId == accountId) ? 0 : 1;
        if (aSpec != bSpec) return aSpec.compareTo(bSpec);
        return a.priority.compareTo(b.priority);
      });

    for (final rule in sorted) {
      if (rule.accountId != null && rule.accountId != accountId) continue;
      if (rule.direction != 'any' && rule.direction != direction) continue;
      final kw = rule.keyword.trim().toLowerCase();
      if (kw.isEmpty) continue;
      if (descLow.contains(kw)) {
        return rule;
      }
    }
    return null;
  }

  /// Terapkan daftar Smart Rules pada hasil parsing e-Statement.
  static int applyRulesToRows({
    required List<StatementMutationRow> rows,
    required List<SmartRuleModel> rules,
    int? accountId,
  }) {
    int matched = 0;
    for (final row in rows) {
      final rule = matchRule(
        rules: rules,
        description: row.description,
        direction: row.type,
        accountId: accountId,
      );
      if (rule != null) {
        if (rule.categoryId != null) row.categoryId = rule.categoryId;
        if (rule.bookType != null && rule.bookType!.isNotEmpty) {
          row.bookType = rule.bookType;
        }
        row.matchedRuleKeyword = rule.keyword;
        matched++;
      }
    }
    return matched;
  }

  /// Ekstrak kata kunci merchant yang bersih dari deskripsi mutasi bank
  /// (mis. "Pembayaran QRIS SPBU PD KINANTAN 1" -> "SPBU PD KINANTAN").
  static String suggestKeywordFromDescription(String description) {
    var s = description.trim();
    s = s.replaceAll(
      RegExp(
        r'^(?:Pembayaran\s+QRIS|PMN\s+QR|Transfer\s+(?:BI-Fast\s+)?(?:ke|dari)|TRF\s+(?:TO|FRM)|Dana\s+Masuk\s+dari)\s+',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(RegExp(r'\b\d{6,}\b'), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    final words = s.split(' ').where((w) => w.length >= 2).take(3).toList();
    return words.isEmpty ? description.trim() : words.join(' ');
  }
}
