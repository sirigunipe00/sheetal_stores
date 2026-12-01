import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/screens/incoming_screen.dart';
import 'package:sheetal_stores/screens/inventory_screen.dart';
import 'package:sheetal_stores/screens/orders_screen.dart';
import 'package:sheetal_stores/screens/settings_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/sheetal_mart_logo.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _index = 0;
  int _seenFocus = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final focus = StoreScope.of(context).focusIncoming;
    if (focus != _seenFocus) {
      _seenFocus = focus;
      _index = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final account = session.account;
    final waiting = session.pending.length;
    final toPack = session.toPackCount;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 16, 20, 18),
              decoration: const BoxDecoration(
                gradient: AppColors.headerGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          greetingForNow(),
                          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          account?.warehouseName ?? 'Store',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          waiting > 0
                              ? '$waiting order${waiting == 1 ? '' : 's'} waiting · buzzer on'
                              : toPack > 0
                                  ? '$toPack order${toPack == 1 ? '' : 's'} to pack'
                                  : 'Listening for new orders',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const SheetalMartLogo(size: 52),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: const [
                  IncomingScreen(),
                  InventoryScreen(),
                  OrdersScreen(),
                  SettingsScreen(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: [
            NavigationDestination(
              icon: Badge(
                isLabelVisible: waiting > 0 || toPack > 0,
                backgroundColor: waiting > 0 ? AppColors.danger : AppColors.warning,
                label: Text('${waiting > 0 ? waiting : toPack}'),
                child: const Icon(Icons.dashboard_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: waiting > 0 || toPack > 0,
                backgroundColor: waiting > 0 ? AppColors.danger : AppColors.warning,
                label: Text('${waiting > 0 ? waiting : toPack}'),
                child: const Icon(Icons.dashboard_rounded),
              ),
              label: 'Dashboard',
            ),
            const NavigationDestination(
              icon: Icon(Icons.warehouse_outlined),
              selectedIcon: Icon(Icons.warehouse_rounded),
              label: 'Inventory',
            ),
            const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Orders',
            ),
            const NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront_rounded),
              label: 'Store',
            ),
          ],
        ),
      ),
    );
  }
}
