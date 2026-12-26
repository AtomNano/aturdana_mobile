import '../db/database_helper.dart';

class DbAccountHelper {
  static Future<void> saveAccountNumber(int accountId, String accountNumber) async {
    final clean = accountNumber.replaceAll(RegExp(r'\s+'), '').trim();
    if (clean.isEmpty) return;
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'accounts',
      {'account_number': clean, 'updated_at': now, 'is_dirty': 1},
      where: 'id = ?',
      whereArgs: [accountId],
    );
  }
}
