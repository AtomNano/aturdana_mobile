import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class RupiahFormatter {
  static final NumberFormat _numberFormat = NumberFormat('#,##0', 'id_ID');

  /// Format angka menjadi "Rp 1.500.000" atau "-Rp 50.000"
  static String format(num value, {bool withPrefix = true}) {
    final isNeg = value < 0;
    final absVal = value.abs().round();
    final formatted = _numberFormat.format(absVal).replaceAll(',', '.');
    if (!withPrefix) {
      return isNeg ? '-$formatted' : formatted;
    }
    return isNeg ? '-Rp $formatted' : 'Rp $formatted';
  }

  /// Format angka ringkas untuk konfirmasi skala:
  /// contoh: 100000 -> "Rp 100.000 (100 Ribu)"
  ///         1500000 -> "Rp 1.500.000 (1,5 Juta)"
  static String formatWithScale(num value) {
    final absVal = value.abs().round();
    if (absVal == 0) return 'Rp 0';
    final base = format(absVal);
    final scale = describeScale(absVal);
    if (scale.isEmpty) return base;
    return '$base ($scale)';
  }

  static String describeScale(int absVal) {
    if (absVal >= 1000000000000) {
      return '${_trimDecimal(absVal / 1000000000000)} Triliun';
    }
    if (absVal >= 1000000000) {
      return '${_trimDecimal(absVal / 1000000000)} Miliar';
    }
    if (absVal >= 1000000) {
      return '${_trimDecimal(absVal / 1000000)} Juta';
    }
    if (absVal >= 1000) {
      return '${_trimDecimal(absVal / 1000)} Ribu';
    }
    return '$absVal Rupiah';
  }

  static String _trimDecimal(double val) {
    final fixed = val.toStringAsFixed(2);
    final trimmed = fixed
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
    return trimmed.replaceAll('.', ',');
  }

  /// Sanitasi teks berformat ("1.500.000" / "Rp 150.000") menjadi int bersih
  static int parseInt(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }
}

/// TextInputFormatter real-time untuk input Rupiah dengan pemisah titik ribuan.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    // Batas wajar 15 digit (ratusan triliun) agar tidak overflow int64
    final clipped = digits.length > 15 ? digits.substring(0, 15) : digits;
    final parsed = int.tryParse(clipped) ?? 0;
    final formatted = RupiahFormatter.format(parsed, withPrefix: false);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
