import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/features/admin/presentation/admin_dashboard_screen.dart';
import 'package:sheetal_stores/features/admin/presentation/admin_more_screen.dart';
import 'package:sheetal_stores/features/admin/presentation/admin_orders_screen.dart';
import 'package:sheetal_stores/features/admin/presentation/warehouses_screen.dart';

enum AdminTab { dashboard, orders, stores, more }

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  AdminTab _tab = AdminTab.dashboard;

  void _goTabIndex(int index) {
    if (index < 0 || index >= AdminTab.values.length) return;
    setState(() => _tab = AdminTab.values[index]);
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.pageGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: IndexedStack(
          index: _tab.index,
          children: [
            AdminDashboardScreen(onNavigateTab: _goTabIndex),
            const AdminOrdersScreen(),
            const WarehousesScreen(),
            const AdminMoreScreen(),
          ],
        ),
        bottomNavigationBar: Material(
          color: Colors.white.withValues(alpha: 0.96),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.linePink)),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 60,
                child: Row(
                  children: [
                    _AdminNavButton(
                      label: 'Dashboard',
                      icon: Icons.dashboard_rounded,
                      selected: _tab == AdminTab.dashboard,
                      onTap: () => setState(() => _tab = AdminTab.dashboard),
                    ),
                    _AdminNavButton(
                      label: 'Orders',
                      icon: Icons.receipt_long_rounded,
                      selected: _tab == AdminTab.orders,
                      onTap: () => setState(() => _tab = AdminTab.orders),
                    ),
                    _AdminNavButton(
                      label: 'Stores',
                      icon: Icons.storefront_outlined,
                      selected: _tab == AdminTab.stores,
                      onTap: () => setState(() => _tab = AdminTab.stores),
                    ),
                    _AdminNavButton(
                      label: 'More',
                      icon: Icons.more_horiz_rounded,
                      selected: _tab == AdminTab.more,
                      onTap: () => setState(() => _tab = AdminTab.more),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminNavButton extends StatelessWidget {
  const _AdminNavButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.softMuted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
