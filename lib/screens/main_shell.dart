import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/transaction_sheet.dart';
import 'budgets_screen.dart';
import 'dashboard_screen.dart';
import 'more_screen.dart';
import 'transactions_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;
  String _bookType = 'all'; // all, personal, business
  int _refreshToken = 0;

  void _triggerRefresh() {
    setState(() => _refreshToken++);
  }

  Future<void> _openQuickAdd() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionSheet(
        defaultBookType: _bookType == 'business' ? 'business' : 'personal',
        onSaved: _triggerRefresh,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(
        bookType: _bookType,
        onBookChanged: (b) => setState(() => _bookType = b),
        refreshToken: _refreshToken,
        onRequestRefresh: _triggerRefresh,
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
      body: IndexedStack(index: _tabIndex, children: pages),
      floatingActionButton: FloatingActionButton(
        onPressed: _openQuickAdd,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: const CircleBorder(),
        tooltip: 'Catat Cepat',
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 8,
        notchMargin: 8,
        shape: const CircularNotchedRectangle(),
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              _NavButton(
                icon: Icons.home_rounded,
                label: 'Beranda',
                active: _tabIndex == 0,
                onTap: () => setState(() => _tabIndex = 0),
              ),
              _NavButton(
                icon: Icons.receipt_long_rounded,
                label: 'Arus Kas',
                active: _tabIndex == 1,
                onTap: () => setState(() => _tabIndex = 1),
              ),
              const SizedBox(width: 48), // Ruang untuk FAB Tengah
              _NavButton(
                icon: Icons.pie_chart_rounded,
                label: 'Budget',
                active: _tabIndex == 2,
                onTap: () => setState(() => _tabIndex = 2),
              ),
              _NavButton(
                icon: Icons.grid_view_rounded,
                label: 'Lainnya',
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
    final color = active ? AppColors.primary : AppColors.textMuted;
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
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
