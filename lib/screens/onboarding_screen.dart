import 'package:flutter/material.dart';
import '../data/services/finance_service.dart';
import '../data/services/local_auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/rupiah_input_field.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onCompleted;

  const OnboardingScreen({super.key, required this.onCompleted});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _walletNameCtrl = TextEditingController(text: 'Dompet Tunai');
  final _walletBalanceCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _enablePin = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _walletNameCtrl.dispose();
    _walletBalanceCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await LocalAuthService.saveProfile(
        name: _nameCtrl.text.trim(),
        pin: _enablePin ? _pinCtrl.text.trim() : null,
      );

      final existingAccounts = await FinanceService.instance.getAccounts();
      if (existingAccounts.isEmpty && _walletNameCtrl.text.trim().isNotEmpty) {
        final initialBalance = RupiahFormatter.parseInt(_walletBalanceCtrl.text);
        await FinanceService.instance.createAccount(
          name: _walletNameCtrl.text.trim(),
          type: 'cash',
          walletRole: 'operational',
          bookType: 'personal',
          initialBalance: initialBalance,
        );
      }

      if (mounted) widget.onCompleted();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 36,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Selamat Datang di AturDana',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '100% lokal & offline di HP Anda. Tanpa login Google, tanpa kuota, data tetap sepenuhnya milik Anda.',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Nama Profil Lokal',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'Contoh: Luthfi',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Masukkan nama Anda'
                      : null,
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Dompet Pertama Anda',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Anda bisa menambah rekening bank / e-wallet lain kapan saja nanti.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _walletNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama Dompet',
                          hintText: 'Contoh: Dompet Tunai / BCA / SeaBank',
                        ),
                      ),
                      const SizedBox(height: 12),
                      RupiahInputField(
                        controller: _walletBalanceCtrl,
                        label: 'Saldo Awal Saat Ini (Opsional)',
                        hintText: '0',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Aktifkan Kunci PIN Lokal (6 Digit)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Menjaga privasi data keuangan saat HP dibuka orang lain',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: _enablePin,
                  onChanged: (v) => setState(() => _enablePin = v),
                ),
                if (_enablePin) ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _pinCtrl,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Buat PIN 6 Digit',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: (v) {
                      if (!_enablePin) return null;
                      if (v == null || v.length != 6) {
                        return 'PIN harus tepat 6 digit angka';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.arrow_forward_rounded),
                  label: Text(_saving ? 'Menyiapkan...' : 'Mulai Gunakan AturDana'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
