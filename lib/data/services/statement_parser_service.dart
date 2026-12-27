import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/models.dart';

class PdfPasswordRequiredException implements Exception {
  final String message;
  const PdfPasswordRequiredException([
    this.message =
        'File PDF terkunci password. Masukkan password PDF e-Statement Anda.',
  ]);
  @override
  String toString() => message;
}

class StatementMutationRow {
  final String date; // YYYY-MM-DD
  final String? time; // HH:MM[:SS]
  String description;
  final String type; // expense | income
  final int amount;
  final int? runningBalance;
  bool isDuplicate;
  bool selected;
  int? categoryId;
  String? bookType;
  String? matchedRuleKeyword;
  bool isOpaqueQris;
  bool isAutoCategorized;
  int pairedAdminFee;
  int? suggestedTransferAccountId;
  String? suggestedTransferAccountName;
  bool importAsTransfer;
  bool isAbsorbedAdminFee;

  StatementMutationRow({
    required this.date,
    this.time,
    required this.description,
    required this.type,
    required this.amount,
    this.runningBalance,
    this.isDuplicate = false,
    this.selected = true,
    this.categoryId,
    this.bookType,
    this.matchedRuleKeyword,
    this.isOpaqueQris = false,
    this.isAutoCategorized = false,
    this.pairedAdminFee = 0,
    this.suggestedTransferAccountId,
    this.suggestedTransferAccountName,
    this.importAsTransfer = false,
    this.isAbsorbedAdminFee = false,
  });
}

class ParsedStatementResult {
  final String sourceType; // pdf | csv
  final String bankLabel;
  final String? accountNumber;
  final String? period;
  final int? openingBalance;
  final int? closingBalance;
  final int? totalDebit;
  final int? totalCredit;
  final List<StatementMutationRow> rows;

  const ParsedStatementResult({
    required this.sourceType,
    required this.bankLabel,
    this.accountNumber,
    this.period,
    this.openingBalance,
    this.closingBalance,
    this.totalDebit,
    this.totalCredit,
    required this.rows,
  });
}

class _DatePrefixResult {
  final String isoDate;
  final String? time;
  final String rest;
  const _DatePrefixResult(this.isoDate, this.time, this.rest);
}

class _TxBlock {
  final String date;
  final String? time;
  final List<String> lines;
  _TxBlock(this.date, this.time, this.lines);
}

class _ParsedBlockRow {
  final String type; // income | expense
  final int amount;
  final int? runningBalance;
  final String description;
  const _ParsedBlockRow(
    this.type,
    this.amount,
    this.runningBalance,
    this.description,
  );
}

class StatementParserService {
  static const Map<String, int> _monthMap = {
    'jan': 1, 'januari': 1, 'january': 1,
    'feb': 2, 'februari': 2, 'february': 2,
    'mar': 3, 'maret': 3, 'march': 3,
    'apr': 4, 'april': 4,
    'mei': 5, 'may': 5,
    'jun': 6, 'juni': 6, 'june': 6,
    'jul': 7, 'juli': 7, 'july': 7,
    'agu': 8, 'ags': 8, 'agustus': 8, 'aug': 8, 'august': 8,
    'sep': 9, 'sept': 9, 'september': 9,
    'okt': 10, 'oktober': 10, 'oct': 10, 'october': 10,
    'nov': 11, 'nop': 11, 'november': 11,
    'des': 12, 'desember': 12, 'dec': 12, 'december': 12,
  };

  static final List<RegExp> _ignoreLinePatterns = [
    r'^halaman\s+\d+',
    r'^page\s+\d+',
    r'^pocket\s+transactions?\s+history',
    r'^pt\s+bank\s+',
    r'^bank\s+rakyat\s+indonesia',
    r'^bca\s+digital\s+(?:berizin|is\s+licensed|is\s+a\s+member|sewaktu|tidak)',
    r'^blubybcadigital\.id',
    r'^www\.[a-z0-9.-]+\.[a-z]{2,}',
    r'^created\s+by\s+brimo',
    r'^mfnpd\d+',
    r'^statementqita',
    r'^laporan\s+transaksi\s+finansial',
    r'^statement\s+of\s+financial\s+transaction',
    r'^menampilkan\s+transaksi',
    r'^info\s+penting$',
    r'^dokumen\s+ini\s+adalah',
    r'^ditampilkan\s+didasarkan',
    r'^disclaimer$',
    r'^terbilang\s*/',
    r'^biaya\s+materai',
    r'^revenue\s+stamp',
    r'^apabila\s+terdapat',
    r'^in\s+the\s+case\s+of\s+any',
    r'^salinan\s+rekening\s+koran',
    r'^the\s+copy\s+of\s+this',
    r'^apabila\s+ada\s+perubahan',
    r'^should\s+there\s+be\s+any',
    r'^kepada\s+yth',
    r'^no\.?\s*rekening',
    r'^nomor\s+rekening',
    r'^account\s+no',
    r'^nama\s+produk',
    r'^product\s+name',
    r'^unit\s+kerja',
    r'^business\s+unit',
    r'^alamat\s+unit\s+kerja',
    r'^valuta\b',
    r'^currency\b',
    r'^mata\s+uang',
    r'^periode\s*(?:transaksi|/\s*period)?\s*[:\s]',
    r'^transaction\s+period',
    r'^tanggal\s+laporan',
    r'^statement\s+date',
    r'^tanggal\s*(?:&\s*(?:waktu|jam)|transaksi)?\s+.*(?:saldo|balance|jumlah|nominal|debet|debit)',
    r'^date\s*(?:&\s*time)?\s+.*(?:balance|amount|debit|remark)',
    r'^keterangan\s*/\s*remarks',
    r'^detail\s+transaksi\s*\|',
    r'^uraian\s+transaksi',
    r'^transaction\s+description',
    r'^saldo\s+awal\s*(?:/\s*initial\s+balance)?',
    r'^opening\s+balance',
    r'^saldo\s+akhir\s*(?:/\s*ending\s+balance)?',
    r'^closing\s+balance',
    r'^ending\s+balance',
    r'^total\s+(?:transaksi|pemasukan|pengeluaran|debit|kredit|credit|income|expense)',
    r'^saldo\s+terbaru\b',
    r'^bluaccount\b',
    r'^blusaving\b',
    r'^rekening\s*/\s*account',
    r'^nama\s*/\s*name',
    r'^serta\s+merupakan\s+peserta',
    r'^keuangan\s*\(ojk\)',
    r'^penjaminan\s+lembaga',
    r'^this\s+report\s+is\s+',
    r'^1\.\s*laporan\s+ini\s+sesuai',
    r'^2\.\s*laporan\s+ini\s+dihasilkan',
    r'^3\.\s*bca\s+digital',
    r'^4\.\s*bca\s+digital',
    r'^bersambung\s+ke',
    r'^call\s+bri\b',
    r'^dicetak\s+pada',
    r'^generated\s+on',
  ].map((p) => RegExp(p, caseSensitive: false)).toList();

  static final RegExp _monthHeaderRe = RegExp(
    r'^(?:januari|january|februari|february|maret|march|april|mei|may|juni|june|'
    r'juli|july|agustus|august|september|oktober|october|november|nopember|desember|december)\s+20\d{2}$',
    caseSensitive: false,
  );

  static final RegExp _dateRangeRe = RegExp(
    r'^\s*(?:\d{4}[/-]\d{1,2}[/-]\d{1,2}|\d{1,2}[/-]\d{1,2}[/-]\d{2,4}|\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4})'
    r'\s*(?:-|–|s/?d|to|sampai)\s*'
    r'(?:\d{4}[/-]\d{1,2}[/-]\d{1,2}|\d{1,2}[/-]\d{1,2}[/-]\d{2,4}|\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4})',
    caseSensitive: false,
  );

  /// Ekstrak teks dari PDF (mendukung PDF terkunci password) lalu parse mutasinya.
  /// Mencoba mode layoutText=true terlebih dahulu agar kolom sejajar (BRI/Jago/blu/Nagari),
  /// lalu fallback ke mode standar bila jumlah baris lebih banyak.
  static ParsedStatementResult parsePdfBytes(
    Uint8List bytes, {
    String? password,
  }) {
    PdfDocument? doc;
    try {
      doc = (password != null && password.isNotEmpty)
          ? PdfDocument(inputBytes: bytes, password: password)
          : PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(doc);

      final layoutBuf = StringBuffer();
      for (int i = 0; i < doc.pages.count; i++) {
        layoutBuf.writeln(
          extractor.extractText(
            startPageIndex: i,
            endPageIndex: i,
            layoutText: true,
          ),
        );
      }
      final layoutResult = parseStatementText(
        layoutBuf.toString(),
        sourceType: 'pdf',
      );

      final plainBuf = StringBuffer();
      for (int i = 0; i < doc.pages.count; i++) {
        plainBuf.writeln(
          extractor.extractText(
            startPageIndex: i,
            endPageIndex: i,
            layoutText: false,
          ),
        );
      }
      final plainResult = parseStatementText(
        plainBuf.toString(),
        sourceType: 'pdf',
      );

      if (plainResult.rows.length > layoutResult.rows.length) {
        return ParsedStatementResult(
          sourceType: 'pdf',
          bankLabel: plainResult.bankLabel,
          accountNumber: plainResult.accountNumber ?? layoutResult.accountNumber,
          period: plainResult.period ?? layoutResult.period,
          openingBalance: plainResult.openingBalance ?? layoutResult.openingBalance,
          closingBalance: plainResult.closingBalance ?? layoutResult.closingBalance,
          totalDebit: plainResult.totalDebit ?? layoutResult.totalDebit,
          totalCredit: plainResult.totalCredit ?? layoutResult.totalCredit,
          rows: plainResult.rows,
        );
      }
      return ParsedStatementResult(
        sourceType: 'pdf',
        bankLabel: layoutResult.bankLabel,
        accountNumber: layoutResult.accountNumber ?? plainResult.accountNumber,
        period: layoutResult.period ?? plainResult.period,
        openingBalance: layoutResult.openingBalance ?? plainResult.openingBalance,
        closingBalance: layoutResult.closingBalance ?? plainResult.closingBalance,
        totalDebit: layoutResult.totalDebit ?? plainResult.totalDebit,
        totalCredit: layoutResult.totalCredit ?? plainResult.totalCredit,
        rows: layoutResult.rows,
      );
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('password') ||
          msg.contains('encrypted') ||
          msg.contains('security')) {
        throw const PdfPasswordRequiredException();
      }
      rethrow;
    } finally {
      doc?.dispose();
    }
  }

  static (String profile, String label) _detectBankProfile(String text) {
    final low = text.toLowerCase();
    if (low.contains('bank jago') ||
        low.contains('pocket transactions history') ||
        low.contains('www.jago.com') ||
        low.contains('riwayat transaksi jago') ||
        low.contains('jago pay') ||
        low.contains('kantong utama')) {
      return ('jago', 'Bank Jago');
    }
    if (low.contains('blubybcadigital') ||
        low.contains('bca digital') ||
        low.contains('bluaccount') ||
        low.contains('blusaving')) {
      return ('blu', 'blu by BCA Digital');
    }
    if (low.contains('bank nagari') ||
        low.contains('banknagari.co.id') ||
        (low.contains('nomor arsip') && low.contains('d/k'))) {
      return ('nagari', 'Ollin / Bank Nagari');
    }
    if (low.contains('created by brimo') ||
        low.contains('laporan transaksi finansial') ||
        low.contains('bank rakyat indonesia') ||
        low.contains('britama') ||
        low.contains('brimo')) {
      return ('bri', 'BRI / BRImo');
    }
    if (low.contains('bank central asia') ||
        low.contains('klikbca') ||
        low.contains('mybca') ||
        low.contains('rekening tahapan')) {
      return ('bca', 'BCA');
    }
    if (low.contains('bank mandiri') ||
        low.contains("livin'") ||
        low.contains('livin by mandiri')) {
      return ('mandiri', 'Bank Mandiri');
    }
    if (low.contains('bank negara indonesia') ||
        low.contains('bni mobile') ||
        low.contains('wondr')) {
      return ('bni', 'BNI');
    }
    if (low.contains('bank syariah indonesia') || low.contains('byond')) {
      return ('bsi', 'BSI');
    }
    if (low.contains('seabank')) {
      return ('seabank', 'SeaBank');
    }
    return ('generic', 'e-Statement Bank');
  }

  /// Parser teks e-Statement multi-bank Indonesia:
  /// BRI (BRImo), Bank Jago, blu by BCA Digital, Ollin by Bank Nagari,
  /// BCA, Bank Mandiri (Livin'), BNI, BSI, SeaBank, & format generik lainnya.
  static ParsedStatementResult parseStatementText(
    String rawText, {
    String sourceType = 'pdf',
  }) {
    final (bankProfile, bankLabel) = _detectBankProfile(rawText);
    final stmtYear = _detectStatementYear(rawText);

    final accMatch = RegExp(
      r'(?:No\.?\s*Rekening|Account\s*No|Kantong\s+Utama|bluAccount\s*[-–])[^\d]*(\d[\d\s]{6,22}\d)',
      caseSensitive: false,
    ).firstMatch(rawText);
    final accNumber = accMatch?.group(1)?.replaceAll(RegExp(r'\s+'), '');

    final periodMatch = RegExp(
      r'(?:Periode\s*(?:Transaksi|/\s*Period)?|Transaction\s*Period|Menampilkan\s+transaksi[^\n]*dari)[\s:\n]*'
      r'((?:\d{4}-\d{2}-\d{2}|\d{1,2}/\d{1,2}/\d{2,4}|\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|\d{1,2})\s*(?:-|–|s/?d)\s*(?:\d{4}-\d{2}-\d{2}|\d{1,2}/\d{1,2}/\d{2,4}|\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}))',
      caseSensitive: false,
    ).firstMatch(rawText);

    final rawLines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    // 1. Kelompokkan baris ke blok transaksi berdasarkan tanggal di awal baris
    final blocks = <_TxBlock>[];
    _TxBlock? currentBlock;
    bool inSummarySection = false;

    for (final line in rawLines) {
      final low = line.toLowerCase();

      if ((low.contains('saldo awal') && low.contains('saldo akhir')) ||
          low.startsWith('terbilang /') ||
          low == 'disclaimer' ||
          low == 'info penting') {
        inSummarySection = true;
        currentBlock = null;
        continue;
      }

      if (_isIgnoredLine(line)) continue;

      final dp = _parseDatePrefix(line, stmtYear);
      if (dp != null) {
        final restLow = dp.rest.toLowerCase();
        if (restLow.contains('saldo awal') || restLow.contains('opening balance')) {
          continue;
        }
        inSummarySection = false;
        currentBlock = _TxBlock(
          dp.isoDate,
          dp.time,
          dp.rest.trim().isNotEmpty ? [dp.rest.trim()] : [],
        );
        blocks.add(currentBlock);
        continue;
      }

      if (currentBlock != null && !inSummarySection) {
        currentBlock.lines.add(line);
      }
    }

    // 2. Parse setiap blok transaksi
    final parsedRows = <StatementMutationRow>[];
    int? prevBalance;

    for (final blk in blocks) {
      if (blk.lines.isEmpty) continue;
      final parsed = _parseBlockTransaction(blk, bankProfile, prevBalance);
      if (parsed == null) continue;
      if (parsed.runningBalance != null) {
        prevBalance = parsed.runningBalance;
      }
      parsedRows.add(
        StatementMutationRow(
          date: blk.date,
          time: blk.time,
          description: parsed.description,
          type: parsed.type,
          amount: parsed.amount,
          runningBalance: parsed.runningBalance,
        ),
      );
    }

    // 3. Ekstrak ringkasan Saldo Awal / Total Debet / Total Kredit / Saldo Akhir
    int? openingBal;
    int? totalDebit;
    int? totalCredit;
    int? closingBal;

    // 3a. Format tabel ringkasan BRI (4 kolom uang)
    final fourMoneyRegex = RegExp(
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})',
    );
    final summaryIdx = rawLines.lastIndexWhere(
      (l) =>
          l.toLowerCase().contains('saldo awal') &&
          l.toLowerCase().contains('saldo akhir'),
    );
    if (summaryIdx != -1) {
      for (int i = summaryIdx + 1;
          i < rawLines.length && i <= summaryIdx + 4;
          i++) {
        final fm = fourMoneyRegex.firstMatch(rawLines[i]);
        if (fm != null) {
          openingBal = _parseMoneyToInt(fm.group(1)!);
          totalDebit = _parseMoneyToInt(fm.group(2)!);
          totalCredit = _parseMoneyToInt(fm.group(3)!);
          closingBal = _parseMoneyToInt(fm.group(4)!);
          break;
        }
      }
    }

    // 3b. Label Saldo Akhir / Saldo Terbaru (Bank Jago, blu, BCA, Mandiri, BNI, SeaBank)
    closingBal ??= _extractEndingBalance(rawLines, bankProfile);

    // 3c. Fallback dari kolom Saldo transaksi terakhir/terbaru (Ollin Bank Nagari, dll.)
    if (closingBal == null) {
      final withBal =
          parsedRows.where((r) => r.runningBalance != null).toList();
      if (withBal.isNotEmpty) {
        final firstDate = withBal.first.date;
        final lastDate = withBal.last.date;
        closingBal = lastDate.compareTo(firstDate) >= 0
            ? withBal.last.runningBalance
            : withBal.first.runningBalance;
      }
    }

    return ParsedStatementResult(
      sourceType: sourceType,
      bankLabel: bankLabel,
      accountNumber: accNumber,
      period: periodMatch?.group(1),
      openingBalance: openingBal,
      closingBalance: closingBal,
      totalDebit: totalDebit,
      totalCredit: totalCredit,
      rows: parsedRows,
    );
  }

  static bool _isIgnoredLine(String line) {
    if (line.isEmpty) return true;
    if (_monthHeaderRe.hasMatch(line)) return true;
    if (_dateRangeRe.hasMatch(line)) return true;
    for (final re in _ignoreLinePatterns) {
      if (re.hasMatch(line)) return true;
    }
    if (RegExp(r'^[-=_•·|.,\s]+$').hasMatch(line)) return true;
    return false;
  }

  static int _detectStatementYear(String fullText) {
    final m = RegExp(
      r'(?:periode|menampilkan\s+transaksi)[^\n]*?(20\d{2})',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (m != null) return int.parse(m.group(1)!);
    final m2 = RegExp(r'\b(202[4-9]|203\d)\b').firstMatch(fullText);
    if (m2 != null) return int.parse(m2.group(1)!);
    return DateTime.now().year;
  }

  static _DatePrefixResult? _parseDatePrefix(String line, int defaultYear) {
    if (_dateRangeRe.hasMatch(line)) return null;

    // 1. YYYY-MM-DD [HH:MM[:SS]] (Ollin Bank Nagari, ISO)
    final mIso = RegExp(
      r'^\s*(\d{4})[/-](\d{1,2})[/-](\d{1,2})(?:\s+(\d{1,2}[:.]\d{2}(?:[:.]\d{2})?))?(?:\s+(.*)|\s*)$',
    ).firstMatch(line);
    if (mIso != null) {
      final yr = int.parse(mIso.group(1)!);
      final mo = int.parse(mIso.group(2)!);
      final d = int.parse(mIso.group(3)!);
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31 && yr >= 2000 && yr <= 2100) {
        return _DatePrefixResult(
          '${yr.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
          mIso.group(4),
          mIso.group(5) ?? '',
        );
      }
    }

    // 2. DD/MM/YY[YY] [HH:MM[:SS]] atau DD/MM (BRI, BCA, Mandiri, BNI, BSI)
    final mDmy = RegExp(
      r'^\s*(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?(?:\s+(\d{1,2}[:.]\d{2}(?:[:.]\d{2})?))?(?:\s+(.*)|\s*)$',
    ).firstMatch(line);
    if (mDmy != null) {
      final d = int.parse(mDmy.group(1)!);
      final mo = int.parse(mDmy.group(2)!);
      final yrRaw = mDmy.group(3);
      final rest = mDmy.group(5) ?? '';
      if (mo > 12 && d <= 12) return null; // hindari format MM/DD/YYYY footer BRImo
      var yr = yrRaw != null ? int.parse(yrRaw) : defaultYear;
      if (yr < 100) yr += 2000;
      if (d >= 1 && d <= 31 && mo >= 1 && mo <= 12 && yr >= 2000 && yr <= 2100) {
        if (yrRaw != null || rest.trim().isNotEmpty) {
          return _DatePrefixResult(
            '${yr.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
            mDmy.group(4),
            rest,
          );
        }
      }
    }

    // 3. DD Mon [YYYY] [HH:MM[:SS]] (Bank Jago, blu, SeaBank, Mandiri)
    final mMon = RegExp(
      r'^\s*(\d{1,2})\s+([A-Za-z]{3,9})(?:\s+(\d{2,4}))?(?:\s+(\d{1,2}[:.]\d{2}(?:[:.]\d{2})?))?(?:\s+(.*)|\s*)$',
    ).firstMatch(line);
    if (mMon != null) {
      final d = int.parse(mMon.group(1)!);
      final moKey = mMon.group(2)!.toLowerCase();
      final mo = _monthMap[moKey] ??
          (moKey.length >= 3 ? _monthMap[moKey.substring(0, 3)] : null);
      if (mo != null && d >= 1 && d <= 31) {
        var yr = mMon.group(3) != null ? int.parse(mMon.group(3)!) : defaultYear;
        if (yr < 100) yr += 2000;
        if (yr >= 2000 && yr <= 2100) {
          return _DatePrefixResult(
            '${yr.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
            mMon.group(4),
            mMon.group(5) ?? '',
          );
        }
      }
    }

    return null;
  }

  static int? _extractEndingBalance(List<String> lines, String bankProfile) {
    for (int i = 0; i < lines.length; i++) {
      final ln = lines[i];
      final low = ln.toLowerCase();

      // Bank Jago: "Saldo terbaru 31 Des 2026" -> "IDR 50.664,53"
      if (low.contains('saldo terbaru')) {
        final mSame = RegExp(r'(?:IDR|Rp\.?)\s*([0-9][0-9.,]+)', caseSensitive: false)
            .firstMatch(ln);
        if (mSame != null) {
          return _parseMoneyToInt(mSame.group(1)!);
        }
        for (int off = 1; off <= 2 && i + off < lines.length; off++) {
          final mNxt = RegExp(r'(?:IDR|Rp\.?)\s*([0-9][0-9.,]+)', caseSensitive: false)
              .firstMatch(lines[i + off]);
          if (mNxt != null) {
            return _parseMoneyToInt(mNxt.group(1)!);
          }
        }
      }

      // Inline label: Saldo Akhir / Ending Balance / Closing Balance
      final mLabel = RegExp(
        r'(?:saldo\s+akhir(?:\s*/\s*ending\s+balance)?|ending\s+balance|closing\s+balance|saldo\s+penutupan|saldo\s+tersedia|saldo\s+aktif)',
        caseSensitive: false,
      ).firstMatch(ln);
      if (mLabel != null) {
        final after = ln.substring(mLabel.end);
        final mVal = RegExp(
          r'[:=]?\s*(?:Rp\.?|IDR)?\s*([0-9][0-9.,]{2,})',
          caseSensitive: false,
        ).firstMatch(after);
        if (mVal != null) {
          return _parseMoneyToInt(mVal.group(1)!);
        }
        if (const {'blu', 'mandiri', 'jago', 'seabank', 'generic'}
            .contains(bankProfile)) {
          for (int off = 1; off <= 2 && i + off < lines.length; off++) {
            final nxt = lines[i + off].trim();
            final mPure = RegExp(
              r'^(?:Rp\.?|IDR)?\s*([0-9][0-9.,]+)\s*$',
              caseSensitive: false,
            ).firstMatch(nxt);
            if (mPure != null) {
              return _parseMoneyToInt(mPure.group(1)!);
            }
          }
        }
      }
    }
    return null;
  }

  static String _cleanDescription(List<String> parts, String bankProfile) {
    final cleaned = <String>[];
    for (final p in parts) {
      var s = p.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (s.isEmpty) continue;
      // Hapus jam di awal baris kedua (mis. "07.05", "16:01")
      s = s.replaceFirst(RegExp(r'^\d{1,2}[:.]\d{2}(?:[:.]\d{2})?\s*'), '').trim();
      if (s.isEmpty || s == '-') continue;
      if (bankProfile == 'bri') {
        s = s
            .replaceFirst(
              RegExp(r'\s+(?:\d{6,9}|CMSPYRL|BRIMO|SYSTEM|AUTO)\s*$',
                  caseSensitive: false),
              '',
            )
            .trim();
      }
      if (bankProfile == 'nagari') {
        s = s.replaceFirst(RegExp(r'^(?:[A-Z]{2,5}\d{5,12}|\d{8,12})\s+'), '').trim();
      }
      if (bankProfile == 'jago') {
        if (RegExp(r'^ID#\s*\S+$', caseSensitive: false).hasMatch(s)) continue;
        s = s.replaceAll(RegExp(r'\bID#\s*[A-Za-z0-9-]+\b', caseSensitive: false), '').trim();
      }
      if (s.isNotEmpty && s != '-') cleaned.add(s);
    }
    final joined = cleaned
        .join(' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .replaceAll(RegExp(r'^[\s\-•|]+|[\s\-•|]+$'), '');
    return joined.length > 160 ? joined.substring(0, 160) : joined;
  }

  static _ParsedBlockRow? _parseBlockTransaction(
    _TxBlock block,
    String bankProfile,
    int? prevBalance,
  ) {
    final lines = block.lines;

    // A. 3 kolom uang desimal: Debet | Kredit | Saldo (BRI, Mandiri, BNI, BSI)
    final threeColsRe = RegExp(
      r'^(.*?)\s+((?:\d{1,3}(?:,\d{3})*|\d+)\.\d{2}|(?:\d{1,3}(?:\.\d{3})*|\d+),\d{2})'
      r'\s+((?:\d{1,3}(?:,\d{3})*|\d+)\.\d{2}|(?:\d{1,3}(?:\.\d{3})*|\d+),\d{2})'
      r'\s+(-?(?:\d{1,3}(?:,\d{3})*|\d+)\.\d{2}|-?(?:\d{1,3}(?:\.\d{3})*|\d+),\d{2})\s*$',
    );

    // B. Jumlah + D/K atau DB/CR + [Saldo] (Ollin Bank Nagari, BCA, BNI, BSI)
    final dkColsRe = RegExp(
      r'^(.*?)(?:^|\s)((?:\d{1,3}(?:,\d{3})+|\d{1,3}(?:\.\d{3})+|\d+)(?:[.,]\d{2})?)'
      r'\s+(DB|CR|DR|D|K)\b'
      r'(?:\s+(-?(?:\d{1,3}(?:,\d{3})+|\d{1,3}(?:\.\d{3})+|\d+)(?:[.,]\d{2})?))?\s*$',
      caseSensitive: false,
    );

    // B2. D/K/DB/CR sebelum nominal
    final dkPrefixRe = RegExp(
      r'^(.*?)\s+(DB|CR|DR|D|K)\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d{1,3}(?:\.\d{3})+|\d+)(?:[.,]\d{2})?)'
      r'\s+(-?(?:\d{1,3}(?:,\d{3})+|\d{1,3}(?:\.\d{3})+|\d+)(?:[.,]\d{2})?)\s*$',
      caseSensitive: false,
    );

    // C. 2 kolom uang: [+/-] Nominal | Saldo (Bank Jago, blu, SeaBank, Mandiri, BCA)
    final twoColsRe = RegExp(
      r'^(.*?)(?:^|\s)([+-]\s*)?(?:(?:Rp\.?|IDR)\s*)?'
      r'(\d{1,3}(?:,\d{3})+\.\d{2}|\d{1,3}(?:\.\d{3})+,\d{2}|\d{1,3}(?:\.\d{3})+|\d{1,3}(?:,\d{3})+|\d+[.,]\d{2})'
      r'\s+(?:(?:Rp\.?|IDR)\s*)?'
      r'(-?(?:\d{1,3}(?:,\d{3})+\.\d{2}|\d{1,3}(?:\.\d{3})+,\d{2}|\d{1,3}(?:\.\d{3})+|\d{1,3}(?:,\d{3})+|\d+[.,]\d{2}))\s*$',
      caseSensitive: false,
    );

    // D. 1 kolom uang bertanda: +Rp 50.000 / -15.000 (E-Wallet / mutasi sederhana)
    final oneSignedRe = RegExp(
      r'^(.*?)(?:^|\s)([+-]\s*)(?:(?:Rp\.?|IDR)\s*)?'
      r'(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d+[.,]\d{2})\s*$',
      caseSensitive: false,
    );

    // Pola A
    for (int i = 0; i < lines.length; i++) {
      final m = threeColsRe.firstMatch(lines[i]);
      if (m != null) {
        final debet = _parseMoneyToInt(m.group(2)!);
        final kredit = _parseMoneyToInt(m.group(3)!);
        final saldo = _parseMoneyToInt(m.group(4)!);
        if (debet > 0 || kredit > 0) {
          final type = (debet >= kredit && debet > 0) ? 'expense' : 'income';
          final amt = type == 'expense' ? debet : kredit;
          final parts = [
            for (int j = 0; j < lines.length; j++)
              j == i ? (m.group(1) ?? '') : lines[j],
          ];
          final desc = _cleanDescription(parts, bankProfile);
          return _ParsedBlockRow(
            type,
            amt,
            saldo,
            desc.isNotEmpty ? desc : (type == 'income' ? 'Mutasi Masuk' : 'Mutasi Keluar'),
          );
        }
      }
    }

    // Pola B & B2
    for (int i = 0; i < lines.length; i++) {
      final m = dkColsRe.firstMatch(lines[i]);
      if (m != null) {
        final amt = _parseMoneyToInt(m.group(2)!);
        final flag = m.group(3)!.toUpperCase();
        final bal = m.group(4) != null ? _parseMoneyToInt(m.group(4)!) : null;
        if (amt > 0) {
          final type = (flag == 'K' || flag == 'CR') ? 'income' : 'expense';
          final parts = [
            for (int j = 0; j < lines.length; j++)
              j == i ? (m.group(1) ?? '') : lines[j],
          ];
          final desc = _cleanDescription(parts, bankProfile);
          return _ParsedBlockRow(
            type,
            amt,
            bal,
            desc.isNotEmpty ? desc : (type == 'income' ? 'Mutasi Masuk' : 'Mutasi Keluar'),
          );
        }
      }

      final m2 = dkPrefixRe.firstMatch(lines[i]);
      if (m2 != null) {
        final flag = m2.group(2)!.toUpperCase();
        final amt = _parseMoneyToInt(m2.group(3)!);
        final bal = _parseMoneyToInt(m2.group(4)!);
        if (amt > 0) {
          final type = (flag == 'K' || flag == 'CR') ? 'income' : 'expense';
          final parts = [
            for (int j = 0; j < lines.length; j++)
              j == i ? (m2.group(1) ?? '') : lines[j],
          ];
          final desc = _cleanDescription(parts, bankProfile);
          return _ParsedBlockRow(
            type,
            amt,
            bal,
            desc.isNotEmpty ? desc : (type == 'income' ? 'Mutasi Masuk' : 'Mutasi Keluar'),
          );
        }
      }
    }

    // Pola C (2 kolom: Nominal | Saldo — Bank Jago, blu, SeaBank, Mandiri, BCA)
    for (int i = 0; i < lines.length; i++) {
      final m = twoColsRe.firstMatch(lines[i]);
      if (m != null) {
        final sign = (m.group(2) ?? '').trim();
        final amt = _parseMoneyToInt(m.group(3)!);
        final bal = _parseMoneyToInt(m.group(4)!);
        if (amt > 0) {
          final parts = [
            for (int j = 0; j < lines.length; j++)
              j == i ? (m.group(1) ?? '') : lines[j],
          ];
          final desc = _cleanDescription(parts, bankProfile);
          final lowDesc = desc.toLowerCase();

          String type;
          if (sign == '-') {
            type = 'expense';
          } else if (sign == '+') {
            type = 'income';
          } else {
            bool matchedMath = false;
            type = 'expense';
            if (prevBalance != null && (bal - prevBalance).abs() >= 1) {
              final tol = (amt * 0.001).round().clamp(2, 100);
              if (((prevBalance + amt) - bal).abs() <= tol) {
                type = 'income';
                matchedMath = true;
              } else if (((prevBalance - amt) - bal).abs() <= tol) {
                type = 'expense';
                matchedMath = true;
              }
            }
            if (!matchedMath) {
              final isOutKw = _containsAny(lowDesc, const [
                'transfer ke', 'transfer keluar', 'pembayaran', 'bayar',
                'qris', 'biaya', 'tarik tunai', 'pembelian',
                'tambah uang kantong', 'debet', 'debit',
              ]);
              final isInKw = _containsAny(lowDesc, const [
                'dana masuk', 'transfer masuk', 'pencairan', 'tarik uang kantong',
                'dari ', 'kredit', 'bunga', 'cashback', 'gaji', 'salary',
              ]);
              if (isInKw && !isOutKw) {
                type = 'income';
              } else if (isOutKw && !isInKw) {
                type = 'expense';
              } else if (bankProfile == 'blu' || bankProfile == 'bca') {
                type = 'income';
              } else {
                type = 'expense';
              }
            }
          }

          return _ParsedBlockRow(
            type,
            amt,
            bal,
            desc.isNotEmpty ? desc : (type == 'income' ? 'Mutasi Masuk' : 'Mutasi Keluar'),
          );
        }
      }
    }

    // Pola D (1 kolom bertanda +/-)
    for (int i = 0; i < lines.length; i++) {
      final m = oneSignedRe.firstMatch(lines[i]);
      if (m != null) {
        final sign = m.group(2)!.trim();
        final amt = _parseMoneyToInt(m.group(3)!);
        if (amt > 0) {
          final type = sign == '+' ? 'income' : 'expense';
          final parts = [
            for (int j = 0; j < lines.length; j++)
              j == i ? (m.group(1) ?? '') : lines[j],
          ];
          final desc = _cleanDescription(parts, bankProfile);
          return _ParsedBlockRow(
            type,
            amt,
            null,
            desc.isNotEmpty ? desc : (type == 'income' ? 'Mutasi Masuk' : 'Mutasi Keluar'),
          );
        }
      }
    }

    return null;
  }

  static bool _containsAny(String haystack, List<String> needles) {
    for (final n in needles) {
      if (haystack.contains(n)) return true;
    }
    return false;
  }

  /// Parser file CSV mutasi bank / ekspor AturDana.
  static ParsedStatementResult parseCsvText(String rawText) {
    final clean = rawText.replaceAll('\uFEFF', '').trim();
    final lines = clean
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.length < 2) {
      return const ParsedStatementResult(
        sourceType: 'csv',
        bankLabel: 'File CSV',
        rows: [],
      );
    }

    // Cari baris header (bisa jadi bukan baris 0 jika ada metadata bank di atasnya)
    int headerIdx = 0;
    for (int i = 0; i < lines.length && i < 12; i++) {
      final low = lines[i].toLowerCase();
      if (RegExp(r'tanggal|date|tgl').hasMatch(low) &&
          RegExp(r'uraian|keterangan|deskripsi|description|debet|debit|kredit|credit|nominal|jumlah|amount|mutasi')
              .hasMatch(low)) {
        headerIdx = i;
        break;
      }
    }

    final headerLine = lines[headerIdx];
    final delimiter =
        ';'.allMatches(headerLine).length > ','.allMatches(headerLine).length
            ? ';'
            : ',';

    final headers = _splitCsvLine(headerLine, delimiter)
        .map((h) => h.toLowerCase().trim())
        .toList();

    int idxDate = _findHeaderIdx(headers, ['tanggal', 'date', 'tgl', 'waktu']);
    int idxDesc = _findHeaderIdx(
        headers, ['uraian', 'keterangan', 'deskripsi', 'description', 'catatan', 'memo', 'rincian']);
    int idxDebit = _findHeaderIdx(headers, ['debet', 'debit', 'keluar', 'pengeluaran']);
    int idxCredit = _findHeaderIdx(headers, ['kredit', 'credit', 'masuk', 'pemasukan']);
    int idxType = _findHeaderIdx(headers, ['tipe', 'jenis', 'type', 'd/k', 'dk', 'db/cr']);
    int idxAmount = _findHeaderIdx(headers, ['nominal', 'jumlah', 'amount', 'mutasi']);
    int idxBalance = _findHeaderIdx(headers, ['saldo', 'balance']);

    if (idxDate == -1) idxDate = 0;

    final rows = <StatementMutationRow>[];
    int? lastBalance;

    for (int i = headerIdx + 1; i < lines.length; i++) {
      final cols = _splitCsvLine(lines[i], delimiter);
      if (cols.length <= idxDate) continue;

      final dateStr = _normalizeDate(cols[idxDate]);
      if (dateStr == null) continue;

      final desc = (idxDesc != -1 &&
              idxDesc < cols.length &&
              cols[idxDesc].trim().isNotEmpty)
          ? cols[idxDesc].trim()
          : 'Mutasi CSV';

      String? type;
      int amount = 0;

      if (idxDebit != -1 || idxCredit != -1) {
        final d = (idxDebit != -1 && idxDebit < cols.length)
            ? _parseMoneyToInt(cols[idxDebit])
            : 0;
        final c = (idxCredit != -1 && idxCredit < cols.length)
            ? _parseMoneyToInt(cols[idxCredit])
            : 0;
        if (c > 0) {
          type = 'income';
          amount = c;
        } else if (d > 0) {
          type = 'expense';
          amount = d;
        }
      } else if (idxAmount != -1 && idxAmount < cols.length) {
        final rawAmt = cols[idxAmount].trim();
        final isNeg = rawAmt.startsWith('-');
        amount = _parseMoneyToInt(rawAmt);
        if (idxType != -1 && idxType < cols.length) {
          final tVal = cols[idxType].trim().toLowerCase();
          if (tVal == 'k' ||
              tVal == 'cr' ||
              tVal.contains('masuk') ||
              tVal.contains('income') ||
              tVal.contains('kredit') ||
              tVal.contains('credit')) {
            type = 'income';
          } else {
            type = 'expense';
          }
        } else {
          type = isNeg ? 'expense' : 'income';
        }
      }

      if (type == null || amount <= 0) continue;

      int? bal;
      if (idxBalance != -1 &&
          idxBalance < cols.length &&
          cols[idxBalance].trim().isNotEmpty) {
        bal = _parseMoneyToInt(cols[idxBalance]);
        lastBalance = bal;
      }

      rows.add(
        StatementMutationRow(
          date: dateStr,
          description: desc,
          type: type,
          amount: amount,
          runningBalance: bal,
        ),
      );
    }

    return ParsedStatementResult(
      sourceType: 'csv',
      bankLabel: 'Mutasi CSV',
      closingBalance: lastBalance,
      rows: rows,
    );
  }

  /// Tandai baris mutasi yang sudah tercatat di dompet (anti-duplikat 1-ke-1 per tanggal + jenis + nominal).
  static void markExistingDuplicates(
    List<StatementMutationRow> parsedRows,
    List<TransactionModel> existingAccountTxs,
  ) {
    final counts = <String, int>{};
    for (final tx in existingAccountTxs) {
      final effectiveType = tx.type == 'income' ? 'income' : 'expense';
      final key = '${tx.date}|$effectiveType|${tx.amount}';
      counts[key] = (counts[key] ?? 0) + 1;
      if (tx.type == 'transfer' && tx.adminFee > 0) {
        final feeKey = '${tx.date}|expense|${tx.adminFee}';
        counts[feeKey] = (counts[feeKey] ?? 0) + 1;
      }
    }

    for (final row in parsedRows) {
      final key = '${row.date}|${row.type}|${row.amount}';
      final available = counts[key] ?? 0;
      if (available > 0) {
        row.isDuplicate = true;
        row.selected = false;
        counts[key] = available - 1;
      } else {
        row.isDuplicate = false;
        row.selected = true;
      }
    }
  }

  /// Fase 2: Deteksi Otomatis Pindah Saldo Antar Rekening Sendiri (Cross-Bank Transfer Matcher)
  /// + Penggabungan baris biaya admin BI-Fast (Rp 2.500 / Rp 6.500) ke transaksi transfer induknya!
  static void detectCrossBankTransfersAndFees({
    required List<StatementMutationRow> parsedRows,
    required AccountModel sourceAccount,
    required List<AccountModel> allAccounts,
    required List<TransactionModel> otherAccountsTxs,
  }) {
    // Reset state deteksi sebelumnya
    for (final r in parsedRows) {
      r.pairedAdminFee = 0;
      r.suggestedTransferAccountId = null;
      r.suggestedTransferAccountName = null;
      r.importAsTransfer = false;
      r.isAbsorbedAdminFee = false;
    }

    // Layer A: Gabungkan baris biaya admin BI-Fast (Rp 2.500 / Rp 6.500) tepat setelah baris transfer keluar
    for (int i = 0; i < parsedRows.length - 1; i++) {
      final cur = parsedRows[i];
      final nxt = parsedRows[i + 1];
      if (cur.type != 'expense' || nxt.type != 'expense') continue;
      if (cur.date != nxt.date) continue;

      final isStandardFee = nxt.amount == 2500 || nxt.amount == 6500;
      if (!isStandardFee || cur.amount <= nxt.amount) continue;

      final curLow = cur.description.toLowerCase();
      final nxtLow = nxt.description.toLowerCase();
      final sameTime = cur.time != null && nxt.time != null && cur.time == nxt.time;
      final isFeeDesc = nxtLow.contains('adm bi-fast') ||
          nxtLow.contains('bi-fast') ||
          nxtLow.contains('atmstrprm') ||
          curLow == nxtLow;

      if (sameTime || isFeeDesc) {
        cur.pairedAdminFee = nxt.amount;
        nxt.isAbsorbedAdminFee = true;
        nxt.selected = false;
      }
    }

    // Layer B: Deteksi pindah saldo antar dompet milik sendiri (via nomor rekening / bank tujuan / transaksi cocok ±1 hari)
    final otherAccounts =
        allAccounts.where((a) => a.id != null && a.id != sourceAccount.id).toList();
    if (otherAccounts.isEmpty) return;

    for (final row in parsedRows) {
      if (row.isAbsorbedAdminFee || row.type != 'expense') continue;
      final descLow = row.description.toLowerCase();
      final descDigits = row.description.replaceAll(RegExp(r'\s+'), '');

      AccountModel? matchedTarget;

      // B1. Cocokkan nomor rekening dompet lain yang muncul di deskripsi (mis. BRI -> blu 001758627863, BRI -> Jago 102238053613)
      for (final other in otherAccounts) {
        final accNum = other.accountNumber.replaceAll(RegExp(r'[^0-9]'), '');
        if (accNum.length >= 6 && descDigits.contains(accNum)) {
          matchedTarget = other;
          break;
        }
      }

      // B2. Cocokkan transaksi masuk nominal sama di dompet lain dalam rentang ±1 hari
      if (matchedTarget == null) {
        final rowDt = DateTime.tryParse(row.date);
        if (rowDt != null) {
          for (final otx in otherAccountsTxs) {
            if (otx.accountId == sourceAccount.id) continue;
            if (otx.type != 'income' || otx.amount != row.amount) continue;
            final oDt = DateTime.tryParse(otx.date);
            if (oDt != null && rowDt.difference(oDt).inDays.abs() <= 1) {
              for (final a in otherAccounts) {
                if (a.id == otx.accountId) {
                  matchedTarget = a;
                  break;
                }
              }
              if (matchedTarget != null) break;
            }
          }
        }
      }

      // B3. Cocokkan transfer antar kantong / nama bank dompet lain saat nama penerima adalah pemilik sendiri
      if (matchedTarget == null &&
          (descLow.contains('transfer') || descLow.contains('trf '))) {
        for (final other in otherAccounts) {
          final nmLow = other.name.toLowerCase();
          if (nmLow.length >= 3 &&
              ((nmLow.contains('jago') && descLow.contains('jago')) ||
                  (nmLow.contains('blu') &&
                      (descLow.contains('bca digital') || descLow.contains('blusaving'))) ||
                  (nmLow.contains('bri') && descLow.contains('bank rakyat indonesia')) ||
                  (nmLow.contains('nagari') && descLow.contains('nagari')))) {
            matchedTarget = other;
            break;
          }
        }
      }

      if (matchedTarget != null) {
        row.suggestedTransferAccountId = matchedTarget.id;
        row.suggestedTransferAccountName = matchedTarget.name;
        row.importAsTransfer = !row.isDuplicate;
      }
    }
  }

  static int _findHeaderIdx(List<String> headers, List<String> keywords) {
    for (int i = 0; i < headers.length; i++) {
      for (final kw in keywords) {
        if (headers[i].contains(kw)) return i;
      }
    }
    return -1;
  }

  static List<String> _splitCsvLine(String line, String delimiter) {
    final out = <String>[];
    final buf = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (ch == delimiter && !inQuotes) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }

  static String? _normalizeDate(String raw) {
    final dp = _parseDatePrefix(raw.trim(), DateTime.now().year);
    return dp?.isoDate;
  }

  static int _parseMoneyToInt(String raw) {
    var s = raw.trim().replaceAll(RegExp(r'[^0-9.,]'), '');
    if (s.isEmpty) return 0;
    // Buang desimal 2 digit di belakang (.00, .53, ,00, ,56)
    if (RegExp(r'[.,]\d{2}$').hasMatch(s) && s.length > 3) {
      s = s.substring(0, s.length - 3);
    }
    final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  /// Mendeteksi kode QRIS / referensi bank tanpa nama merchant (mis. QRIS263307557450#9360000210124368106).
  static bool isOpaqueQrisDescription(String description) {
    final s = description.trim().toUpperCase();
    return RegExp(r'^QRIS(?:RNS)?\s*\d{6,}(?:#\d+)?(?:\s+[A-Z0-9]{4,10})?$').hasMatch(s) ||
        RegExp(r'^\d{8,}[A-Z]?(?:\s+\d{5,8})?$').hasMatch(s);
  }

  /// Saran kategori bawaan otomatis untuk merchant & pola mutasi bank Indonesia
  /// (berjalan setelah Smart Rules pengguna).
  /// Kode QRIS BRI tanpa nama toko ditandai `isOpaqueQris = true` dan otomatis diarahkan ke
  /// kategori `Lain-lain (Pengeluaran)` agar tidak mengotori kategori `Makan Harian` dan tetap bisa diimpor 1-klik.
  static void applyBuiltInCategorySuggestions({
    required List<StatementMutationRow> rows,
    required List<CategoryModel> expenseCats,
    required List<CategoryModel> incomeCats,
  }) {
    for (final row in rows) {
      final pool = row.type == 'income' ? incomeCats : expenseCats;

      if (isOpaqueQrisDescription(row.description)) {
        row.isOpaqueQris = true;
        if (row.categoryId == null) {
          final fallbackOther = _findCategoryByPattern(
            pool,
            RegExp(r'lain-?lain|other|umum'),
          );
          if (fallbackOther != null) {
            row.categoryId = fallbackOther;
            row.isAutoCategorized = true;
          }
        }
        continue;
      }
      // Jangan timpa kategori yang sudah dicocokkan oleh Smart Rules / pilihan manual pengguna
      if (row.categoryId != null) continue;

      final suggestedId = _matchCategoryByKeywords(
        descLower: row.description.toLowerCase(),
        type: row.type,
        amount: row.amount,
        categories: pool,
      );
      if (suggestedId != null) {
        row.categoryId = suggestedId;
        row.isAutoCategorized = true;
      }
    }
  }

  static int? _findCategoryByPattern(
    List<CategoryModel> categories,
    RegExp pattern,
  ) {
    for (final c in categories) {
      if (pattern.hasMatch(c.name.toLowerCase())) return c.id;
    }
    return null;
  }

  static int? _matchCategoryByKeywords({
    required String descLower,
    required String type,
    required int amount,
    required List<CategoryModel> categories,
  }) {
    int? findCat(RegExp catNamePattern) =>
        _findCategoryByPattern(categories, catNamePattern);

    if (type == 'income') {
      if (RegExp(r'salary|gaji|payroll|upah|honor|thr').hasMatch(descLower)) {
        return findCat(RegExp(r'gaji|upah|salary'));
      }
      if (RegExp(r'espj|tunjangan|insentif|bonus|komisi').hasMatch(descLower)) {
        return findCat(RegExp(r'tunjangan|insentif|bonus|komisi'));
      }
      if (RegExp(r'cashback|refund|reimburse').hasMatch(descLower)) {
        return findCat(RegExp(r'cashback|refund'));
      }
      if (RegExp(r'dividen|bunga|invest|reksadana|bagi hasil').hasMatch(descLower)) {
        return findCat(RegExp(r'dividen|invest|bunga|bagi hasil'));
      }
      if (RegExp(r'proyek|freelance|klien|invoice|omset|usaha|penjualan').hasMatch(descLower)) {
        return findCat(RegExp(r'proyek|freelance|omset|penjualan|usaha'));
      }
      if (RegExp(r'transfer\s*dari|bi-?fast\s*dari|dana\d+|ovo|gopay|shopeepay|kiriman|setor').hasMatch(descLower)) {
        return findCat(RegExp(r'tran?s?fer|kiriman|hadiah')) ??
            findCat(RegExp(r'lain-?lain'));
      }
      return findCat(RegExp(r'lain-?lain|kiriman|tran?s?fer'));
    }

    // Kategori pengeluaran spesifik satu-satu sesuai standar AturDana
    // 1. Biaya Admin Bank (dipisahkan dari Cicilan!)
    if (RegExp(r'admin\s*fee|monthly\s*fee|biaya\s*admin|biaya\s*transfer|biaya\s*bulanan').hasMatch(descLower) ||
        (RegExp(r'bi-?fast|atmstrprm').hasMatch(descLower) && amount <= 10000)) {
      return findCat(RegExp(r'admin\s*bank|biaya\s*admin|admin')) ??
          findCat(RegExp(r'cicil|tagihan|lain-?lain'));
    }
    // 2. Cicilan & Angsuran
    if (RegExp(r'spaylater|paylater|kredivo|akulaku|cicilan|angsuran|kredit|briva').hasMatch(descLower)) {
      return findCat(RegExp(r'cicil|angsuran|tagihan'));
    }
    // 3. Bensin & BBM
    if (RegExp(r'spbu|pertamina|pertalite|pertamax|bensin|bbm|shell|kinantan').hasMatch(descLower)) {
      return findCat(RegExp(r'bensin|bbm'));
    }
    // 4. Kesehatan & Obat
    if (RegExp(r'apotek|apotik|kimia farma|k24|klinik|rumah sakit|dokter|medica|medika|obat|bpjs|halodoc').hasMatch(descLower)) {
      return findCat(RegExp(r'kesehatan|sehat|obat|medis'));
    }
    // 5. Makan Harian
    if (RegExp(r'kantin|bakso|kebab|resto|warung|warteg|makan|ayam|sate|padang|mie|soto|nasi|gofood|grabfood|shopeefood|mcd|kfc|hokben|pizza|burger').hasMatch(descLower)) {
      return findCat(RegExp(r'makan'));
    }
    // 6. Jajan, Kopi & Minuman
    if (RegExp(r'kopi|coffee|cafe|kafe|chatime|mixue|kenangan|fore|starbucks|minuman|snack|roti|bakery|martabak').hasMatch(descLower)) {
      return findCat(RegExp(r'jajan|kopi|minum'));
    }
    // 7. Belanja Dapur & Sembako
    if (RegExp(r'swalayan|indomaret|alfamart|alfamidi|superindo|hypermart|pasar|sembako|grocer|sayur|buah|mart\b').hasMatch(descLower)) {
      return findCat(RegExp(r'dapur|sembako|belanja'));
    }
    // 8. Transportasi & Ojol
    if (RegExp(r'gojek|grab|maxim|parkir|tol\b|kereta|kai\b|pesawat|tiket|travel|damri').hasMatch(descLower)) {
      return findCat(RegExp(r'transport|ojol'));
    }
    // 9. Listrik, Air, Pulsa, WiFi
    if (RegExp(r'pln|listrik|token').hasMatch(descLower)) {
      return findCat(RegExp(r'listrik'));
    }
    if (RegExp(r'pdam|galon|air bersih').hasMatch(descLower)) {
      return findCat(RegExp(r'\bair\b'));
    }
    if (RegExp(r'pulsa|telkomsel|indosat|smartfren|paket data|kuota|by\.u').hasMatch(descLower)) {
      return findCat(RegExp(r'pulsa|paket|data'));
    }
    if (RegExp(r'indihome|biznet|myrepublic|firstmedia|wifi|iconnet').hasMatch(descLower)) {
      return findCat(RegExp(r'wifi|internet'));
    }
    // 10. Laundry / Kebersihan / Belanja Online / Bangunan / Transfer ke orang lain
    if (RegExp(r'laundry|londri|cuci').hasMatch(descLower)) {
      return findCat(RegExp(r'laundry|kebersihan'));
    }
    if (RegExp(r'shopee|tokopedia|lazada|blibli|tiktok\s*shop').hasMatch(descLower)) {
      return findCat(RegExp(r'belanja\s*online|pakaian'));
    }
    if (RegExp(r'toko bangunan|bangunan|perabot|kos\b|kontrak|sewa rumah').hasMatch(descLower)) {
      return findCat(RegExp(r'rumah|kos|operasional|lain-?lain'));
    }
    if (RegExp(r'transfer\s*ke|bi-?fast\s*ke|atmstrprm').hasMatch(descLower)) {
      return findCat(RegExp(r'lain-?lain|operasional'));
    }
    return findCat(RegExp(r'lain-?lain'));
  }

  /// Gabungkan beberapa hasil parse PDF/CSV sekaligus (mis. November + Desember) menjadi 1 timeline bersih.
  static ParsedStatementResult mergeMultipleStatements(
    List<ParsedStatementResult> list,
  ) {
    if (list.length == 1) return list.first;

    final seenKeys = <String>{};
    final mergedRows = <StatementMutationRow>[];
    String? accNo;
    String bankLabel = list.first.bankLabel;
    int? latestClosing;
    String latestDate = '';

    for (final st in list) {
      accNo ??= st.accountNumber;
      if (st.rows.isNotEmpty) {
        final stMaxDate = st.rows
            .map((r) => r.date)
            .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
        if (st.closingBalance != null &&
            stMaxDate.compareTo(latestDate) >= 0) {
          latestDate = stMaxDate;
          latestClosing = st.closingBalance;
        }
      } else if (st.closingBalance != null && latestClosing == null) {
        latestClosing = st.closingBalance;
      }

      for (final row in st.rows) {
        final key =
            '${row.date}|${row.time ?? ''}|${row.type}|${row.amount}|${row.description.trim().toLowerCase()}';
        if (seenKeys.add(key)) {
          mergedRows.add(row);
        }
      }
    }

    mergedRows.sort((a, b) {
      final c = a.date.compareTo(b.date);
      if (c != 0) return c;
      return (a.time ?? '').compareTo(b.time ?? '');
    });

    latestClosing ??=
        mergedRows.isNotEmpty ? mergedRows.last.runningBalance : null;
    final period = mergedRows.isNotEmpty
        ? '${mergedRows.first.date} s/d ${mergedRows.last.date} (${list.length} file)'
        : '${list.length} file';

    return ParsedStatementResult(
      sourceType: list.first.sourceType,
      bankLabel: bankLabel,
      accountNumber: accNo,
      period: period,
      openingBalance: list.first.openingBalance,
      closingBalance: latestClosing,
      rows: mergedRows,
    );
  }

  /// Deteksi penarikan tunai ATM (mis. ATMSTRPRM / TARIK TUNAI) di PDF Bank -> sarankan Transfer ke Dompet Tunai (+ admin ATM).
  static void detectAtmWithdrawalsToCash({
    required List<StatementMutationRow> parsedRows,
    required AccountModel sourceAccount,
    required List<AccountModel> allAccounts,
  }) {
    if (sourceAccount.type == 'cash') return;
    final cashAcc = allAccounts
        .where((a) => a.id != sourceAccount.id && a.type == 'cash')
        .firstOrNull;
    if (cashAcc == null) return;

    final atmRegex = RegExp(
      r'atmstrprm|tarik\s*tunai|cash\s*withdrawal|penarikan\s*atm|atm\s*wd',
      caseSensitive: false,
    );

    for (int i = 0; i < parsedRows.length; i++) {
      final row = parsedRows[i];
      if (row.type != 'expense' ||
          row.isAbsorbedAdminFee ||
          row.suggestedTransferAccountId != null) {
        continue;
      }
      if (row.amount < 20000 || !atmRegex.hasMatch(row.description)) continue;

      row.suggestedTransferAccountId = cashAcc.id;
      row.suggestedTransferAccountName = cashAcc.name;
      row.importAsTransfer = !row.isDuplicate;

      // Cek baris tepat sesudahnya apakah biaya admin tarik ATM (mis. ATMSTRPRM Rp 6.500 pada jam sama)
      if (i + 1 < parsedRows.length) {
        final next = parsedRows[i + 1];
        if (!next.isAbsorbedAdminFee &&
            next.type == 'expense' &&
            next.date == row.date &&
            next.amount > 0 &&
            next.amount <= 15000 &&
            atmRegex.hasMatch(next.description)) {
          row.pairedAdminFee += next.amount;
          next.isAbsorbedAdminFee = true;
          next.selected = false;
        }
      }
    }
  }

  /// Temukan catatan manual di HP dalam rentang tanggal PDF yang TIDAK ada di mutasi PDF bank.
  static List<TransactionModel> findManualTransactionsOutsideStatement({
    required List<StatementMutationRow> parsedRows,
    required List<TransactionModel> existingAccountTxs,
  }) {
    if (parsedRows.isEmpty) return [];

    String minDate = parsedRows.first.date;
    String maxDate = parsedRows.first.date;
    final pdfCounts = <String, int>{};

    for (final r in parsedRows) {
      if (r.date.compareTo(minDate) < 0) minDate = r.date;
      if (r.date.compareTo(maxDate) > 0) maxDate = r.date;
      final key = '${r.date}|${r.type}|${r.amount}';
      pdfCounts[key] = (pdfCounts[key] ?? 0) + 1;
    }

    final outside = <TransactionModel>[];
    for (final tx in existingAccountTxs) {
      if (tx.date.compareTo(minDate) < 0 || tx.date.compareTo(maxDate) > 0) {
        continue;
      }
      // Abaikan transaksi opname (sudah ditangani terpisah)
      final desc = tx.description.toLowerCase();
      final cat = (tx.categoryName ?? '').toLowerCase();
      if (desc.contains('[opname]') ||
          cat.contains('opname') ||
          cat.contains('selisih kas')) {
        continue;
      }
      final effectiveType = tx.type == 'income' ? 'income' : 'expense';
      final key = '${tx.date}|$effectiveType|${tx.amount}';
      final available = pdfCounts[key] ?? 0;
      if (available > 0) {
        pdfCounts[key] = available - 1;
      } else {
        outside.add(tx);
      }
    }
    return outside;
  }
}
