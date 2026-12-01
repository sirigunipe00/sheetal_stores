import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class TopProductsScreen extends StatefulWidget {
  const TopProductsScreen({super.key});

  @override
  State<TopProductsScreen> createState() => _TopProductsScreenState();
}

class _TopProductsScreenState extends State<TopProductsScreen> {
  int _days = 30;
  String? _category;
  TopProductsReport? _report;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await StoreScope.of(context).fetchTopProducts(
        days: _days,
        category: _category,
      );
      if (!mounted) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = explainError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = StoreScope.of(context).account?.warehouseCode ?? '';
    final report = _report;
    final maxSold = report != null && report.items.isNotEmpty
        ? report.items.first.unitsSold
        : 1;

    return Scaffold(
      appBar: AppBar(title: const Text('Most Products Sale Data')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Most Products Sale Data',
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${code.isNotEmpty ? '$code • ' : ''}Best-selling SKUs by units & revenue',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                DropdownButton<int>(
                  value: _days,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 7, child: Text('7d')),
                    DropdownMenuItem(value: 30, child: Text('30d')),
                    DropdownMenuItem(value: 90, child: Text('90d')),
                  ],
                  onChanged: (d) {
                    if (d == null) return;
                    setState(() => _days = d);
                    _load();
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700))
            else if (_loading && report == null)
              const Padding(
                padding: EdgeInsets.only(top: 56),
                child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
              )
            else if (report != null) ...[
              Row(
                children: [
                  Expanded(
                    child: _SummaryCard(
                      value: '${report.totalUnits}',
                      label: 'Units Sold',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryCard(
                      value: _compactRupees(report.totalRevenue),
                      label: 'Sales Value',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryCard(
                      value: '#1',
                      label: report.items.isNotEmpty
                          ? report.items.first.name.split(' ').first
                          : '—',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (report.categories.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(
                          'All',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _category == null ? Colors.white : AppColors.ink,
                          ),
                        ),
                        selected: _category == null,
                        selectedColor: AppColors.primary,
                        backgroundColor: Colors.white,
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _category = null);
                          _load();
                        },
                      ),
                      for (final cat in report.categories) ...[
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            cat,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: _category == cat ? Colors.white : AppColors.ink,
                            ),
                          ),
                          selected: _category == cat,
                          selectedColor: AppColors.primary,
                          backgroundColor: Colors.white,
                          showCheckmark: false,
                          onSelected: (_) {
                            setState(() => _category = cat);
                            _load();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (report.items.isEmpty)
                const Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.all(Radius.circular(18)),
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No product sales recorded in this period yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                    ),
                  ),
                )
              else
                for (var i = 0; i < report.items.length; i++) ...[
                  _TopProductCard(
                    rank: i + 1,
                    item: report.items[i],
                    ratio: maxSold > 0 ? report.items[i].unitsSold / maxSold : 0,
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ],
        ),
      ),
    );
  }

  static String _compactRupees(int amount) {
    if (amount >= 100000) return '₹${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000) return '₹${(amount / 1000).toStringAsFixed(1)}k';
    return rupees(amount);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopProductCard extends StatelessWidget {
  const _TopProductCard({
    required this.rank,
    required this.item,
    required this.ratio,
  });

  final int rank;
  final TopProductSale item;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final stockColor = item.stockQty <= 0
        ? AppColors.danger
        : item.stockQty <= 20
            ? AppColors.warning
            : AppColors.online;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: rank == 1
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '#$rank',
                    style: TextStyle(
                      color: rank == 1 ? Colors.white : AppColors.primary,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        [
                          'SKU-${item.productId}',
                          if (item.category.isNotEmpty) item.category,
                        ].join(' • '),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: stockColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Stock: ${item.stockQty}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: ratio.clamp(0.05, 1.0),
                      minHeight: 7,
                      backgroundColor: const Color(0xFFECE9F2),
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${item.unitsSold} sold',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Unit Price: ${rupees(item.unitPrice)}',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  'Revenue: ${rupees(item.revenue)}',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
