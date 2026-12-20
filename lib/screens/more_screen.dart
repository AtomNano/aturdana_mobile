import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/services/finance_service.dart';
import '../data/services/local_auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import 'debts_screen.dart';
import 'reports_screen.dart';
import 'targets_screen.dart';
import 'wallets_screen.dart';

class MoreScreen extends StatefulWidget {
  final VoidCallback onDataChanged;

  const MoreScreen({super.key, required this.onDataChanged});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  String _userName = 'Pengguna';
  bool _pinEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final name = await LocalAuthService.getUserName();
    final pin = await LocalAuthService.isPinEnabled();
    if (mounted) {
      setState(() {
        _userName = name;
        _pinEnabled = pin;
      });
    }
  }

  Future<void> _exportBackup() async {
    try {
      final file = await FinanceService.instance.exportBackupToFile();
      final totalSum = await FinanceService.instance.getTotalSumBalance();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Backup tersimpan (${RupiahFormatter.format(totalSum)}): ${file.path}',
          ),
        ),
      );
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Backup AturDana Lokal',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ekspor backup: $e')),
        );
      }
    }
  }

  Future<void> _importBackup() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (result == null || result.files.single.path == null) return;
      final file = File(result.files.single.path!);
      final content = await file.readAsString();
      await FinanceService.instance.importBackupFromJsonString(content);
      final totalSum = await FinanceService.instance.getTotalSumBalance();
      widget.onDataChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Restore berhasil! Total saldo terverifikasi: ${RupiahFormatter.format(totalSum)}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal restore backup: $e')),
        );
      }
    }
  }

  Future<void> _togglePin(bool enable) async {
    if (!enable) {
      await LocalAuthService.disablePin();
      await _loadProfile();
      return;
    }
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buat PIN Lokal 6 Digit'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: const InputDecoration(hintText: '6 digit angka'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.length == 6) Navigator.pop(ctx, true);
            },
            child: const Text('Aktifkan'),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.length == 6) {
      await LocalAuthService.setPin(ctrl.text);
      await _loadProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Menu Lainnya')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.primaryLight,
                child: Icon(Icons.person, color: AppColors.primaryDark),
              ),
              title: Text(
                _userName,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text('Akun Lokal HP · Mode Offline-First'),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Modul Keuangan',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined,
                      color: AppColors.primary),
                  title: const Text('Dompet & Rekening'),
                  subtitle: const Text('Peran dompet, saldo ditahan & dana titipan'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const WalletsScreen()),
                    );
                    widget.onDataChanged();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.savings_outlined,
                      color: AppColors.income),
                  title: const Text('Tabungan, Goal & Dana Darurat'),
                  subtitle: const Text('Pantau target tabungan dan pos darurat'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const TargetsScreen()),
                    );
                    widget.onDataChanged();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.handshake_outlined,
                      color: AppColors.warning),
                  title: const Text('Hutang & Piutang'),
                  subtitle: const Text('Catat cicilan dan tagihan piutang'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DebtsScreen()),
                    );
                    widget.onDataChanged();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bar_chart_rounded,
                      color: AppColors.transfer),
                  title: const Text('Laporan Ringkas Bulanan'),
                  subtitle: const Text('Surplus/defisit, saving rate & buku bisnis'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ReportsScreen()),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Keamanan & Backup Data Lokal',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  secondary: const Icon(Icons.lock_outline),
                  title: const Text('Kunci PIN 6 Digit'),
                  subtitle: const Text('Minta PIN setiap kali aplikasi dibuka'),
                  value: _pinEnabled,
                  onChanged: _togglePin,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined,
                      color: AppColors.primary),
                  title: const Text('Ekspor Backup JSON'),
                  subtitle: const Text('Simpan / bagikan ke Google Drive atau laptop'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _exportBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_outlined,
                      color: AppColors.transfer),
                  title: const Text('Impor / Restore Backup JSON'),
                  subtitle: const Text('Pulihkan seluruh data dari file backup'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _importBackup,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
