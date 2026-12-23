import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/app_update_gate.dart';
import 'package:sheetal_stores/core/app_responsive.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/screens/incoming_screen.dart';
import 'package:sheetal_stores/screens/inventory_screen.dart';
import 'package:sheetal_stores/screens/reports_screen.dart';
import 'package:sheetal_stores/screens/riders_screen.dart';
import 'package:sheetal_stores/screens/store_hub_screen.dart';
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateGate.check(context);
    });
  }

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
    final pendingRiders = session.pendingRiders.length;
    final rp = AppResponsive.of(context);
    final headerPad = rp.isShort ? 10.0 : 16.0;
    final titleSize = rp.font(rp.isShort ? 22 : 26, min: 20, max: 28);
    final logoSize = rp.isCompact || rp.isShort ? 44.0 : 52.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                rp.pageGutter + 4,
                MediaQuery.paddingOf(context).top + headerPad,
                rp.pageGutter + 4,
                rp.isShort ? 12 : 18,
              ),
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
                          style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w600,
                            fontSize: rp.font(13, min: 12, max: 14),
                          ),
                        ),
                        Text(
                          account?.warehouseName ?? 'Store',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: titleSize,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          waiting > 0
                              ? '$waiting order${waiting == 1 ? '' : 's'} waiting · buzzer on'
                              : toPack > 0
                                  ? '$toPack order${toPack == 1 ? '' : 's'} to prepare'
                                  : 'Listening for new orders',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: rp.font(13.5, min: 12, max: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SheetalMartLogo(size: logoSize),
                ],
              ),
            ),
            if (pendingRiders > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Material(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      final firstPending = session.pendingRiders.first;
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => pendingRiders == 1
                              ? RiderDetailScreen(rider: firstPending)
                              : const RidersScreen(initialPending: true),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFFDBA74),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF97316)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.person_add_alt_1_rounded,
                              color: Color(0xFFEA580C),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pendingRiders == 1
                                      ? 'New Delivery Partner: ${session.pendingRiders.first.fullName}'
                                      : '$pendingRiders Delivery Partners Waiting Approval',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF9A3412),
                                  ),
                                ),
                                const SizedBox(height: 1),
                                const Text(
                                  'Tap to inspect details, KYC documents & approve or reject',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFC2410C),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFFEA580C),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: [
                  const IncomingScreen(),
                  const InventoryScreen(),
                  ReportsScreen(onOpenInventory: () => setState(() => _index = 1)),
                  StoreHubScreen(
                    onOpenInventory: () => setState(() => _index = 1),
                    onOpenReports: () => setState(() => _index = 2),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          height: rp.isShort ? 64 : 72,
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: [
            NavigationDestination(
              icon: Badge(
                isLabelVisible: waiting > 0 || toPack > 0,
                backgroundColor: waiting > 0 ? AppColors.danger : AppColors.warning,
                label: Text('${waiting > 0 ? waiting : toPack}'),
                child: const Icon(Icons.receipt_long_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: waiting > 0 || toPack > 0,
                backgroundColor: waiting > 0 ? AppColors.danger : AppColors.warning,
                label: Text('${waiting > 0 ? waiting : toPack}'),
                child: const Icon(Icons.receipt_long_rounded),
              ),
              label: 'Orders',
            ),
            const NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: 'Inventory',
            ),
            const NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart_rounded),
              label: 'Reports',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: pendingRiders > 0,
                backgroundColor: AppColors.warning,
                label: Text('$pendingRiders'),
                child: const Icon(Icons.storefront_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: pendingRiders > 0,
                backgroundColor: AppColors.warning,
                label: Text('$pendingRiders'),
                child: const Icon(Icons.storefront_rounded),
              ),
              label: 'Store',
            ),
          ],
        ),
      ),
    );
  }
}
