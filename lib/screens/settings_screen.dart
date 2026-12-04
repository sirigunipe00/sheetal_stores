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

    final locationLine = [
      if (account.warehouseCity.isNotEmpty) account.warehouseCity,
      if (account.warehouseName.isNotEmpty) account.warehouseName,
    ].join(' • ');

    final phoneText = (account.phone != null && account.phone!.trim().isNotEmpty)
        ? account.phone!.trim()
        : (account.warehousePhone.isNotEmpty ? account.warehousePhone : '—');

    final emailText = (account.email != null && account.email!.trim().isNotEmpty)
        ? account.email!.trim()
        : '—';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        const Text(
          'Settings',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 2),
        const Text(
          'Warehouse Dashboard • Configuration',
          style: TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 16),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.warehouse_outlined,
                    color: AppColors.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              account.warehouseCode.isNotEmpty
                                  ? 'Warehouse ${account.warehouseCode}'
                                  : account.warehouseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: (account.warehouseAvailable
                                      ? AppColors.online
                                      : AppColors.muted)
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: (account.warehouseAvailable
                                        ? AppColors.online
                                        : AppColors.muted)
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              account.warehouseAvailable
                                  ? '• Available'
                                  : '• Unavailable',
                              style: TextStyle(
                                color: account.warehouseAvailable
                                    ? AppColors.online
                                    : AppColors.muted,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (locationLine.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                locationLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Warehouse Details',
          style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),
        _DetailField(label: 'Warehouse Name', value: account.warehouseName),
        const SizedBox(height: 12),
        _DetailField(label: 'Manager', value: account.fullName),
        const SizedBox(height: 12),
        _DetailField(label: 'Email', value: emailText),
        const SizedBox(height: 12),
        _DetailField(label: 'Phone', value: phoneText),
        const SizedBox(height: 22),
        const Text(
          'Preferences',
          style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: SwitchListTile(
            value: account.warehouseAvailable,
            activeTrackColor: AppColors.primary,
            secondary: Icon(
              account.warehouseAvailable
                  ? Icons.storefront_rounded
                  : Icons.storefront_outlined,
              color: AppColors.ink,
            ),
            title: const Text(
              'Store Available',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              account.warehouseAvailable
                  ? 'ON: customers can place orders at this store'
                  : 'OFF: store is closed for new orders',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            onChanged: (value) async {
              try {
                await session.setWarehouseAvailable(value);
              } catch (_) {
                if (!context.mounted) return;
                final message =
                    session.error ?? 'Could not update store availability.';
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(message)));
              }
            },
          ),
        ),
        const SizedBox(height: 10),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: SwitchListTile(
            value: account.autoAccept,
            activeTrackColor: AppColors.primary,
            secondary: const Icon(
              Icons.notifications_active_outlined,
              color: AppColors.ink,
            ),
            title: const Text(
              'Auto-accept Orders',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text(
              'ON: accept after 60s · OFF: cancel after 60s if nobody accepts',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            onChanged: (value) async {
              try {
                await session.setAutoAccept(value);
              } catch (_) {
                if (!context.mounted) return;
                final message = session.error ?? 'Could not update auto-accept.';
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(message)));
              }
            },
          ),
        ),
        const SizedBox(height: 10),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: ListTile(
            leading: const Icon(Icons.volume_up_outlined, color: AppColors.ink),
            title: const Text(
              'Test Order Buzzer',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text(
              'Plays the incoming order alert sound',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            onTap: () async {
              await BuzzerService.instance.start();
              await Future<void>.delayed(const Duration(seconds: 2));
              if (session.pending.isEmpty) await BuzzerService.instance.stop();
            },
          ),
        ),
      ],
    );
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFEBEAE8),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFDAD8D5)),
          ),
          child: Text(
            value.isEmpty ? '—' : value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}
