import 'package:flutter/material.dart';
import '../data/services/app_updater_service.dart';
import '../data/services/finance_service.dart';
import '../data/services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/aturdana_drawer.dart';
import '../widgets/transaction_sheet.dart';
import '../widgets/update_dialog.dart';
import 'budgets_screen.dart';
import 'business_book_screen.dart';
import 'categories_screen.dart';
import 'dashboard_screen.dart';
import 'debts_screen.dart';
import 'emergency_fund_screen.dart';
import 'master_relations_screen.dart';
import 'more_screen.dart';
import 'plans_screen.dart';
import 'recurring_screen.dart';
import 'reports_screen.dart';
import 'sync_screen.dart';
import 'targets_screen.dart';
import 'transactions_screen.dart';
import 'wallets_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int _tabIndex = 0;
  String _bookType = 'all'; // all, personal, business, custodial
  int _refreshToken = 0;
  List<LocalNotificationItem> _notifications = [];
  bool _syncConnected = false;
  bool _syncMerged = false;
  int _syncPendingCount = 0;
  bool _syncingNow = false;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
    _loadSyncBadge();
    _silentCheckUpdate();
    _silentAutoSync();
  }

  Future<void> _loadSyncBadge() async {
    try {
      final cfg = await SyncService.getConfig();
      final pending =
          cfg.isConnected ? await SyncService.getPendingDirtyCount() : 0;
      if (mounted) {
        setState(() {
          _syncConnected = cfg.isConnected;
          _syncMerged = cfg.initialMerged;
          _syncPendingCount = pending;
        });
      }
    } catch (_) {}
  }

  Future<void> _onTapHeaderSync() async {
    if (_syncingNow) return;
    if (!_syncConnected || !_syncMerged) {
      await _pushPage(SyncScreen(onDataSynced: _triggerRefresh));
      return;
    }
    setState(() => _syncingNow = true);
    try {
      final res = await SyncService.syncNow(silent: false);
      if (!mounted) return;
      setState(() => _refreshToken++);
      await _loadNotifications();
      await _loadSyncBadge();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res == null
                ? 'Data sudah tersinkron ✓'
                : 'Tersinkron! Dikirim: ${res.pushedTransactions} · Ditarik: ${res.pulledTransactions} ✓',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sync gagal (tetap aman offline): ${e.toString().replaceFirst('Exception: ', '')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _syncingNow = false);
    }
  }

  Future<void> _silentAutoSync() async {
    await Future<void>.delayed(const Duration(seconds: 3));
    try {
      final cfg = await SyncService.getConfig();
      if (!cfg.isConnected || !cfg.initialMerged || !cfg.autoSyncEnabled) return;
      final res = await SyncService.syncNow(silent: true);
      if (mounted && res != null && (res.pulledTransactions > 0 || res.pushedTransactions > 0)) {
        setState(() => _refreshToken++);
        _loadNotifications();
      }
      await _loadSyncBadge();
    } catch (_) {
      // Offline / server mati -> tetap jalan 100% lokal tanpa gangguan
    }
  }

  Future<void> _loadNotifications() async {
    try {
      final list = await FinanceService.instance.getLocalNotifications();
      if (mounted) setState(() => _notifications = list);
    } catch (_) {}
  }

  Future<void> _silentCheckUpdate() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    try {
      final info = await AppUpdaterService.checkForUpdate();
      if (mounted && info != null && info.hasUpdate) {
        await UpdateDialog.show(context, info);
      }
    } catch (_) {
      // Mode offline / server tidak aktif -> diam-diam abaikan
    }
  }

  void _triggerRefresh() {
    setState(() => _refreshToken++);
    _loadNotifications();
    _loadSyncBadge();
    _triggerBackgroundPush();
  }

  Future<void> _triggerBackgroundPush() async {
    try {
      final cfg = await SyncService.getConfig();
      if (!cfg.isConnected || !cfg.initialMerged || !cfg.autoSyncEnabled) return;
      await SyncService.syncNow(silent: true);
      await _loadSyncBadge();
    } catch (_) {}
  }

  void _openNotificationsSheet() {
    showModalBottomSheet<void>(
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
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.notifications_rounded,
                    color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Notifikasi (${_notifications.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_notifications.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'Semua aman! Tidak ada tagihan mendesak atau budget melewati batas.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.mutedText(ctx),
                    ),
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _notifications.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final n = _notifications[i];
                    final color = n.severity == 'danger'
                        ? AppColors.expense
                        : (n.severity == 'warning'
                            ? AppColors.warning
                            : AppColors.transfer);
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: color.withValues(alpha: 0.3)),
                      ),
                      tileColor: color.withValues(alpha: 0.08),
                      leading: Icon(
                        n.severity == 'danger'
                            ? Icons.warning_rounded
                            : Icons.notifications_active_outlined,
                        color: color,
                      ),
                      title: Text(
                        n.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        n.subtitle,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        if (n.targetRoute == 'recurring') {
                          _pushPage(const RecurringScreen());
                        } else if (n.targetRoute == 'budgets') {
                          setState(() => _tabIndex = 2);
                        } else if (n.targetRoute == 'debts') {
                          _pushPage(const DebtsScreen());
                        }
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openQuickAdd({
    String initialType = 'expense',
    bool atmPreset = false,
    bool autoStartScan = false,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionSheet(
        defaultBookType: _bookType == 'business'
            ? 'business'
            : (_bookType == 'custodial' ? 'custodial' : 'personal'),
        initialType: initialType,
        atmWithdrawPreset: atmPreset,
        autoStartScan: autoStartScan,
        onSaved: _triggerRefresh,
      ),
    );
  }

  Future<void> _pushPage(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _triggerRefresh();
  }

  void _showGuideDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Panduan Singkat AturDana'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '1. Buku Kas (Semua / Pribadi / Bisnis / Kos): pisahkan uang pribadi, bisnis, dan dana titipan kos agar tidak tercampur.',
                style: TextStyle(fontSize: 13, height: 1.45),
              ),
              SizedBox(height: 8),
              Text(
                '2. Uang Siap Pakai & Aman/Hari: dihitung dari dompet Operasional dikurangi saldo ditahan, lalu dibagi sisa hari bulan ini.',
                style: TextStyle(fontSize: 13, height: 1.45),
              ),
              SizedBox(height: 8),
              Text(
                '3. Menu Lengkap di Sidebar (☰): akses Dompet & Opname, Jadwal Rutin, Rencana Belanja, Dana Darurat, Buku Bisnis, Hutang/Piutang, Kategori, dan Backup JSON.',
                style: TextStyle(fontSize: 13, height: 1.45),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    final pages = [
      DashboardScreen(
        bookType: _bookType,
        onBookChanged: (b) => setState(() => _bookType = b),
        refreshToken: _refreshToken,
        onRequestRefresh: _triggerRefresh,
        onQuickAction: (type, atm) =>
            _openQuickAdd(initialType: type, atmPreset: atm),
        onScanReceipt: () =>
            _openQuickAdd(initialType: 'expense', autoStartScan: true),
        onOpenWallets: () => _pushPage(const WalletsScreen()),
        onOpenRecurring: () => _pushPage(const RecurringScreen()),
        onOpenReports: () => _pushPage(const ReportsScreen()),
        onOpenEmergency: () => _pushPage(const EmergencyFundScreen()),
      ),
      TransactionsScreen(
        bookType: _bookType,
        refreshToken: _refreshToken,
        onChanged: _triggerRefresh,
      ),
      BudgetsScreen(
        refreshToken: _refreshToken,
        onChanged: _triggerRefresh,
      ),
      MoreScreen(onDataChanged: _triggerRefresh),
    ];

    return Scaffold(
      key: _scaffoldKey,
      drawer: AturDanaDrawer(
        activeTabIndex: _tabIndex,
        onSelectTab: (i) => setState(() => _tabIndex = i),
        onOpenWallets: () => _pushPage(const WalletsScreen()),
        onOpenTargets: () => _pushPage(const TargetsScreen()),
        onOpenPlans: () => _pushPage(const PlansScreen()),
        onOpenEmergency: () => _pushPage(const EmergencyFundScreen()),
        onOpenRecurring: () => _pushPage(const RecurringScreen()),
        onOpenBusiness: () => _pushPage(const BusinessBookScreen()),
        onOpenDebts: () => _pushPage(const DebtsScreen()),
        onOpenReports: () => _pushPage(const ReportsScreen()),
        onOpenCategories: () => _pushPage(const CategoriesScreen()),
        onOpenMasterRelations: () => _pushPage(const MasterRelationsScreen()),
        onOpenSync: () => _pushPage(SyncScreen(onDataSynced: _triggerRefresh)),
      ),
      // Header Persis Website Mobile AturDana!
      appBar: AppBar(
        backgroundColor: AppColors.headerBg(context),
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, size: 26),
          tooltip: 'Menu Sidebar',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo-aturdana-icon.png',
                width: 30,
                height: 30,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 8),
            RichText(
              text: TextSpan(
                style: TextStyle(
                  fontFamily: AppColors.fontFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.titleText(context),
                ),
                children: const [
                  TextSpan(text: 'Atur'),
                  TextSpan(
                    text: 'Dana',
                    style: TextStyle(color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Tombol Panduan persis header website
          _HeaderIconBtn(
            icon: Icons.help_outline_rounded,
            color: AppColors.primary,
            tooltip: 'Panduan',
            onTap: _showGuideDialog,
          ),
          const SizedBox(width: 6),
          // Tombol Toggle Dark/Light Mode persis header website
          _HeaderIconBtn(
            icon: isDark ? Icons.wb_sunny_rounded : Icons.dark_mode_rounded,
            color: isDark ? Colors.amber : AppColors.textMuted,
            tooltip: 'Ganti Tema Gelap / Terang',
            onTap: () => ThemeController.instance.toggle(),
          ),
          const SizedBox(width: 6),
          // Indikator Status Sync 1-Klik
          Stack(
            clipBehavior: Clip.none,
            children: [
              _HeaderIconBtn(
                icon: _syncingNow
                    ? Icons.sync_rounded
                    : (!_syncConnected
                        ? Icons.cloud_off_rounded
                        : (_syncPendingCount > 0
                            ? Icons.cloud_upload_rounded
                            : Icons.cloud_done_rounded)),
                color: !_syncConnected
                    ? AppColors.textMuted
                    : (_syncPendingCount > 0
                        ? AppColors.primary
                        : AppColors.income),
                tooltip: !_syncConnected
                    ? 'Hubungkan Sinkronisasi Website'
                    : (_syncPendingCount > 0
                        ? '$_syncPendingCount perubahan belum tersinkron (ketuk untuk sync)'
                        : 'Tersinkron ke Website (ketuk untuk sync)'),
                onTap: _onTapHeaderSync,
              ),
              if (_syncConnected && _syncPendingCount > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4.5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$_syncPendingCount',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 6),
          // Lonceng Notifikasi Lokal persis header website
          Stack(
            clipBehavior: Clip.none,
            children: [
              _HeaderIconBtn(
                icon: Icons.notifications_rounded,
                color: _notifications.isNotEmpty
                    ? AppColors.primary
                    : AppColors.mutedText(context),
                tooltip: 'Notifikasi',
                onTap: _openNotificationsSheet,
              ),
              if (_notifications.isNotEmpty)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.expense,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _notifications.length > 9
                          ? '9+'
                          : '${_notifications.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: IndexedStack(index: _tabIndex, children: pages),
      floatingActionButton: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [AppColors.primary, AppColors.primaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.38),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: FloatingActionButton(
          onPressed: () => _openQuickAdd(initialType: 'expense'),
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const CircleBorder(),
          tooltip: 'Catat Transaksi',
          child: const Icon(Icons.add_rounded, size: 30),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: AppColors.headerBg(context),
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        notchMargin: 8,
        shape: const CircularNotchedRectangle(),
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              _NavButton(
                icon: Icons.grid_view_rounded,
                label: 'Dashboard',
                active: _tabIndex == 0,
                onTap: () => setState(() => _tabIndex = 0),
              ),
              _NavButton(
                icon: Icons.swap_horiz_rounded,
                label: 'Arus Kas',
                active: _tabIndex == 1,
                onTap: () => setState(() => _tabIndex = 1),
              ),
              const SizedBox(width: 48),
              _NavButton(
                icon: Icons.pie_chart_rounded,
                label: 'Budget',
                active: _tabIndex == 2,
                onTap: () => setState(() => _tabIndex = 2),
              ),
              _NavButton(
                icon: Icons.apps_rounded,
                label: 'Menu',
                active: _tabIndex == 3,
                onTap: () => setState(() => _tabIndex = 3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderIconBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _HeaderIconBtn({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.7)
                : AppColors.primaryLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 19, color: color),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.mutedText(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
