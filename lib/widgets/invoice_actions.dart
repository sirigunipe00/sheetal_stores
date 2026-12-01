import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/services/invoice_service.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class InvoiceActions extends StatefulWidget {
  const InvoiceActions({super.key, required this.order, this.compact = false});

  final StoreOrder order;
  final bool compact;

  @override
  State<InvoiceActions> createState() => _InvoiceActionsState();
}

class _InvoiceActionsState extends State<InvoiceActions> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.maybeOf(context)?.account;
    final printLabel = widget.compact ? 'Print' : 'Print invoice';
    final downloadLabel = widget.compact ? 'Download' : 'Download invoice';
    final shape = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            style: shape,
            onPressed: _busy
                ? null
                : () => _run(() => StoreInvoice.printInvoice(context, widget.order, store)),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: Text(printLabel),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() => StoreInvoice.downloadInvoice(context, widget.order, store)),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.purple,
              minimumSize: const Size(0, 46),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.download_rounded, size: 18),
            label: Text(downloadLabel),
          ),
        ),
      ],
    );
  }
}
