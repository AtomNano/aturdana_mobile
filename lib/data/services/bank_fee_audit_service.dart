import '../models/models.dart';

class BankFeeAuditService {
  static const _penaltyKeywords = [
    'kekurangan saldo',
    'insufficient funds',
    'denda',
    'gagal debet',
    'saldo kurang',
  ];

  static const _transferFeeKeywords = [
    'adm bi-fast',
    'bi-fast fee',
    'biaya transfer',
    'biaya bi-fast',
    'fee transfer',
  ];

  static const _adminAndCardKeywords = [
    'admin fee',
    'monthly fee',
    'biaya adm',
    'biaya admin',
    'biaya kartu',
    'materai',
    'potongan bank',
    'biaya bulanan',
  ];

  static const _interestKeywords = [
    'bunga',
    'bng tab',
    'interest',
    'cashback',
    'reward',
  ];

  static bool _matchesAny(String text, List<String> keywords) {
    for (final k in keywords) {
      if (text.contains(k)) return true;
    }
    return false;
  }

  /// Analisis Radar Biaya Siluman & Kebocoran Bank dari daftar transaksi bulan berjalan.
  /// Rumus transparan:
  /// Biaya Bank Bersih = (Admin & Kartu + Biaya Transfer + Denda Kekurangan Saldo) - Bunga/Cashback
  static BankFeeAuditSummary analyze(List<TransactionModel> transactions) {
    int totalAdmin = 0;
    int totalTransfer = 0;
    int totalPenalty = 0;
    int totalInterest = 0;
    int feeTxCount = 0;

    final byAcc = <int, _AccFeeMut>{};

    _AccFeeMut bucket(int accId, String accName) {
      return byAcc.putIfAbsent(
        accId,
        () => _AccFeeMut(accId, accName.isEmpty ? 'Dompet #$accId' : accName),
      );
    }

    for (final tx in transactions) {
      final descLow = tx.description.toLowerCase();
      final catLow = (tx.categoryName ?? '').toLowerCase();
      final combined = '$descLow $catLow';
      final accName = tx.accountName ?? 'Dompet #${tx.accountId}';

      // 1. Biaya admin yang melekat pada transaksi transfer (admin_fee > 0)
      if (tx.type == 'transfer' && tx.adminFee > 0) {
        totalTransfer += tx.adminFee;
        feeTxCount++;
        bucket(tx.accountId, accName).transferFee += tx.adminFee;
        continue;
      }

      // 2. Pengeluaran biaya bank / denda / transfer fee terpisah
      if (tx.type == 'expense') {
        if (_matchesAny(combined, _penaltyKeywords)) {
          totalPenalty += tx.amount;
          feeTxCount++;
          bucket(tx.accountId, accName).penaltyFee += tx.amount;
        } else if (_matchesAny(combined, _transferFeeKeywords)) {
          totalTransfer += tx.amount;
          feeTxCount++;
          bucket(tx.accountId, accName).transferFee += tx.amount;
        } else if (_matchesAny(combined, _adminAndCardKeywords)) {
          totalAdmin += tx.amount;
          feeTxCount++;
          bucket(tx.accountId, accName).adminAndCardFee += tx.amount;
        }
      }

      // 3. Pemasukan bunga bank / cashback sebagai pengurang biaya bersih
      if (tx.type == 'income' && _matchesAny(combined, _interestKeywords)) {
        totalInterest += tx.amount;
        bucket(tx.accountId, accName).interestIncome += tx.amount;
      }
    }

    final perAccount = byAcc.values
        .map(
          (v) => BankFeeByAccountItem(
            accountId: v.accountId,
            accountName: v.accountName,
            adminAndCardFee: v.adminAndCardFee,
            transferFee: v.transferFee,
            penaltyFee: v.penaltyFee,
            interestIncome: v.interestIncome,
          ),
        )
        .toList()
      ..sort((a, b) => b.totalGrossFee.compareTo(a.totalGrossFee));

    return BankFeeAuditSummary(
      adminAndCardFee: totalAdmin,
      transferFee: totalTransfer,
      penaltyFee: totalPenalty,
      interestIncome: totalInterest,
      feeTxCount: feeTxCount,
      perAccount: perAccount,
    );
  }
}

class _AccFeeMut {
  final int accountId;
  final String accountName;
  int adminAndCardFee = 0;
  int transferFee = 0;
  int penaltyFee = 0;
  int interestIncome = 0;
  _AccFeeMut(this.accountId, this.accountName);
}
