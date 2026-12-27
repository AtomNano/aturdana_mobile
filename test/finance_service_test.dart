import 'package:atur_dana_mobile/data/db/database_helper.dart';
import 'package:atur_dana_mobile/data/models/models.dart';
import 'package:atur_dana_mobile/data/services/app_updater_service.dart';
import 'package:atur_dana_mobile/data/services/finance_service.dart';
import 'package:atur_dana_mobile/data/services/receipt_scanner_service.dart';
import 'package:atur_dana_mobile/data/services/reconcile_log_service.dart';
import 'package:atur_dana_mobile/data/services/statement_parser_service.dart';
import 'package:atur_dana_mobile/data/services/sync_service.dart';
import 'package:atur_dana_mobile/utils/rupiah_formatter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('AppUpdaterService version comparison', () {
    test('deteksi versi & build number lebih baru secara akurat', () {
      expect(AppUpdaterService.isNewerVersion('1.2.0', '1.1.0'), isTrue);
      expect(AppUpdaterService.isNewerVersion('v1.1.1', '1.1.0'), isTrue);
      expect(AppUpdaterService.isNewerVersion('1.1.0', '1.1.0'), isFalse);
      expect(AppUpdaterService.isNewerVersion('1.0.9', '1.1.0'), isFalse);
      expect(
        AppUpdaterService.isNewerVersion('1.1.0', '1.1.0', latestBuild: 3, currentBuild: 2),
        isTrue,
      );
    });
  });

  group('RupiahFormatter', () {
    test('format angka & konfirmasi skala sesuai standar AturDana', () {
      expect(RupiahFormatter.format(100000), 'Rp 100.000');
      expect(RupiahFormatter.format(1500000), 'Rp 1.500.000');
      expect(RupiahFormatter.formatWithScale(100000), 'Rp 100.000 (100 Ribu)');
      expect(RupiahFormatter.formatWithScale(1500000), 'Rp 1.500.000 (1,5 Juta)');
      expect(RupiahFormatter.parseInt('Rp 1.500.000'), 1500000);
    });
  });

  group('ReceiptScannerService parser', () {
    test('ekstrak total, tanggal, dan nama merchant dari struk Indonesia', () {
      const sampleReceipt = '''
INDOMARET SUDIRMAN PADANG
JL. JEND SUDIRMAN NO 12
20/12/2026 14:32
AQUA 600ML        4.500
ROTI TAWAR       18.500
KOPI KALENG      12.000
TOTAL BAYAR   Rp 35.000
TUNAI            50.000
KEMBALI          15.000
''';
      final res = ReceiptScannerService.parseReceiptText(sampleReceipt);
      expect(res.amount, 35000);
      expect(res.date, DateTime(2026, 12, 20));
      expect(res.description, 'INDOMARET SUDIRMAN PADANG');
    });
  });

  group('SyncService helpers', () {
    test('normalisasi URL server & pencocokan otomatis pemetaan dompet', () {
      expect(
        SyncService.normalizeServerUrl('aturdana.lutechpadang.my.id/api/'),
        'https://aturdana.lutechpadang.my.id',
      );
      final map = SyncService.suggestWalletMapping(
        localAccounts: [
          {'sync_uuid': 'u1', 'name': 'BCA'},
          {'sync_uuid': 'u2', 'name': 'Dompet Baru Khusus HP'},
        ],
        serverAccounts: const [
          ServerAccountBrief(
            id: 7,
            syncUuid: 'srv-bca',
            name: 'Bank BCA Utama',
            type: 'bank',
            walletRole: 'operational',
            bookType: 'personal',
            balance: 1000000,
          ),
        ],
      );
      expect(map['u1'], 7);
      expect(map['u2'], 'CREATE_NEW');
    });

    test('applyPullToLocalDb upsert 7 tabel tanpa mismatch kolom SQLite', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await DatabaseHelper.createSchema(db);
            await DatabaseHelper.seedDefaultCategories(db);
          },
        ),
      );
      final res = await SyncService.applyPullToLocalDb(db, {
        'categories': [
          {
            'sync_uuid': 'cat-1',
            'name': 'Kategori Server Baru',
            'type': 'income',
            'updated_at': '2026-12-26T04:50:59.000Z',
            'deleted_at': null,
          },
        ],
        'accounts': [
          {
            'sync_uuid': 'acc-1',
            'name': 'BRI',
            'type': 'bank',
            'wallet_role': 'operational',
            'book_type': 'personal',
            'balance': 500000,
            'held_balance': 0,
            'exclude_from_total': 0,
            'updated_at': '2026-12-26T04:50:59.000Z',
            'deleted_at': null,
          },
        ],
        'transactions': [
          {
            'sync_uuid': 'tx-1',
            'account_sync_uuid': 'acc-1',
            'category_sync_uuid': 'cat-1',
            'type': 'income',
            'amount': 150000,
            'admin_fee': 0,
            'date': '2026-12-26',
            'description': 'Omset Web',
            'book_type': 'personal',
            'is_opname': 0,
            'updated_at': '2026-12-26T04:50:59.000Z',
            'deleted_at': null,
          },
        ],
        'targets': [
          {
            'sync_uuid': 'tg-1',
            'name': 'Dana Darurat',
            'kind': 'emergency',
            'target_amount': 10000000,
            'current_amount': 2000000,
            'deadline': '2027-06-01',
            'status': 'active',
            'updated_at': '2026-12-26T04:50:59.000Z',
            'deleted_at': null,
          },
        ],
        'debts': [
          {
            'sync_uuid': 'd-1',
            'person_name': 'Budi',
            'description': 'Pinjaman',
            'total_amount': 500000,
            'remaining_amount': 200000,
            'due_date': '2027-01-15',
            'status': 'partial',
            'updated_at': '2026-12-26T04:50:59.000Z',
            'deleted_at': null,
          },
        ],
        'receivables': [
          {
            'sync_uuid': 'r-1',
            'person_name': 'Andi',
            'description': 'Tagihan',
            'total_amount': 300000,
            'remaining_amount': 0,
            'due_date': '2027-01-10',
            'status': 'paid',
            'updated_at': '2026-12-26T04:50:59.000Z',
            'deleted_at': null,
          },
        ],
        'recurring_items': [
          {
            'sync_uuid': 'rec-1',
            'title': 'WiFi Rumah',
            'type': 'expense',
            'book_type': 'personal',
            'amount': 300000,
            'account_sync_uuid': 'acc-1',
            'category_sync_uuid': 'cat-1',
            'day_of_month': 20,
            'last_executed_ym': '2026-12',
            'is_active': 1,
            'updated_at': '2026-12-26T04:50:59.000Z',
            'deleted_at': null,
          },
        ],
      });
      expect(res.accountsCount, 1);
      expect(res.transactionsCount, 1);
      final debts = await db.query('debts', where: 'sync_uuid = ?', whereArgs: ['d-1']);
      expect(debts.first['paid_amount'], 300000);
      await db.close();
    });
  });

  group('StatementParserService (PDF BRImo & CSV)', () {
    test('parse teks e-Statement BRImo multi-baris, Admin Fee, Salary, dan Saldo Akhir', () {
      const sampleBri = '''
No. Rekening : 066901056408505
Periode Transaksi : 01/12/26 - 26/12/26
Created By BRIMO
Tanggal Transaksi Uraian Transaksi Teller Debet Kredit Saldo
01/12/26 07:52:42 Pembayaran QRIS KANTIN BERKAH 8888105 7,000.00 0.00 1,469,717.00
02/12/26 13:08:09 Transfer BI-Fast ke Bank Lain - 102238053613 -
Muhammad Luthfi Naldi
8888579 250,000.00 0.00 1,123,717.00
20/12/26 23:59:59 Admin Fee 6,000.00 0.00 106,126.00
23/12/26 06:00:38 SALARY DESEMBER 2026 BRI REPO 3 CMSPYRL 0.00 4,320,000.00 4,355,126.00
Saldo Awal Total Transaksi Debet Total Transaksi Kredit Saldo Akhir
1,476,717.00 5,388,634.00 5,670,543.00 1,758,626.00
''';
      final parsed = StatementParserService.parseStatementText(sampleBri);
      expect(parsed.bankLabel, 'BRI / BRImo');
      expect(parsed.accountNumber, '066901056408505');
      expect(parsed.closingBalance, 1758626);
      expect(parsed.rows.length, 4);
      expect(parsed.rows[0].amount, 7000);
      expect(parsed.rows[0].type, 'expense');
      expect(parsed.rows[1].amount, 250000);
      expect(parsed.rows[2].description, 'Admin Fee');
      expect(parsed.rows[2].amount, 6000);
      expect(parsed.rows[3].type, 'income');
      expect(parsed.rows[3].amount, 4320000);
    });

    test('auto-categorizer bawaan BRImo & penandaan QRIS anonim tanpa tebak ngawur', () {
      const sampleBri = '''
01/12/26 07:52:42 Pembayaran QRIS KANTIN BERKAH 8888105 7,000.00 0.00 1,469,717.00
01/12/26 18:02:06 QRISRNS262857365517#9360000210124368106 8888168 20,000.00 0.00 1,449,717.00
15/12/26 19:04:02 Pembayaran QRIS SPBU PD KINANTAN 1 8888077 75,000.00 0.00 280,826.00
02/12/26 21:41:47 Pembayaran QRIS APOTEK ANDALAS MEDICA 8888357 340,000.00 0.00 1,037,825.00
23/12/26 06:00:38 SALARY DESEMBER 2026 BRI REPO 3 CMSPYRL 0.00 4,320,000.00 4,355,126.00
''';
      final parsed = StatementParserService.parseStatementText(sampleBri);
      StatementParserService.applyBuiltInCategorySuggestions(
        rows: parsed.rows,
        expenseCats: const [
          CategoryModel(id: 1, syncUuid: 'c1', name: 'Makan Harian', type: 'expense', updatedAt: ''),
          CategoryModel(id: 2, syncUuid: 'c2', name: 'Bensin & BBM', type: 'expense', updatedAt: ''),
          CategoryModel(id: 3, syncUuid: 'c3', name: 'Kesehatan', type: 'expense', updatedAt: ''),
          CategoryModel(id: 4, syncUuid: 'c4', name: 'Lain-lain (Pengeluaran)', type: 'expense', updatedAt: ''),
        ],
        incomeCats: const [
          CategoryModel(id: 10, syncUuid: 'c10', name: 'Gaji & Upah', type: 'income', updatedAt: ''),
        ],
      );
      expect(parsed.rows[0].categoryId, 1); // KANTIN BERKAH -> Makan Harian
      expect(parsed.rows[0].isAutoCategorized, isTrue);
      expect(parsed.rows[1].isOpaqueQris, isTrue); // QRISRNS... -> ditandai QRIS anonim & diarahkan ke Lain-lain
      expect(parsed.rows[1].categoryId, 4);
      expect(parsed.rows[2].categoryId, 2); // SPBU -> Bensin & BBM
      expect(parsed.rows[3].categoryId, 3); // APOTEK -> Kesehatan
      expect(parsed.rows[4].categoryId, 10); // SALARY -> Gaji & Upah
    });

    test('parse CSV mutasi bank standar dengan saldo akhir', () {
      const sampleCsv = '''
Tanggal,Uraian,Debet,Kredit,Saldo
25/12/2026,QRIS Keluarga Swalayan,132000,0,1738626
25/12/2026,DANA Masuk,0,20000,1758626
''';
      final parsed = StatementParserService.parseCsvText(sampleCsv);
      expect(parsed.rows.length, 2);
      expect(parsed.rows[0].type, 'expense');
      expect(parsed.rows[0].amount, 132000);
      expect(parsed.rows[1].type, 'income');
      expect(parsed.rows[1].amount, 20000);
      expect(parsed.closingBalance, 1758626);
    });

    test('Multi-file merge Nov+Des deduplikasi & deteksi Tarik Tunai ATM -> Dompet Tunai', () {
      const nov = '''
28/11/26 10:00:00 Pembayaran QRIS KANTIN BERKAH 8888105 15,000.00 0.00 1,491,717.00
01/12/26 07:52:42 Pembayaran QRIS KANTIN BERKAH 8888105 7,000.00 0.00 1,469,717.00
''';
      const des = '''
01/12/26 07:52:42 Pembayaran QRIS KANTIN BERKAH 8888105 7,000.00 0.00 1,469,717.00
10/12/26 09:52:12 ATMSTRPRM 08888 000331080 0322919598 8888292 175,000.00 0.00 812,325.00
10/12/26 09:52:12 ATMSTRPRM 08888 000331080 0322919598 8888292 6,500.00 0.00 805,825.00
''';
      final merged = StatementParserService.mergeMultipleStatements([
        StatementParserService.parseStatementText(nov),
        StatementParserService.parseStatementText(des),
      ]);
      // Baris 01/12/26 yang dobel antar file otomatis ter-deduplikasi -> total 4 baris (bukan 5)
      expect(merged.rows.length, 4);
      expect(merged.rows.first.date, '2026-11-28');
      expect(merged.closingBalance, 805825);

      const bri = AccountModel(
        id: 1, syncUuid: 'a1', name: 'BRI', type: 'bank',
        walletRole: 'operational', bookType: 'personal',
        initialBalance: 0, balance: 805825, updatedAt: '',
      );
      const cash = AccountModel(
        id: 2, syncUuid: 'a2', name: 'Dompet Tunai', type: 'cash',
        walletRole: 'operational', bookType: 'personal',
        initialBalance: 0, balance: 100000, updatedAt: '',
      );
      StatementParserService.detectAtmWithdrawalsToCash(
        parsedRows: merged.rows,
        sourceAccount: bri,
        allAccounts: const [bri, cash],
      );
      final atmRow = merged.rows.firstWhere((r) => r.amount == 175000);
      final feeRow = merged.rows.firstWhere((r) => r.amount == 6500);
      expect(atmRow.suggestedTransferAccountId, 2);
      expect(atmRow.importAsTransfer, isTrue);
      expect(atmRow.pairedAdminFee, 6500);
      expect(feeRow.isAbsorbedAdminFee, isTrue);
    });
  });

  group('FinanceService ACID Ledger & Backup/Restore', () {
    late Database db;

    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await DatabaseHelper.createSchema(db);
            await DatabaseHelper.seedDefaultCategories(db);
          },
        ),
      );
      await DatabaseHelper.instance.initForTest(db);
    });

    tearDown(() async {
      await DatabaseHelper.instance.close();
    });

    test('mutasi pemasukan, pengeluaran, transfer+admin & soft delete akurat 100%', () async {
      final svc = FinanceService.instance;
      final cats = await svc.getCategories(type: 'expense');
      final incCats = await svc.getCategories(type: 'income');
      expect(cats.length, greaterThanOrEqualTo(15));
      expect(incCats.length, greaterThanOrEqualTo(5));

      final acc1 = await svc.createAccount(
        name: 'BCA Utama',
        type: 'bank',
        walletRole: 'operational',
        bookType: 'personal',
        initialBalance: 1000000,
      );
      final acc2 = await svc.createAccount(
        name: 'Dompet Tunai',
        type: 'cash',
        walletRole: 'operational',
        bookType: 'personal',
        initialBalance: 500000,
      );

      expect(await svc.getTotalSumBalance(), 1500000);

      // Pemasukan +250.000 ke BCA -> 1.250.000
      await svc.addTransaction(
        accountId: acc1,
        categoryId: incCats.first.id,
        type: 'income',
        amount: 250000,
        date: '2026-12-20',
        description: 'Bonus',
      );

      // Pengeluaran -75.000 dari Dompet Tunai -> 425.000
      await svc.addTransaction(
        accountId: acc2,
        categoryId: cats.first.id,
        type: 'expense',
        amount: 75000,
        date: '2026-12-20',
        description: 'Makan siang',
      );

      // Transfer 200.000 + admin 2.500 dari BCA ke Tunai -> BCA 1.047.500, Tunai 625.000
      final transferId = await svc.addTransaction(
        accountId: acc1,
        toAccountId: acc2,
        type: 'transfer',
        amount: 200000,
        adminFee: 2500,
        date: '2026-12-20',
        description: 'Tarik tunai ATM',
      );

      var accounts = await svc.getAccounts();
      expect(accounts.firstWhere((a) => a.id == acc1).balance, 1047500);
      expect(accounts.firstWhere((a) => a.id == acc2).balance, 625000);
      expect(await svc.getTotalSumBalance(), 1672500);

      // Hapus transaksi transfer -> saldo kembali ke BCA 1.250.000 & Tunai 425.000
      await svc.deleteTransaction(transferId);
      accounts = await svc.getAccounts();
      expect(accounts.firstWhere((a) => a.id == acc1).balance, 1250000);
      expect(accounts.firstWhere((a) => a.id == acc2).balance, 425000);
      expect(await svc.getTotalSumBalance(), 1675000);

      // Uji ReconcileLogService Undo (Ctrl+Z) 1-klik: impor 2 tx lalu Undo -> saldo kembali 100% ke 1.250.000
      final t1 = await svc.addTransaction(
        accountId: acc1,
        categoryId: cats.first.id,
        type: 'expense',
        amount: 50000,
        date: '2026-12-27',
        description: 'Impor PDF #1',
      );
      final t2 = await svc.addTransaction(
        accountId: acc1,
        categoryId: cats.first.id,
        type: 'expense',
        amount: 50000,
        date: '2026-12-27',
        description: 'Impor PDF #2 (duplikat)',
      );
      accounts = await svc.getAccounts();
      expect(accounts.firstWhere((a) => a.id == acc1).balance, 1150000);

      // Uji Duplicate Finder mendeteksi pasangan (2026-12-27, expense, 50000)
      final acc1Txs = await svc.getTransactions(accountId: acc1);
      final dupGroups = ReconcileLogService.findDuplicateGroups(acc1Txs);
      expect(dupGroups.length, 1);
      expect(dupGroups.first.transactions.length, 2);

      // Catat log & jalankan Undo (Ctrl+Z) -> saldo kembali persis ke 1.250.000!
      await ReconcileLogService.instance.recordLog(
        accountId: acc1,
        accountName: 'BCA Utama',
        actionType: 'import_pdf',
        fileName: 'bri_dec.pdf',
        txIds: [t1, t2],
        balanceBefore: 1250000,
        balanceAfter: 1150000,
      );
      final logs = await ReconcileLogService.instance.getLogs(accountId: acc1);
      expect(logs.length, 1);
      final reverted = await ReconcileLogService.instance.undoLog(logs.first);
      expect(reverted, 2);
      accounts = await svc.getAccounts();
      expect(accounts.firstWhere((a) => a.id == acc1).balance, 1250000);

      // Uji Koreksi Akuntansi Opname: opname mengubah saldo, tapi TIDAK menambah monthIncome / monthExpense!
      final beforeSummary = await svc.getDashboardSummary(
        bookType: 'all',
        referenceDate: DateTime(2026, 12, 20),
      );
      final acc1Model = accounts.firstWhere((a) => a.id == acc1);
      await svc.opnameAccountBalance(
        account: acc1Model,
        actualPhysicalBalance: 1750000, // +500.000 opname
        note: 'Koreksi opname',
      );
      final afterSummary = await svc.getDashboardSummary(
        bookType: 'all',
        referenceDate: DateTime(2026, 12, 20),
      );
      expect(afterSummary.monthIncome, beforeSummary.monthIncome);
      expect(afterSummary.monthExpense, beforeSummary.monthExpense);
      accounts = await svc.getAccounts();
      expect(accounts.firstWhere((a) => a.id == acc1).balance, 1750000);
      // Kembalikan ke 1.250.000 agar assertion Backup/Restore di bawah tetap konsisten
      final opLogs = await ReconcileLogService.instance.getLogs(accountId: acc1);
      await ReconcileLogService.instance.undoLog(opLogs.first);
      accounts = await svc.getAccounts();
      expect(accounts.firstWhere((a) => a.id == acc1).balance, 1250000);

      // Tes Backup JSON & Restore -> SUM(balance) tetap 100% identik
      final backupJson = await svc.exportBackupJsonString();
      await svc.createAccount(
        name: 'Dompet Sementara',
        type: 'ewallet',
        walletRole: 'operational',
        bookType: 'personal',
        initialBalance: 999999,
      );
      expect(await svc.getTotalSumBalance(), 1675000 + 999999);

      await svc.importBackupFromJsonString(backupJson);
      expect(await svc.getTotalSumBalance(), 1675000);

      // Tes Edit Transaksi & Bulk Delete (Gelombang 1 v1.3.0)
      final txEditId = await svc.addTransaction(
        accountId: acc1,
        categoryId: cats.first.id,
        type: 'expense',
        amount: 50000,
        date: '2026-12-20',
      );
      expect(await svc.getTotalSumBalance(), 1625000);

      // Edit: pindah dompet ke acc2 & naikkan nominal jadi 100.000
      await svc.updateTransaction(
        id: txEditId,
        accountId: acc2,
        categoryId: cats.first.id,
        type: 'expense',
        amount: 100000,
        date: '2026-12-20',
      );
      accounts = await svc.getAccounts();
      expect(accounts.firstWhere((a) => a.id == acc1).balance, 1250000);
      expect(accounts.firstWhere((a) => a.id == acc2).balance, 325000);

      // Bulk delete -> saldo pulih ke 1.675.000
      await svc.bulkDeleteTransactions([txEditId]);
      expect(await svc.getTotalSumBalance(), 1675000);
    });
  });
}
