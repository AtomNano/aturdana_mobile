import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/services/app_updater_service.dart';
import '../data/services/finance_service.dart';
import '../data/services/local_auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/update_dialog.dart';
import 'business_book_screen.dart';
import 'categories_screen.dart';
import 'debts_screen.dart';
import 'emergency_fund_screen.dart';
import 'master_relations_screen.dart';
import 'plans_screen.dart';
import 'recurring_screen.dart';
import 'reports_screen.dart';
import 'smart_rules_screen.dart';
import 'statement_reconcile_screen.dart';
import 'sync_screen.dart';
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
  AppVersionInfo _appVersion =
      const AppVersionInfo(versionName: '1.1.0', versionCode: 2);
  String _updateSourceUrl = AppUpdaterService.defaultGithubReleaseUrl;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final name = await LocalAuthService.getUserName();
    final pin = await LocalAuthService.isPinEnabled();
    final ver = await AppUpdaterService.getCurrentVersion();
    final url = await AppUpdaterService.getUpdateSourceUrl();
    if (mounted) {
      setState(() {
        _userName = name;
        _pinEnabled = pin;
        _appVersion = ver;
        _updateSourceUrl = url;
      });
    }
  }

  Future<void> _checkUpdateManual() async {
    setState(() => _checkingUpdate = true);
    try {
      final info = await AppUpdaterService.checkForUpdate();
      if (!mounted) return;
      if (info == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Belum ada file APK rilis di sumber update saat ini.'),
          ),
        );
      } else if (info.hasUpdate) {
        await UpdateDialog.show(context, info);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'AturDana sudah versi terbaru (${_appVersion.display}) ✓',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Tidak dapat menghubungi sumber update (pastikan internet / server laptop aktif): $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _editUpdateSource() async {
    final ctrl = TextEditingController(text: _updateSourceUrl);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sumber Update Aplikasi'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'URL GitHub Releases / version.json',
                  hintText: 'https://api.github.com/repos/.../releases/latest',
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Preset Cepat:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('GitHub Releases',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () =>
                        ctrl.text = AppUpdaterService.defaultGithubReleaseUrl,
                  ),
                  ActionChip(
                    label: const Text('Laptop Tailscale (:8787)',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () =>
                        ctrl.text = AppUpdaterService.defaultLocalTailscaleUrl,
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              await AppUpdaterService.setUpdateSourceUrl(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadProfile();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    widget.onDataChanged();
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

  Future<void> _editProfileName() async {
    final ctrl = TextEditingController(text: _userName);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Nama Profil Lokal'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nama Anda'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              await LocalAuthService.saveProfile(name: ctrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadProfile();
              widget.onDataChanged();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmResetData() async {
    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Seluruh Data Lokal?'),
        content: const Text(
          'Semua dompet, transaksi, budget, target, dan hutang/piutang di HP ini akan dihapus bersih.\n\nDisarankan klik "Ekspor Backup JSON" terlebih dahulu sebelum mereset.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lanjut Reset'),
          ),
        ],
      ),
    );
    if (step1 != true || !mounted) return;

    final confirmCtrl = TextEditingController();
    final step2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi Akhir'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ketik RESET untuk menghapus seluruh data lokal:'),
            const SizedBox(height: 10),
            TextField(
              controller: confirmCtrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'RESET'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () {
              if (confirmCtrl.text.trim().toUpperCase() == 'RESET') {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Hapus Semua Data'),
          ),
        ],
      ),
    );
    if (step2 == true) {
      await FinanceService.instance.resetAllData();
      widget.onDataChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Seluruh data lokal berhasil direset bersih.')),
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
    final isDark = AppColors.isDark(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
      children: [
        Card(
          child: ListTile(
            leading: Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _userName.isNotEmpty ? _userName[0].toUpperCase() : 'A',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ),
            title: Text(
              _userName,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text('Akun Lokal HP · Ketuk untuk ubah nama'),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: _editProfileName,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'SEMUA MODUL ATURDANA',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: AppColors.mutedText(context),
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
                subtitle: const Text('Peran dompet, saldo ditahan & dana kos/titipan'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const WalletsScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded,
                    color: Colors.purple),
                title: const Text('Aturan Pintar (Auto-Kategori)'),
                subtitle: const Text('Otomatis kategorikan merchant & dana kos saat import PDF/CSV'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const SmartRulesScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.event_repeat_rounded,
                    color: AppColors.warning),
                title: const Text('Jadwal Rutin'),
                subtitle: const Text('Pengingat tagihan bulanan H-3 & catat 1-klik'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const RecurringScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.business_center_outlined,
                    color: AppColors.business),
                title: const Text('Buku Bisnis / Side Hustle'),
                subtitle: const Text('Omset, biaya operasional, laba bersih & margin'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const BusinessBookScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.savings_outlined,
                    color: AppColors.income),
                title: const Text('Tabungan (Goal)'),
                subtitle: const Text('Target tabungan & riwayat setoran'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const TargetsScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.shopping_bag_outlined,
                    color: AppColors.primary),
                title: const Text('Rencana Belanja'),
                subtitle: const Text('Wishlist bertahap & realisasi beli otomatis'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const PlansScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.shield_outlined,
                    color: AppColors.income),
                title: const Text('Pos Dana Darurat'),
                subtitle: const Text('Barometer ketahanan bulan & Sweep sisa uang'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const EmergencyFundScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.handshake_outlined,
                    color: AppColors.warning),
                title: const Text('Hutang & Piutang'),
                subtitle: const Text('Catat cicilan hutang dan tagihan piutang'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const DebtsScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.bar_chart_rounded,
                    color: AppColors.transfer),
                title: const Text('Laporan Keuangan'),
                subtitle: const Text('Surplus/defisit, saving rate & neraca kekayaan'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const ReportsScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.label_outline_rounded,
                    color: AppColors.primary),
                title: const Text('Kategori Transaksi'),
                subtitle: const Text('Kelola kategori spesifik pengeluaran & pemasukan'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const CategoriesScreen()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.people_outline_rounded,
                    color: AppColors.transfer),
                title: const Text('Sumber Dana & Klien/Vendor'),
                subtitle: const Text('Kelola sumber penghasilan & daftar relasi'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const MasterRelationsScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'TAMPILAN, KEAMANAN & BACKUP',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: AppColors.mutedText(context),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.cloud_sync_rounded,
                    color: AppColors.primary),
                title: const Text('Sinkronisasi Website (2 Arah)'),
                subtitle: const Text(
                    'Gabungkan transaksi lama Website & transaksi baru HP'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(SyncScreen(onDataSynced: widget.onDataChanged)),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded,
                    color: AppColors.expense),
                title: const Text('Opname & Import PDF / CSV Bank'),
                subtitle: const Text(
                    'Rekonsiliasi e-Statement PDF BRImo/Bank & CSV anti-duplikat'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(const StatementReconcileScreen()),
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                secondary: Icon(
                  isDark ? Icons.wb_sunny_rounded : Icons.dark_mode_rounded,
                  color: AppColors.primary,
                ),
                title: const Text('Mode Gelap (Dark Mode)'),
                subtitle: const Text('Tampilan gelap nyaman di mata seperti website'),
                value: isDark,
                onChanged: (_) => ThemeController.instance.toggle(),
              ),
              const Divider(height: 1),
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
              const Divider(height: 1),
              ListTile(
                leading: _checkingUpdate
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.system_update_rounded,
                        color: AppColors.primary),
                title: const Text('Cek Pembaruan Aplikasi'),
                subtitle: Text('Terpasang: ${_appVersion.display}'),
                trailing: const Icon(Icons.refresh_rounded),
                onTap: _checkingUpdate ? null : _checkUpdateManual,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.link_rounded,
                    color: AppColors.textMuted),
                title: const Text('Sumber Update (GitHub / Laptop)'),
                subtitle: Text(
                  _updateSourceUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: _editUpdateSource,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined,
                    color: AppColors.expense),
                title: const Text(
                  'Reset Data Lokal',
                  style: TextStyle(color: AppColors.expense),
                ),
                subtitle: const Text('Hapus semua data lokal (konfirmasi 2 tahap)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _confirmResetData,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
