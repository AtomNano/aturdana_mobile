import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/models.dart';

class PdfPasswordRequiredException implements Exception {
  final String message;
  const PdfPasswordRequiredException([
    this.message = 'File PDF terkunci password. Masukkan password PDF e-Statement Anda.',
  ]);
  @override
  String toString() => message;
}

class StatementMutationRow {
  final String date; // YYYY-MM-DD
  final String? time; // HH:MM:SS
  final String description;
  final String type; // expense | income
  final int amount;
  final int? runningBalance;
  bool isDuplicate;
  bool selected;
  int? categoryId;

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

class StatementParserService {
  /// Ekstrak teks dari PDF (mendukung PDF terkunci password) lalu parse mutasinya.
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
      final buffer = StringBuffer();
      for (int i = 0; i < doc.pages.count; i++) {
        buffer.writeln(extractor.extractText(startPageIndex: i, endPageIndex: i));
      }
      return parseStatementText(buffer.toString(), sourceType: 'pdf');
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('password') || msg.contains('encrypted') || msg.contains('security')) {
        throw const PdfPasswordRequiredException();
      }
      rethrow;
    } finally {
      doc?.dispose();
    }
  }

  /// Parser teks e-Statement bank Indonesia (khususnya BRI/BRImo + format tabel Debet/Kredit/Saldo).
  static ParsedStatementResult parseStatementText(
    String rawText, {
    String sourceType = 'pdf',
  }) {
    final upper = rawText.toUpperCase();
    String bankLabel = 'e-Statement Bank';
    if (upper.contains('BRIMO') || upper.contains('BRITAMA') || upper.contains('BRI')) {
      bankLabel = 'BRI / BRImo';
    } else if (upper.contains('BANK NAGARI') || upper.contains('NAGARI')) {
      bankLabel = 'Bank Nagari';
    } else if (upper.contains('BCA') || upper.contains('CENTRAL ASIA')) {
      bankLabel = 'BCA';
    } else if (upper.contains('MANDIRI') || upper.contains('LIVIN')) {
      bankLabel = 'Bank Mandiri';
    } else if (upper.contains('BNI')) {
      bankLabel = 'BNI';
    } else if (upper.contains('BSI') || upper.contains('SYARIAH INDONESIA')) {
      bankLabel = 'BSI';
    } else if (upper.contains('SEABANK')) {
      bankLabel = 'SeaBank';
    }

    final accMatch = RegExp(
      r'(?:No\.?\s*Rekening|Account\s*No)[^\d]*(\d{8,20})',
      caseSensitive: false,
    ).firstMatch(rawText);
    final periodMatch = RegExp(
      r'(?:Periode\s*Transaksi|Transaction\s*Period)[^\d]*(\d{2}/\d{2}/\d{2,4}\s*[-–]\s*\d{2}/\d{2}/\d{2,4})',
      caseSensitive: false,
    ).firstMatch(rawText);

    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    // Gabungkan baris transaksi multi-baris yang dimulai dengan tanggal (DD/MM/YY HH:MM:SS atau DD/MM/YYYY)
    final rowStartRegex = RegExp(r'^(\d{2}/\d{2}/\d{2,4})(?:\s+(\d{2}:\d{2}:\d{2}))?\s+(.*)$');
    final stopBlockRegex = RegExp(
      r'^(Saldo Awal|Opening Balance|Created By|Halaman \d|Page \d|LAPORAN TRANSAKSI|STATEMENT OF|Tanggal Transaksi|Transaction Date|MFNPD|Terbilang|Kepada Yth)',
      caseSensitive: false,
    );

    final blocks = <String>[];
    String? current;
    for (final line in lines) {
      if (rowStartRegex.hasMatch(line)) {
        if (current != null) blocks.add(current);
        current = line;
      } else if (stopBlockRegex.hasMatch(line)) {
        if (current != null) {
          blocks.add(current);
          current = null;
        }
      } else if (current != null) {
        current = '$current $line';
      }
    }
    if (current != null) blocks.add(current);

    final parsedRows = <StatementMutationRow>[];
    // Pola 3 nominal di akhir baris: Debet Kredit Saldo (mis. 7,000.00 0.00 1,469,717.00)
    final threeMoneyRegex = RegExp(
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2}|(?:\d{1,3}(?:\.\d{3})+|\d+),\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2}|(?:\d{1,3}(?:\.\d{3})+|\d+),\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2}|(?:\d{1,3}(?:\.\d{3})+|\d+),\d{2})\s*$',
    );

    for (final block in blocks) {
      final dm = rowStartRegex.firstMatch(block);
      if (dm == null) continue;
      final dateStr = _normalizeDate(dm.group(1)!);
      if (dateStr == null) continue;
      final timeStr = dm.group(2);
      final rest = dm.group(3) ?? '';

      final mm = threeMoneyRegex.firstMatch(rest);
      if (mm == null) continue;

      final debit = _parseMoneyToInt(mm.group(1)!);
      final credit = _parseMoneyToInt(mm.group(2)!);
      final balance = _parseMoneyToInt(mm.group(3)!);

      if (debit == 0 && credit == 0) continue;

      var desc = rest.substring(0, mm.start).trim();
      // Bersihkan Teller / User ID di akhir deskripsi BRImo (mis. 8888105, 0271891, CMSPYRL)
      desc = desc.replaceFirst(RegExp(r'\s+(?:\d{6,8}|[A-Z]{5,9})\s*$'), '').trim();
      if (desc.isEmpty) desc = 'Mutasi $bankLabel';

      parsedRows.add(
        StatementMutationRow(
          date: dateStr,
          time: timeStr,
          description: desc,
          type: credit > 0 ? 'income' : 'expense',
          amount: credit > 0 ? credit : debit,
          runningBalance: balance,
        ),
      );
    }

    // Ambil ringkasan Saldo Awal / Total Debet / Total Kredit / Saldo Akhir di halaman terakhir
    int? openingBal;
    int? totalDebit;
    int? totalCredit;
    int? closingBal;

    final fourMoneyRegex = RegExp(
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})\s+'
      r'((?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})',
    );
    final summaryIdx = lines.lastIndexWhere(
      (l) => l.toLowerCase().contains('saldo akhir') || l.toLowerCase().contains('closing balance'),
    );
    if (summaryIdx != -1) {
      for (int i = summaryIdx; i < lines.length && i <= summaryIdx + 5; i++) {
        final fm = fourMoneyRegex.firstMatch(lines[i]);
        if (fm != null) {
          openingBal = _parseMoneyToInt(fm.group(1)!);
          totalDebit = _parseMoneyToInt(fm.group(2)!);
          totalCredit = _parseMoneyToInt(fm.group(3)!);
          closingBal = _parseMoneyToInt(fm.group(4)!);
          break;
        }
      }
    }

    closingBal ??= parsedRows.isNotEmpty ? parsedRows.last.runningBalance : null;

    return ParsedStatementResult(
      sourceType: sourceType,
      bankLabel: bankLabel,
      accountNumber: accMatch?.group(1),
      period: periodMatch?.group(1),
      openingBalance: openingBal,
      closingBalance: closingBal,
      totalDebit: totalDebit,
      totalCredit: totalCredit,
      rows: parsedRows,
    );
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

    // Deteksi pemisah kolom (, atau ;)
    final headerLine = lines.first;
    final delimiter = ';'.allMatches(headerLine).length > ','.allMatches(headerLine).length
        ? ';'
        : ',';

    final headers = _splitCsvLine(headerLine, delimiter)
        .map((h) => h.toLowerCase().trim())
        .toList();

    int idxDate = _findHeaderIdx(headers, ['tanggal', 'date', 'tgl', 'waktu']);
    int idxDesc = _findHeaderIdx(headers, ['uraian', 'keterangan', 'deskripsi', 'description', 'catatan', 'memo']);
    int idxDebit = _findHeaderIdx(headers, ['debet', 'debit', 'keluar', 'pengeluaran']);
    int idxCredit = _findHeaderIdx(headers, ['kredit', 'credit', 'masuk', 'pemasukan']);
    int idxType = _findHeaderIdx(headers, ['tipe', 'jenis', 'type']);
    int idxAmount = _findHeaderIdx(headers, ['nominal', 'jumlah', 'amount', 'mutasi']);
    int idxBalance = _findHeaderIdx(headers, ['saldo', 'balance']);

    if (idxDate == -1) idxDate = 0;

    final rows = <StatementMutationRow>[];
    int? lastBalance;

    for (int i = 1; i < lines.length; i++) {
      final cols = _splitCsvLine(lines[i], delimiter);
      if (cols.length <= idxDate) continue;

      final dateStr = _normalizeDate(cols[idxDate]);
      if (dateStr == null) continue;

      final desc = (idxDesc != -1 && idxDesc < cols.length && cols[idxDesc].trim().isNotEmpty)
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
          final tVal = cols[idxType].toLowerCase();
          if (tVal.contains('masuk') || tVal.contains('income') || tVal.contains('kredit') || tVal.contains('cr')) {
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
      if (idxBalance != -1 && idxBalance < cols.length && cols[idxBalance].trim().isNotEmpty) {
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
      // Untuk transfer keluar dari dompet ini, di mutasi bank muncul sebagai Debet (expense)
      final effectiveType = tx.type == 'income' ? 'income' : 'expense';
      final key = '${tx.date}|$effectiveType|${tx.amount}';
      counts[key] = (counts[key] ?? 0) + 1;
      // Juga cek admin fee transfer yang sering muncul sebagai baris Debet terpisah (mis. Rp 2.500 BI-Fast)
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
    final s = raw.trim().split(' ').first;
    // YYYY-MM-DD
    final iso = RegExp(r'^(20\d{2})[-/.](0?[1-9]|1[0-2])[-/.](0?[1-9]|[12]\d|3[01])$').firstMatch(s);
    if (iso != null) {
      return '${iso.group(1)}-${iso.group(2)!.padLeft(2, '0')}-${iso.group(3)!.padLeft(2, '0')}';
    }
    // DD/MM/YY atau DD/MM/YYYY
    final dmy = RegExp(r'^(0?[1-9]|[12]\d|3[01])[-/.](0?[1-9]|1[0-2])[-/.](20\d{2}|\d{2})$').firstMatch(s);
    if (dmy != null) {
      var y = int.parse(dmy.group(3)!);
      if (y < 100) y += 2000;
      return '$y-${dmy.group(2)!.padLeft(2, '0')}-${dmy.group(1)!.padLeft(2, '0')}';
    }
    return null;
  }

  static int _parseMoneyToInt(String raw) {
    var s = raw.trim().replaceAll(RegExp(r'[^0-9.,]'), '');
    if (s.isEmpty) return 0;
    // Buang desimal 2 digit di belakang (.00 atau ,00)
    if (RegExp(r'[.,]\d{2}$').hasMatch(s) && s.length > 3) {
      s = s.substring(0, s.length - 3);
    }
    final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }
}
