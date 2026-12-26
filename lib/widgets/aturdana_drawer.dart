import 'package:flutter/material.dart';
import '../data/services/local_auth_service.dart';
import '../theme/app_theme.dart';

class AturDanaDrawer extends StatefulWidget {
  final int activeTabIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenWallets;
  final VoidCallback onOpenTargets;
  final VoidCallback onOpenPlans;
  final VoidCallback onOpenEmergency;
  final VoidCallback onOpenRecurring;
  final VoidCallback onOpenBusiness;
  final VoidCallback onOpenDebts;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenCategories;
  final VoidCallback onOpenMasterRelations;
  final VoidCallback onOpenSync;

  const AturDanaDrawer({
    super.key,
    required this.activeTabIndex,
    required this.onSelectTab,
    required this.onOpenWallets,
    required this.onOpenTargets,
    required this.onOpenPlans,
    required this.onOpenEmergency,
    required this.onOpenRecurring,
    required this.onOpenBusiness,
    required this.onOpenDebts,
    required this.onOpenReports,
    required this.onOpenCategories,
    required this.onOpenMasterRelations,
    required this.onOpenSync,
  });

  @override
  State<AturDanaDrawer> createState() => _AturDanaDrawerState();
}

class _AturDanaDrawerState extends State<AturDanaDrawer> {
  String _userName = 'Pengguna';

  @override
  void initState() {
    super.initState();
    LocalAuthService.getUserName().then((n) {
      if (mounted) setState(() => _userName = n);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    return Drawer(
      backgroundColor: AppColors.sidebarBg(context),
      width: 288,
      child: SafeArea(
        child: Column(
          children: [
            // Brand Header persis sidebar website AturDana
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isDark
                        ? AppColors.borderDark
                        : AppColors.borderOrangeSoft,
                  ),
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/images/logo-aturdana-icon.png',
                      width: 38,
                      height: 38,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RichText(
                          text: TextSpan(
                            style: TextStyle(
                              fontFamily: AppColors.fontFamily,
                              fontSize: 17,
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
                        const Text(
                          'PERSONAL OFFLINE',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Navigation Sections persis website
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                children: [
                  const _DrawerSectionTitle('MENU UTAMA'),
                  _DrawerItem(
                    icon: Icons.grid_view_rounded,
                    label: 'Dashboard',
                    active: widget.activeTabIndex == 0,
                    onTap: () {
                      Navigator.pop(context);
                      widget.onSelectTab(0);
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Dompet & Rekening',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenWallets();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.bolt_rounded,
                    label: 'Sumber Dana & Relasi',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenMasterRelations();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.pie_chart_rounded,
                    label: 'Budget Tracker',
                    active: widget.activeTabIndex == 2,
                    onTap: () {
                      Navigator.pop(context);
                      widget.onSelectTab(2);
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.savings_outlined,
                    label: 'Tabungan (Goal)',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenTargets();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.shopping_bag_outlined,
                    label: 'Rencana Belanja',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenPlans();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.shield_outlined,
                    label: 'Dana Darurat',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenEmergency();
                    },
                  ),

                  const SizedBox(height: 16),
                  const _DrawerSectionTitle('KEUANGAN'),
                  _DrawerItem(
                    icon: Icons.swap_horiz_rounded,
                    label: 'Arus Kas',
                    active: widget.activeTabIndex == 1,
                    onTap: () {
                      Navigator.pop(context);
                      widget.onSelectTab(1);
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.event_repeat_rounded,
                    label: 'Jadwal Rutin',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenRecurring();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.business_center_outlined,
                    label: 'Buku Bisnis',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenBusiness();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.handshake_outlined,
                    label: 'Hutang & Piutang',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenDebts();
                    },
                  ),

                  const SizedBox(height: 16),
                  const _DrawerSectionTitle('ANALITIK'),
                  _DrawerItem(
                    icon: Icons.bar_chart_rounded,
                    label: 'Laporan Keuangan',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenReports();
                    },
                  ),

                  const SizedBox(height: 16),
                  const _DrawerSectionTitle('SISTEM'),
                  _DrawerItem(
                    icon: Icons.label_outline_rounded,
                    label: 'Kategori Transaksi',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenCategories();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.cloud_sync_rounded,
                    label: 'Sinkronisasi Website',
                    onTap: () {
                      Navigator.pop(context);
                      widget.onOpenSync();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.settings_outlined,
                    label: 'Pengaturan & Backup',
                    active: widget.activeTabIndex == 3,
                    onTap: () {
                      Navigator.pop(context);
                      widget.onSelectTab(3);
                    },
                  ),
                ],
              ),
            ),

            // Profile Footer persis sidebar website
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF111111)
                    : AppColors.primary.withValues(alpha: 0.12),
                border: Border(
                  top: BorderSide(
                    color: isDark
                        ? AppColors.borderDark
                        : AppColors.borderOrangeSoft,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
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
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: AppColors.titleText(context),
                          ),
                        ),
                        const Text(
                          'Akun Lokal · 100% Offline',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.primaryDeeper,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerSectionTitle extends StatelessWidget {
  final String text;
  const _DrawerSectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.6,
          color: AppColors.isDark(context)
              ? const Color(0xFF71717A)
              : AppColors.primary.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DrawerItem({
    required this.icon,
    required this.label,
    this.active = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: active
            ? AppColors.primary
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: active ? Colors.white : AppColors.bodyText(context),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? Colors.white : AppColors.bodyText(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
