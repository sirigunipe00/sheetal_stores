import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/app_responsive.dart';
import 'package:sheetal_stores/screens/analytics_screen.dart';
import 'package:sheetal_stores/screens/in_store_data_screen.dart';
import 'package:sheetal_stores/screens/inventory_screen.dart';
import 'package:sheetal_stores/screens/orders_history_screen.dart';
import 'package:sheetal_stores/screens/reports_screen.dart';
import 'package:sheetal_stores/screens/riders_screen.dart';
import 'package:sheetal_stores/screens/settings_screen.dart';
import 'package:sheetal_stores/screens/team_screen.dart';
import 'package:sheetal_stores/screens/top_products_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:url_launcher/url_launcher.dart';

class StoreHubScreen extends StatelessWidget {
  const StoreHubScreen({
    super.key,
    this.onOpenInventory,
    this.onOpenReports,
  });

  final VoidCallback? onOpenInventory;
  final VoidCallback? onOpenReports;

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final account = session.account;
    final pendingRiders = session.pendingRiders.length;

    final tiles = [
      _HubItem(
        label: 'Team',
        icon: Icons.groups_rounded,
        onTap: () => _push(context, const TeamScreen()),
      ),
      _HubItem(
        label: 'Analytics',
        icon: Icons.bar_chart_rounded,
        onTap: () => _push(context, const AnalyticsScreen()),
      ),
      _HubItem(
        label: 'Settings',
        icon: Icons.settings_rounded,
        onTap: () => _push(
          context,
          Scaffold(
            appBar: AppBar(title: const Text('Settings')),
            body: const SettingsScreen(),
          ),
        ),
      ),
      _HubItem(
        label: 'Help & Support',
        icon: Icons.help_rounded,
        onTap: () => _showSupportSheet(context, account?.warehousePhone ?? ''),
      ),
      _HubItem(
        label: 'Riders Data',
        icon: Icons.two_wheeler_rounded,
        badgeCount: pendingRiders,
        onTap: () => _push(context, const RidersScreen()),
      ),
      _HubItem(
        label: 'In Store Data',
        icon: Icons.qr_code_scanner_rounded,
        onTap: () => _push(context, const InStoreDataScreen()),
      ),
      _HubItem(
        label: 'Top Sale',
        icon: Icons.trending_up_rounded,
        onTap: () => _push(context, const TopProductsScreen()),
      ),
      _HubItem(
        label: 'Inventory',
        icon: Icons.inventory_2_outlined,
        onTap: () {
          if (onOpenInventory != null) {
            onOpenInventory!();
          } else {
            _push(
              context,
              Scaffold(
                appBar: AppBar(title: const Text('Inventory')),
                body: const InventoryScreen(),
              ),
            );
          }
        },
      ),
      _HubItem(
        label: 'Reports',
        icon: Icons.show_chart_rounded,
        onTap: () {
          if (onOpenReports != null) {
            onOpenReports!();
          } else {
            _push(
              context,
              Scaffold(
                appBar: AppBar(title: const Text('Reports')),
                body: const ReportsScreen(),
              ),
            );
          }
        },
      ),
      _HubItem(
        label: 'Orders History',
        icon: Icons.access_time_rounded,
        onTap: () => _push(context, const OrdersHistoryScreen()),
      ),
    ];

    final rp = AppResponsive.of(context);
    const crossAxisCount = 3;
    const rowCount = 4; // 10 tiles -> 4 rows of 3
    final crossSpacing = rp.isCompact ? 2.0 : 4.0;
    final mainSpacing = rp.isShort ? 1.0 : 2.0;
    final outerPad = rp.isCompact ? 8.0 : 12.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(outerPad, rp.isShort ? 4 : 8, outerPad, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Store',
                style: TextStyle(
                  fontSize: rp.font(20, min: 17, max: 22),
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [
                    if ((account?.warehouseCode ?? '').isNotEmpty)
                      account!.warehouseCode,
                    account?.warehouseName ?? 'Store',
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: rp.font(12.5, min: 11, max: 13),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rp.isShort ? 4 : 6),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tileWidth =
                    (constraints.maxWidth - crossSpacing * (crossAxisCount - 1)) /
                        crossAxisCount;
                final tileHeight =
                    (constraints.maxHeight - mainSpacing * (rowCount - 1)) /
                        rowCount;
                final aspectRatio =
                    (tileWidth / tileHeight.clamp(60.0, 140.0)).clamp(0.72, 1.55);
                final iconBox = (tileHeight * 0.58).clamp(40.0, 68.0);
                final iconSize = (iconBox * 0.45).clamp(20.0, 30.0);

                return GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    mainAxisSpacing: mainSpacing,
                    crossAxisSpacing: crossSpacing,
                    childAspectRatio: aspectRatio,
                  ),
                  itemCount: tiles.length,
                  itemBuilder: (context, index) => _HubTile(
                    item: tiles[index],
                    iconBoxSize: iconBox,
                    iconSize: iconSize,
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE7E4EC)),
          InkWell(
            onTap: () => _confirmLogout(context),
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFD93829),
                    size: 22,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Logout',
                    style: TextStyle(
                      color: Color(0xFFD93829),
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _confirmLogout(BuildContext context) async {
    final session = StoreScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out of store?'),
        content: const Text('You will need to sign in again to manage orders.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 42),
              backgroundColor: AppColors.danger,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await session.logout();
    }
  }

  static void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  static void _showSupportSheet(BuildContext context, String phone) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'HELP & SUPPORT',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Support Center',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const Divider(height: 24),
              Material(
                color: const Color(0xFFF9F8FC),
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  leading: const Icon(Icons.support_agent_rounded, color: AppColors.primary),
                  title: const Text(
                    'Store Operations Desk',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    phone.isNotEmpty
                        ? 'Support: $phone • support@sheetalmart.com'
                        : '24×7 Support • support@sheetalmart.com',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: phone.isNotEmpty
                      ? () => launchUrl(Uri.parse('tel:$phone'))
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HubItem {
  const _HubItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final int badgeCount;
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.item,
    required this.iconBoxSize,
    required this.iconSize,
  });

  final _HubItem item;
  final double iconBoxSize;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: item.onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: iconBoxSize,
                height: iconBoxSize,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(item.icon, size: iconSize, color: AppColors.ink),
              ),
              if (item.badgeCount > 0)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.warning,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${item.badgeCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            item.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.ink,
              fontWeight: FontWeight.w800,
              fontSize: 11.5,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}
