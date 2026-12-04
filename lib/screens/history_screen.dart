import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_history.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/order_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter > 400) return;
    StoreScope.of(context).loadMoreHistory();
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final range = session.historyRange;
    final rows = session.history;
    final summary = session.historySummary;
    final firstLoad = session.historyLoading && rows.isEmpty;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: session.reloadHistory,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        // Header + rows + footer (loader / end / empty state).
        itemCount: rows.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (final option in HistoryRange.values) ...[
                      ChoiceChip(
                        label: Text(option.label),
                        selected: range == option,
                        onSelected: (_) => session.setHistoryRange(option),
                        selectedColor: AppColors.primary,
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: range == option ? AppColors.primary : AppColors.line,
                        ),
                        labelStyle: TextStyle(
                          color: range == option ? Colors.white : AppColors.plum,
                          fontWeight: FontWeight.w800,
                        ),
                        showCheckmark: false,
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                _Summary(summary: summary),
                const SizedBox(height: 12),
                if (session.historyError != null) ...[
                  Text(
                    session.historyError!,
                    style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
          }
          if (index <= rows.length) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OrderCard(order: rows[index - 1], acting: false),
            );
          }
          if (firstLoad || session.historyLoading) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2.4),
              ),
            );
          }
          if (rows.isEmpty) {
            return Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Center(
                child: Text(
                  _emptyText(range),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                ),
              ),
            );
          }
          if (session.historyHasMore) {
            return Center(
              child: TextButton(
                onPressed: session.loadMoreHistory,
                child: const Text('Load more'),
              ),
            );
          }
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                'No more orders',
                style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
              ),
            ),
          );
        },
      ),
    );
  }

  String _emptyText(HistoryRange range) => switch (range) {
        HistoryRange.all =>
          'Orders this store accepted or rejected show up here.',
        HistoryRange.today => 'No completed orders for this store today.',
        HistoryRange.yesterday =>
          'No completed orders for this store yesterday.',
        HistoryRange.last7Days =>
          'No completed orders for this store in the last 7 days.',
        HistoryRange.thisMonth =>
          'No completed orders for this store this month.',
      };
}

class _Summary extends StatelessWidget {
  const _Summary({required this.summary});

  final HistorySummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          _Stat(label: 'Orders', value: '${summary.orders}'),
          _Stat(label: 'Delivered', value: '${summary.delivered}'),
          _Stat(label: 'Rejected', value: '${summary.rejected}'),
          _Stat(label: 'Sales', value: rupees(summary.sales), highlight: true),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: highlight ? AppColors.primary : AppColors.plum,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
