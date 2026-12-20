import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';

/// Komponen input nominal uang wajib AturDana (Light & Dark Mode):
/// - Prefix "Rp" oranye lembut khas AturDana
/// - Keyboard angka (TextInputType.number)
/// - Format titik ribuan otomatis real-time (100.000, 1.500.000)
/// - Konfirmasi skala nominal di bawah input: "Rp 150.000 (150 Ribu)"
class RupiahInputField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? hintText;
  final ValueChanged<int>? onChangedValue;
  final String? Function(int value)? validator;
  final bool autofocus;

  const RupiahInputField({
    super.key,
    required this.controller,
    required this.label,
    this.hintText,
    this.onChangedValue,
    this.validator,
    this.autofocus = false,
  });

  @override
  State<RupiahInputField> createState() => _RupiahInputFieldState();
}

class _RupiahInputFieldState extends State<RupiahInputField> {
  int _currentValue = 0;

  @override
  void initState() {
    super.initState();
    _currentValue = RupiahFormatter.parseInt(widget.controller.text);
    widget.controller.addListener(_handleChange);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleChange);
    super.dispose();
  }

  void _handleChange() {
    final parsed = RupiahFormatter.parseInt(widget.controller.text);
    if (parsed != _currentValue) {
      setState(() => _currentValue = parsed);
      widget.onChangedValue?.call(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.bodyText(context),
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: widget.controller,
          autofocus: widget.autofocus,
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.titleText(context),
          ),
          decoration: InputDecoration(
            hintText: widget.hintText ?? '0',
            prefixIcon: Container(
              width: 48,
              alignment: Alignment.center,
              margin: const EdgeInsets.only(right: 8),
              decoration: const BoxDecoration(
                color: AppColors.orangeSoft,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(13),
                ),
              ),
              child: const Text(
                'Rp',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
          validator: (_) {
            final v = RupiahFormatter.parseInt(widget.controller.text);
            return widget.validator?.call(v);
          },
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(
              Icons.verified_outlined,
              size: 14,
              color: AppColors.primary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                _currentValue == 0
                    ? 'Ketik angka nominal (pemisah ribuan otomatis)'
                    : 'Konfirmasi: ${RupiahFormatter.formatWithScale(_currentValue)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight:
                      _currentValue == 0 ? FontWeight.w400 : FontWeight.w700,
                  color: _currentValue == 0
                      ? AppColors.mutedText(context)
                      : AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
