import 'package:flutter_test/flutter_test.dart';
import 'package:atur_dana_mobile/data/models/models.dart';
import 'package:atur_dana_mobile/data/services/bank_fee_audit_service.dart';
import 'package:atur_dana_mobile/data/services/smart_rule_service.dart';
import 'package:atur_dana_mobile/data/services/statement_parser_service.dart';

void main() {
  group('StatementParserService multi-bank formats', () {
    test('parses Bank Jago Pocket Transactions History', () {
      const text = '''
MUHAMMAD LUTHFI NALDI
Kantong Utama 102238053613
Saldo terbaru 31 Des 2026
IDR 50.664,53
Menampilkan transaksi IDR dari
01 Des 2026 - 31 Des 2026
Tanggal & Waktu Sumber/Tujuan Rincian Transaksi Catatan Jumlah Saldo
Desember 2026
01 Des 2026
07.05
MUHAMMAD LUTHFI NALDI
Jago 113633140428
Pencairan Dana RDN
ID# 261201-LJT6-RMXK8H
WD jago +88.784 327.976,53
01 Des 2026
18.55
AZAHRA AHDA SABILA
GoPay 082285897842
Transfer Keluar
ID# JwSpoHhsGeIxB929La
Gemini prok -42.735 285.241,53
02 Des 2026
13.08
MUHAMMAD LUTHFI NALD
BRI 066901056408505
Transfer Masuk
ID# 261202-XKUZ-Q8FQ8M
+250.000,00 535.241,53
24 Des 2026
10.40
Bibit
Pembayaran dengan Jago Pay
Pembelian Reksa Dana -300.000 50.664,53
Info Penting
''';
      final res = StatementParserService.parseStatementText(text);
      expect(res.bankLabel, 'Bank Jago');
      expect(res.closingBalance, 50664);
      expect(res.rows.length, 4);
      expect(res.rows[0].type, 'income');
      expect(res.rows[0].amount, 88784);
      expect(res.rows[1].type, 'expense');
      expect(res.rows[1].amount, 42735);
      expect(res.rows[2].type, 'income');
      expect(res.rows[2].amount, 250000);
      expect(res.rows[3].type, 'expense');
      expect(res.rows[3].amount, 300000);
    });

    test('parses BRI / BRImo e-Statement including multi-line rows', () {
      const text = '''
LAPORAN TRANSAKSI FINANSIAL
STATEMENT OF FINANCIAL TRANSACTION
No. Rekening : 066901056408505
Periode Transaksi : 01/12/26 - 26/12/26
Tanggal Transaksi Uraian Transaksi Teller Debet Kredit Saldo
01/12/26 07:52:42 Pembayaran QRIS KANTIN BERKAH 8888105 7,000.00 0.00 1,469,717.00
02/12/26 13:08:09 Transfer BI-Fast ke Bank Lain - 102238053613 -
Muhammad Luthfi Naldi
8888579 250,000.00 0.00 1,123,717.00
20/12/26 23:59:59 Admin Fee 6,000.00 0.00 106,126.00
23/12/26 06:00:38 SALARY DESEMBER 2026 BRI REPO 3 CMSPYRL 0.00 4,320,000.00 4,355,126.00
Saldo Awal Total Transaksi Debet Total Transaksi Kredit Saldo Akhir
Opening Balance Total Debit Transaction Total Credit Transaction Closing Balance
1,476,717.00 5,388,634.00 5,670,543.00 1,758,626.00
''';
      final res = StatementParserService.parseStatementText(text);
      expect(res.bankLabel, 'BRI / BRImo');
      expect(res.closingBalance, 1758626);
      expect(res.rows.length, 4);
      expect(res.rows[0].amount, 7000);
      expect(res.rows[1].amount, 250000);
      expect(res.rows[2].amount, 6000);
      expect(res.rows[3].type, 'income');
      expect(res.rows[3].amount, 4320000);
    });

    test('parses blu by BCA Digital e-Statement', () {
      const text = '''
bluAccount
Halaman 1 dari 2 / Page 1 of 2
Periode / Period
01 - 26 Des 2026 13:50
Saldo Akhir / Ending Balance
Rp 2.051.081,56
bluAccount - 0017 5862 7863
21 Dec 2026
16:01 BANK PERMATA - G424098224 2112
Dana Masuk dari DOMPET ANAK BANGSA 320.000,00 321.081,56
21 Dec 2026
20:33 BANK RAKYAT INDONESIA (BRI) | 1797860025011316
Transfer ke MUHAMMAD FAIZ - 175.000,00 226.081,56
26 Dec 2026
13:28 BANK PERMATA - G424098224 2612
Dana Masuk dari DOMPET ANAK BANGSA 50.000,00 2.051.081,56
''';
      final res = StatementParserService.parseStatementText(text);
      expect(res.bankLabel, 'blu by BCA Digital');
      expect(res.closingBalance, 2051081);
      expect(res.rows.length, 3);
      expect(res.rows[0].type, 'income');
      expect(res.rows[0].amount, 320000);
      expect(res.rows[1].type, 'expense');
      expect(res.rows[1].amount, 175000);
      expect(res.rows[2].type, 'income');
      expect(res.rows[2].amount, 50000);
    });

    test('parses Ollin by Bank Nagari including page-break continuation & small interest', () {
      const text = '''
Halaman 1 dari 3
MUHAMMAD LUTHFI NALDI
10080210115942
Menampilkan Transaksi Rupiah dari
2026-12-01 s/d 2026-12-26
Tanggal Nomor Arsip Keterangan Jumlah D/K Saldo
2026-12-02 0719313484 uang kost thio 650,000 K 2,403,730
2026-12-03 BIO231882 20261203PDSBIDJ1010O0200231882
1691772476 10080210115942 Trf ke
JHONI WALDI
500,000 D 1,903,730
2026-12-20 ADMK0207871 BIAYA ADM CARD 6015920494555625 12
2026 10080210115942
5,000 D 1,377,730
PT Bank Nagari berizin dan diawasi oleh Otoritas Jasa
www.banknagari.co.id
Halaman 3 dari 3
Tanggal Nomor Arsip Keterangan Jumlah D/K Saldo
2026-12-20 BNGT0001223 BNG TAB 12 2026 133 K 1,377,863
2026-12-25 0732403072 TRF TO LATIFAH AINI 600,000 D 712,673
''';
      final res = StatementParserService.parseStatementText(text);
      expect(res.bankLabel, 'Ollin / Bank Nagari');
      expect(res.closingBalance, 712673);
      expect(res.rows.length, 5);
      expect(res.rows[0].type, 'income');
      expect(res.rows[0].amount, 650000);
      expect(res.rows[2].type, 'expense');
      expect(res.rows[2].amount, 5000);
      expect(res.rows[3].type, 'income');
      expect(res.rows[3].amount, 133);
      expect(res.rows[4].type, 'expense');
      expect(res.rows[4].amount, 600000);
    });

    test('parses BCA, Mandiri, and SeaBank statements', () {
      const bca = '''
REKENING TAHAPAN
PERIODE : DESEMBER 2026
01/12 QRIS WARUNG KOPI 25,000.00 DB 1,475,000.00
02/12 TRSF E-BANKING CR 500,000.00 1,975,000.00
SALDO AKHIR : 1,975,000.00
''';
      final rBca = StatementParserService.parseStatementText(bca);
      expect(rBca.bankLabel, 'BCA');
      expect(rBca.closingBalance, 1975000);
      expect(rBca.rows.length, 2);

      const mandiri = '''
e-Statement Livin' by Mandiri
Periode : 01 Des 2026 - 31 Des 2026
03 Des 2026 QRIS Indomaret -45.000,00 2.455.000,00
05 Des 2026 Transfer Masuk BI-Fast +1.000.000,00 3.455.000,00
Saldo Akhir : Rp 3.455.000,00
''';
      final rMandiri = StatementParserService.parseStatementText(mandiri);
      expect(rMandiri.bankLabel, 'Bank Mandiri');
      expect(rMandiri.closingBalance, 3455000);
      expect(rMandiri.rows.length, 2);

      const seabank = '''
SeaBank Indonesia
Periode 01 Des 2026 - 26 Des 2026
10 Des 2026 Transfer dari BRI +Rp 500.000 Rp 1.500.000
11 Des 2026 Pembayaran Shopee -Rp 120.000 Rp 1.380.000
''';
      final rSea = StatementParserService.parseStatementText(seabank);
      expect(rSea.bankLabel, 'SeaBank');
      expect(rSea.closingBalance, 1380000);
      expect(rSea.rows.length, 2);
    });

    test('Gelombang 1: Smart Rules, Cross-Bank Transfer Matcher + BI-Fast, & Radar Biaya Bank', () {
      const now = '2026-12-26T00:00:00Z';
      final briAcc = const AccountModel(
        id: 1,
        syncUuid: 'u1',
        name: 'BRI Utama',
        accountNumber: '066901056408505',
        updatedAt: now,
      );
      final bluAcc = const AccountModel(
        id: 2,
        syncUuid: 'u2',
        name: 'Blu BCA',
        accountNumber: '001758627863',
        updatedAt: now,
      );

      final rows = [
        StatementMutationRow(
          date: '2026-12-24',
          time: '10:20:09',
          description: 'Transfer BI-Fast ke Bank Lain - 001758627863 - Muhammad Luthfi Naldi',
          type: 'expense',
          amount: 2300000,
        ),
        StatementMutationRow(
          date: '2026-12-24',
          time: '10:20:09',
          description: 'Transfer BI-Fast ke Bank Lain - 001758627863 - Muhammad Luthfi Naldi',
          type: 'expense',
          amount: 2500,
        ),
        StatementMutationRow(
          date: '2026-12-23',
          description: 'Pembayaran QRIS SPBU PD KINANTAN 3',
          type: 'expense',
          amount: 30000,
        ),
      ];

      // 1. Smart Rules
      final rules = [
        const SmartRuleModel(
          id: 1,
          syncUuid: 'r1',
          keyword: 'KINANTAN',
          direction: 'expense',
          categoryId: 88,
          updatedAt: now,
        ),
      ];
      final hitCount = SmartRuleService.applyRulesToRows(
        rows: rows,
        rules: rules,
        accountId: 1,
      );
      expect(hitCount, 1);
      expect(rows[2].categoryId, 88);
      expect(rows[2].matchedRuleKeyword, 'KINANTAN');

      // 2. Cross-Bank Transfer Matcher + Admin BI-Fast Pairing
      StatementParserService.detectCrossBankTransfersAndFees(
        parsedRows: rows,
        sourceAccount: briAcc,
        allAccounts: [briAcc, bluAcc],
        otherAccountsTxs: const [],
      );
      expect(rows[0].suggestedTransferAccountId, 2);
      expect(rows[0].importAsTransfer, isTrue);
      expect(rows[0].pairedAdminFee, 2500);
      expect(rows[1].isAbsorbedAdminFee, isTrue);
      expect(rows[1].selected, isFalse);

      // 3. Radar Biaya Siluman & Kebocoran Bank
      final audit = BankFeeAuditService.analyze(const [
        TransactionModel(
          id: 1,
          syncUuid: 't1',
          accountId: 1,
          accountName: 'BRI Utama',
          type: 'expense',
          amount: 6000,
          date: '2026-12-20',
          description: 'Admin Fee',
          updatedAt: now,
        ),
        TransactionModel(
          id: 2,
          syncUuid: 't2',
          accountId: 1,
          accountName: 'BRI Utama',
          toAccountId: 2,
          type: 'transfer',
          amount: 2300000,
          adminFee: 2500,
          date: '2026-12-24',
          description: 'Transfer ke Blu',
          updatedAt: now,
        ),
        TransactionModel(
          id: 3,
          syncUuid: 't3',
          accountId: 3,
          accountName: 'Bank Jago',
          type: 'expense',
          amount: 5000,
          date: '2026-12-12',
          description: 'Biaya dari Kekurangan Saldo',
          updatedAt: now,
        ),
        TransactionModel(
          id: 4,
          syncUuid: 't4',
          accountId: 4,
          accountName: 'Bank Nagari',
          type: 'income',
          amount: 133,
          date: '2026-12-20',
          description: 'BNG TAB 12 2026',
          updatedAt: now,
        ),
      ]);
      expect(audit.adminAndCardFee, 6000);
      expect(audit.transferFee, 2500);
      expect(audit.penaltyFee, 5000);
      expect(audit.interestIncome, 133);
      expect(audit.totalGrossFee, 13500);
      expect(audit.netFee, 13367);
    });
  });
}
