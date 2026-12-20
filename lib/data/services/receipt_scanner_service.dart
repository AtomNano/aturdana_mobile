import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import '../../theme/app_theme.dart';

class ScannedReceiptResult {
  final int? amount;
  final DateTime? date;
  final String? description;
  final String rawText;
  final String? imagePath;

  const ScannedReceiptResult({
    this.amount,
    this.date,
    this.description,
    required this.rawText,
    this.imagePath,
  });

  bool get hasAnyField =>
      (amount != null && amount! > 0) ||
      date != null ||
      (description != null && description!.isNotEmpty);
}

class ReceiptScannerService {
  static final ImagePicker _picker = ImagePicker();

  /// Menampilkan pilihan Kamera / Galeri lalu menjalankan OCR offline (ML Kit).
  static Future<ScannedReceiptResult?> pickSourceAndScan(
    BuildContext context,
  ) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        decoration: BoxDecoration(
          color: AppColors.cardBg(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.cardBorder(ctx),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.orangeSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.document_scanner_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scan Struk Belanja (Offline)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.titleText(ctx),
                        ),
                      ),
                      Text(
                        'Diproses langsung di HP tanpa internet & tidak otomatis tersimpan.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.mutedText(ctx),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _SourceChoiceCard(
                    icon: Icons.camera_alt_rounded,
                    title: 'Kamera',
                    subtitle: 'Foto struk langsung',
                    color: AppColors.primary,
                    onTap: () => Navigator.pop(ctx, ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SourceChoiceCard(
                    icon: Icons.photo_library_rounded,
                    title: 'Galeri / Screenshot',
                    subtitle: 'Struk / mutasi M-Banking',
                    color: AppColors.transfer,
                    onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (source == null) return null;
    return scanFromSource(source);
  }

  /// Mengambil gambar dari Kamera/Galeri dan membaca teks via Google ML Kit offline.
  static Future<ScannedReceiptResult?> scanFromSource(
    ImageSource source,
  ) async {
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 90,
      maxWidth: 1800,
    );
    if (picked == null) return null;

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(picked.path);
      final recognized = await recognizer.processImage(inputImage);
      return parseReceiptText(recognized.text, imagePath: picked.path);
    } finally {
      await recognizer.close();
    }
  }

  /// Parser teks struk Indonesia (pure Dart, mudah diuji unit test).
  static ScannedReceiptResult parseReceiptText(
    String rawText, {
    String? imagePath,
  }) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final amount = _extractTotalAmount(lines);
    final date = _extractDate(rawText);
    final merchant = _extractMerchant(lines);

    return ScannedReceiptResult(
      amount: amount,
      date: date,
      description: merchant,
      rawText: rawText,
      imagePath: imagePath,
    );
  }

  static int? _extractTotalAmount(List<String> lines) {
    // Prioritas 1: baris dengan kata kunci total pembayaran
    final highPriority = RegExp(
      r'\b(GRAND\s*TOTAL|TOTAL\s*BAYAR|TOTAL\s*BELANJA|TOTAL\s*TAGIHAN|JUMLAH\s*BAYAR|TOTAL\s*TRANSAKSI|NOMINAL|TOTAL\s*HARGA)\b',
      caseSensitive: false,
    );
    final mediumPriority = RegExp(
      r'\b(TOTAL|JUMLAH|TAGIHAN|BAYAR|AMOUNT|SUB\s*TOTAL)\b',
      caseSensitive: false,
    );
    final ignoreLine = RegExp(
      r'\b(KEMBALI|CHANGE|TUNAI|CASH|DISKON|POTONGAN|PPN|PAJAK|QTY|ITEM)\b',
      caseSensitive: false,
    );

    int? bestHigh;
    int? bestMedium;
    final allCandidates = <int>[];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final numsOnLine = _extractAmountsFromLine(line);
      allCandidates.addAll(numsOnLine);

      // Cek juga baris berikutnya kalau nominal turun ke bawah label "TOTAL"
      final combinedNums = [...numsOnLine];
      if (combinedNums.isEmpty && i + 1 < lines.length) {
        combinedNums.addAll(_extractAmountsFromLine(lines[i + 1]));
      }

      if (combinedNums.isEmpty) continue;

      if (highPriority.hasMatch(line)) {
        final maxVal = combinedNums.reduce((a, b) => a > b ? a : b);
        if (bestHigh == null || maxVal > bestHigh) bestHigh = maxVal;
      } else if (mediumPriority.hasMatch(line) && !ignoreLine.hasMatch(line)) {
        final maxVal = combinedNums.reduce((a, b) => a > b ? a : b);
        if (bestMedium == null || maxVal > bestMedium) bestMedium = maxVal;
      }
    }

    if (bestHigh != null) return bestHigh;
    if (bestMedium != null) return bestMedium;
    if (allCandidates.isNotEmpty) {
      allCandidates.sort();
      return allCandidates.last;
    }
    return null;
  }

  static List<int> _extractAmountsFromLine(String line) {
    final results = <int>[];
    // Tangkap pola seperti: Rp 45.000, Rp125.500,00, 45.000, 45,000, 150000
    final regex = RegExp(
      r'(?:Rp\.?\s*|IDR\s*)?(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d{4,9})',
      caseSensitive: false,
    );

    for (final m in regex.allMatches(line)) {
      var token = m.group(1) ?? '';
      if (token.isEmpty) continue;

      // Buang sen desimal di akhir (,00 atau .00) jika panjang cukup
      if (RegExp(r'[.,]\d{2}$').hasMatch(token) && token.length > 4) {
        token = token.substring(0, token.length - 3);
      }

      final digitsOnly = token.replaceAll(RegExp(r'[^0-9]'), '');
      final val = int.tryParse(digitsOnly);
      if (val == null) continue;

      // Filter angka tidak masuk akal (kode barang / no HP / tahun 2026)
      if (val >= 500 && val <= 500000000) {
        // Hindari menangkap angka tahun seperti 2024, 2025, 2026, 2027 jika berdiri sendiri tanpa pemisah
        if (val >= 1990 && val <= 2099 && !m.group(0)!.contains('.') && !m.group(0)!.contains(',')) {
          continue;
        }
        results.add(val);
      }
    }
    return results;
  }

  static DateTime? _extractDate(String text) {
    // Format YYYY-MM-DD
    final iso = RegExp(r'\b(20\d{2})[-/.](0?[1-9]|1[0-2])[-/.](0?[1-9]|[12]\d|3[01])\b')
        .firstMatch(text);
    if (iso != null) {
      final y = int.tryParse(iso.group(1)!);
      final m = int.tryParse(iso.group(2)!);
      final d = int.tryParse(iso.group(3)!);
      if (y != null && m != null && d != null) {
        return _safeDate(y, m, d);
      }
    }

    // Format DD/MM/YYYY atau DD-MM-YYYY atau DD.MM.YY
    final dmy = RegExp(
      r'\b(0?[1-9]|[12]\d|3[01])[-/.](0?[1-9]|1[0-2])[-/.](20\d{2}|\d{2})\b',
    ).firstMatch(text);
    if (dmy != null) {
      final d = int.tryParse(dmy.group(1)!);
      final m = int.tryParse(dmy.group(2)!);
      var y = int.tryParse(dmy.group(3)!);
      if (y != null && y < 100) y += 2000;
      if (y != null && m != null && d != null) {
        return _safeDate(y, m, d);
      }
    }

    // Format DD MMM YYYY (Indonesia / Inggris)
    final months = <String, int>{
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'may': 5,
      'jun': 6, 'jul': 7, 'agu': 8, 'ags': 8, 'aug': 8, 'sep': 9,
      'okt': 10, 'oct': 10, 'nov': 11, 'des': 12, 'dec': 12,
    };
    final dMyWord = RegExp(
      r'\b(0?[1-9]|[12]\d|3[01])\s+([A-Za-z]{3,9})\s+(20\d{2})\b',
    ).firstMatch(text);
    if (dMyWord != null) {
      final d = int.tryParse(dMyWord.group(1)!);
      final mKey = dMyWord.group(2)!.toLowerCase().substring(0, 3);
      final m = months[mKey];
      final y = int.tryParse(dMyWord.group(3)!);
      if (y != null && m != null && d != null) {
        return _safeDate(y, m, d);
      }
    }

    return null;
  }

  static DateTime? _safeDate(int y, int m, int d) {
    if (y < 2000 || y > 2099 || m < 1 || m > 12 || d < 1 || d > 31) {
      return null;
    }
    return DateTime(y, m, d);
  }

  static String? _extractMerchant(List<String> lines) {
    final skip = RegExp(
      r'^(STRUK|RECEIPT|INVOICE|NOTA|BUKTI|TANGGAL|DATE|KASIR|CASHIER|TELP|HP|JL\.|JALAN|NPWP|TERIMA\s*KASIH|NO\.|REF)',
      caseSensitive: false,
    );
    for (final raw in lines.take(6)) {
      final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (clean.length < 3) continue;
      if (skip.hasMatch(clean)) continue;
      // Harus punya minimal 3 huruf alfabet (bukan nomor/kode/tanggal)
      final letters = RegExp(r'[A-Za-z]').allMatches(clean).length;
      if (letters < 3) continue;
      return clean.length > 40 ? clean.substring(0, 40) : clean;
    }
    return null;
  }
}

class _SourceChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _SourceChoiceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.titleText(context),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.mutedText(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
