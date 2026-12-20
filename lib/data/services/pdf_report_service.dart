import 'dart:io';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/models.dart';
import '../../utils/rupiah_formatter.dart';
import 'finance_service.dart';
import 'local_auth_service.dart';

class PdfReportService {
  static final _brandOrange = PdfColor.fromHex('#F97316');
  static final _brandOrangeSoft = PdfColor.fromHex('#FFF7ED');
  static final _textDark = PdfColor.fromHex('#1F2937');
  static final _textMuted = PdfColor.fromHex('#6B7280');
  static final _borderLight = PdfColor.fromHex('#E5E7EB');
  static final _incomeGreen = PdfColor.fromHex('#10B981');
  static final _expenseRed = PdfColor.fromHex('#EF4444');
  static final _businessPurple = PdfColor.fromHex('#7C3AED');

  static Future<File> generateMonthlyPdf({
    required int month,
    required int year,
    required String bookType,
    required DashboardSummary summary,
    required DashboardSummary bizSummary,
    required MomTrendInfo mom,
    required List<CategoryBreakdownItem> categoryBreakdown,
    required List<AccountModel> accounts,
    required List<TargetModel> targets,
    required List<DebtReceivableModel> debts,
    required List<DebtReceivableModel> receivables,
    required List<TransactionModel> transactions,
  }) async {
    final userName = await LocalAuthService.getUserName();
    final periodLabel =
        DateFormat('MMMM yyyy', 'id_ID').format(DateTime(year, month, 1));
    final generatedAt =
        DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(DateTime.now());

    final bookLabel = switch (bookType) {
      'personal' => 'Buku Pribadi',
      'business' => 'Buku Bisnis',
      'custodial' => 'Dana Kos / Titipan',
      _ => 'Semua Buku',
    };

    pw.ThemeData? theme;
    try {
      final regData =
          await rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf');
      final boldData =
          await rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf');
      theme = pw.ThemeData.withFont(
        base: pw.Font.ttf(regData),
        bold: pw.Font.ttf(boldData),
      );
    } catch (_) {
      theme = null;
    }

    final doc = pw.Document(
      title: 'Laporan Keuangan AturDana - $periodLabel',
      author: userName,
      theme: theme,
    );

    final surplus = summary.monthIncome - summary.monthExpense;
    final savingRate = summary.monthIncome > 0
        ? (surplus / summary.monthIncome) * 100
        : 0.0;
    final bizProfit = bizSummary.monthIncome - bizSummary.monthExpense;
    final bizMargin = bizSummary.monthIncome > 0
        ? (bizProfit / bizSummary.monthIncome) * 100
        : 0.0;

    final activeDebts = debts.where((d) => d.status != 'paid').toList();
    final activeReceivables =
        receivables.where((r) => r.status != 'paid').toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => _buildHeader(
          periodLabel: periodLabel,
          bookLabel: bookLabel,
          userName: userName,
          generatedAt: generatedAt,
          isFirstPage: ctx.pageNumber == 1,
        ),
        footer: (ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _borderLight, width: 0.7),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'AturDana Mobile (Local-First) · Laporan $periodLabel',
                style: pw.TextStyle(fontSize: 8, color: _textMuted),
              ),
              pw.Text(
                'Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
                style: pw.TextStyle(fontSize: 8, color: _textMuted),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          // 1. RINGKASAN ARUS KAS & SAVING RATE
          _sectionTitle('1. Ringkasan Arus Kas & Perbandingan Bulan Lalu'),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              pw.Expanded(
                child: _kpiBox(
                  'Pemasukan',
                  RupiahFormatter.format(summary.monthIncome),
                  _momText(mom.incomeChangePct),
                  _incomeGreen,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _kpiBox(
                  'Pengeluaran',
                  RupiahFormatter.format(summary.monthExpense),
                  _momText(mom.expenseChangePct),
                  _expenseRed,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _kpiBox(
                  surplus >= 0 ? 'Surplus' : 'Defisit',
                  RupiahFormatter.format(surplus),
                  'Saving Rate: ${savingRate.toStringAsFixed(1)}%',
                  surplus >= 0 ? _incomeGreen : _expenseRed,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Rumus: Surplus/Defisit = Pemasukan - Pengeluaran. Target Saving Rate sehat >= 20%.',
            style: pw.TextStyle(fontSize: 8, color: _textMuted),
          ),
          pw.SizedBox(height: 14),

          // 2. DISTRIBUSI PENGELUARAN PER KATEGORI
          _sectionTitle('2. Distribusi Pengeluaran per Kategori'),
          pw.SizedBox(height: 6),
          if (categoryBreakdown.isEmpty)
            _emptyNote('Belum ada pengeluaran tercatat pada periode ini.')
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(color: _brandOrange),
              cellStyle: pw.TextStyle(fontSize: 9, color: _textDark),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
              },
              border: pw.TableBorder.all(color: _borderLight, width: 0.5),
              headers: ['Kategori', 'Total Pengeluaran', 'Porsi (%)'],
              data: categoryBreakdown
                  .map((c) => [
                        c.categoryName,
                        RupiahFormatter.format(c.totalAmount),
                        '${c.percentage.toStringAsFixed(1)}%',
                      ])
                  .toList(),
            ),
          pw.SizedBox(height: 14),

          // 3. SKOR KESEHATAN KEUANGAN
          _sectionTitle('3. Skor Kesehatan Keuangan'),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _brandOrangeSoft,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _brandOrange, width: 0.8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      summary.healthScore.label,
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: _textDark,
                      ),
                    ),
                    pw.Text(
                      '${summary.healthScore.score} / 100',
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: _brandOrange,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  summary.healthScore.breakdown,
                  style: pw.TextStyle(fontSize: 8.5, color: _textDark),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // 4. NERACA DOMPET & KEKAYAAN BERSIH
          _sectionTitle('4. Neraca Dompet & Kekayaan Bersih'),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _borderLight),
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'Kekayaan Bersih (Net Worth)',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      RupiahFormatter.format(summary.netWorth),
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: _brandOrange,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'Rumus: Aset (${RupiahFormatter.format(summary.totalAssets)}) + Piutang (${RupiahFormatter.format(summary.totalReceivableRemaining)}) - Hutang (${RupiahFormatter.format(summary.totalDebtRemaining)}).',
                  style: pw.TextStyle(fontSize: 8, color: _textMuted),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 6),
          if (accounts.isEmpty)
            _emptyNote('Belum ada dompet pada filter ini.')
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(color: _textDark),
              cellStyle: pw.TextStyle(fontSize: 8.5, color: _textDark),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
              border: pw.TableBorder.all(color: _borderLight, width: 0.5),
              headers: ['Nama Dompet', 'Peran', 'Saldo Ditahan', 'Saldo Total'],
              data: accounts
                  .map((a) => [
                        a.name,
                        a.walletRoleLabel,
                        RupiahFormatter.format(a.heldBalance),
                        RupiahFormatter.format(a.balance),
                      ])
                  .toList(),
            ),
          pw.SizedBox(height: 14),

          // 5. PROGRES TARGET TABUNGAN & DANA DARURAT
          _sectionTitle('5. Progres Target Tabungan & Dana Darurat'),
          pw.SizedBox(height: 6),
          if (targets.isEmpty)
            _emptyNote('Belum ada target tabungan / dana darurat.')
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(color: _brandOrange),
              cellStyle: pw.TextStyle(fontSize: 8.5, color: _textDark),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
              border: pw.TableBorder.all(color: _borderLight, width: 0.5),
              headers: ['Nama Pos / Target', 'Terkumpul', 'Target', 'Progres'],
              data: targets
                  .map((t) => [
                        t.name,
                        RupiahFormatter.format(t.currentAmount),
                        RupiahFormatter.format(t.targetAmount),
                        '${(t.progress * 100).round()}%',
                      ])
                  .toList(),
            ),
          pw.SizedBox(height: 14),

          // 6. RINGKASAN HUTANG & PIUTANG
          _sectionTitle('6. Ringkasan Hutang & Piutang'),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              pw.Expanded(
                child: _kpiBox(
                  'Sisa Hutang (${activeDebts.length} aktif)',
                  RupiahFormatter.format(summary.totalDebtRemaining),
                  'Kewajiban belum lunas',
                  _expenseRed,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _kpiBox(
                  'Sisa Piutang (${activeReceivables.length} aktif)',
                  RupiahFormatter.format(summary.totalReceivableRemaining),
                  'Hak tagih belum lunas',
                  _incomeGreen,
                ),
              ),
            ],
          ),
          if (activeDebts.isNotEmpty || activeReceivables.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(color: _textDark),
              cellStyle: pw.TextStyle(fontSize: 8.5, color: _textDark),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
              border: pw.TableBorder.all(color: _borderLight, width: 0.5),
              headers: ['Jenis', 'Pihak / Catatan', 'Sisa', 'Jatuh Tempo'],
              data: [
                ...activeDebts.map((d) => [
                      'Hutang',
                      d.personName,
                      RupiahFormatter.format(d.remainingAmount),
                      d.dueDate ?? '-',
                    ]),
                ...activeReceivables.map((r) => [
                      'Piutang',
                      r.personName,
                      RupiahFormatter.format(r.remainingAmount),
                      r.dueDate ?? '-',
                    ]),
              ],
            ),
          ],
          pw.SizedBox(height: 14),

          // 7. BUKU BISNIS & DAFTAR TRANSAKSI
          _sectionTitle('7. Buku Bisnis & Daftar Transaksi ($periodLabel)'),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _businessPurple, width: 0.8),
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Laba Bersih Buku Bisnis',
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _businessPurple,
                      ),
                    ),
                    pw.Text(
                      'Omset ${RupiahFormatter.format(bizSummary.monthIncome)} - Biaya ${RupiahFormatter.format(bizSummary.monthExpense)} (Margin ${bizMargin.toStringAsFixed(1)}%)',
                      style: pw.TextStyle(fontSize: 8, color: _textMuted),
                    ),
                  ],
                ),
                pw.Text(
                  RupiahFormatter.format(bizProfit),
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: bizProfit >= 0 ? _incomeGreen : _expenseRed,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          if (transactions.isEmpty)
            _emptyNote('Belum ada transaksi pada periode $periodLabel.')
          else ...[
            pw.Text(
              'Daftar Transaksi (${transactions.length > 100 ? "100 terbaru dari ${transactions.length}" : "${transactions.length} transaksi"}):',
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: _textDark,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(color: _brandOrange),
              cellStyle: pw.TextStyle(fontSize: 8, color: _textDark),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerLeft,
                4: pw.Alignment.centerRight,
              },
              border: pw.TableBorder.all(color: _borderLight, width: 0.4),
              headers: ['Tanggal', 'Jenis', 'Kategori / Ket.', 'Dompet', 'Nominal'],
              data: transactions.take(100).map((t) {
                final typeLabel = switch (t.type) {
                  'income' => 'Masuk',
                  'expense' => 'Keluar',
                  _ => 'Transfer',
                };
                final desc = t.description.isNotEmpty
                    ? '${t.categoryName ?? '-'} · ${t.description}'
                    : (t.categoryName ?? '-');
                final sign = t.type == 'income'
                    ? '+'
                    : (t.type == 'expense' ? '-' : '');
                return [
                  t.date,
                  typeLabel,
                  desc.length > 36 ? '${desc.substring(0, 36)}...' : desc,
                  t.accountName ?? '-',
                  '$sign${RupiahFormatter.format(t.amount)}',
                ];
              }).toList(),
            ),
          ],
        ],
      ),
    );

    final dir = await getApplicationDocumentsDirectory();
    final reportDir = Directory('${dir.path}/AturDana_Reports');
    if (!await reportDir.exists()) {
      await reportDir.create(recursive: true);
    }
    final safeMonth = month.toString().padLeft(2, '0');
    final file = File(
      '${reportDir.path}/laporan_aturdana_${year}_${safeMonth}_$bookType.pdf',
    );
    await file.writeAsBytes(await doc.save());
    return file;
  }

  static pw.Widget _buildHeader({
    required String periodLabel,
    required String bookLabel,
    required String userName,
    required String generatedAt,
    required bool isFirstPage,
  }) {
    if (!isFirstPage) {
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 10),
        padding: const pw.EdgeInsets.only(bottom: 4),
        decoration: pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: _borderLight, width: 0.7),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'ATURDANA · Laporan Keuangan ($periodLabel)',
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: _brandOrange,
              ),
            ),
            pw.Text(
              bookLabel,
              style: pw.TextStyle(fontSize: 8.5, color: _textMuted),
            ),
          ],
        ),
      );
    }

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _brandOrange,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'ATURDANA',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                  letterSpacing: 1.2,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Laporan Keuangan Komprehensif (7-Bagian)',
                style: pw.TextStyle(
                  fontSize: 10,
                  color: PdfColors.white,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Periode: $periodLabel  |  Filter: $bookLabel',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  color: PdfColors.white,
                ),
              ),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                userName,
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Dicetak: $generatedAt',
                style: pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _sectionTitle(String title) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.only(bottom: 3),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: _brandOrange, width: 1.2),
        ),
      ),
      child: pw.Text(
        title,
        style: pw.TextStyle(
          fontSize: 10.5,
          fontWeight: pw.FontWeight.bold,
          color: _textDark,
        ),
      ),
    );
  }

  static pw.Widget _kpiBox(
    String label,
    String value,
    String subtext,
    PdfColor accent,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _borderLight, width: 0.7),
        borderRadius: pw.BorderRadius.circular(5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 8, color: _textMuted)),
          pw.SizedBox(height: 3),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(subtext, style: pw.TextStyle(fontSize: 7.5, color: _textMuted)),
        ],
      ),
    );
  }

  static pw.Widget _emptyNote(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(fontSize: 8.5, color: _textMuted),
    );
  }

  static String _momText(double? pct) {
    if (pct == null) return 'vs bulan lalu: -';
    final sign = pct >= 0 ? '+' : '';
    return 'vs bulan lalu: $sign${pct.toStringAsFixed(1)}%';
  }
}
