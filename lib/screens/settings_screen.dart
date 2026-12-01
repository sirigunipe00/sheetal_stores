import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/services/buzzer_service.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final account = session.account;
    if (account == null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: AppColors.headerGradient,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                account.warehouseName,
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                account.warehouseCode,
                style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800),
              ),
              if (account.warehouseAddress.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  account.warehouseAddress,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: SwitchListTile(
            value: account.autoAccept,
            activeThumbColor: AppColors.online,
            title: const Text('Auto-accept', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text(
              'After 60 seconds with no tap, incoming orders are accepted and sent to delivery partners.',
              style: TextStyle(fontWeight: FontWeight.w600, height: 1.35),
            ),
            onChanged: (value) async {
              try {
                await session.setAutoAccept(value);
              } catch (_) {
                if (!context.mounted) return;
                final message = session.error ?? 'Could not update auto-accept.';
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
              }
            },
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.volume_up_rounded, color: AppColors.primary),
                title: const Text('Test buzzer', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('Plays the new-order alarm'),
                onTap: () async {
                  await BuzzerService.instance.start();
                  await Future<void>.delayed(const Duration(seconds: 2));
                  if (session.pending.isEmpty) await BuzzerService.instance.stop();
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: Text(account.fullName, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(account.email ?? account.phone ?? 'Store staff'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: session.logout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}
