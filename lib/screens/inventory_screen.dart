import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/screens/in_store_data_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  bool _bootstrapped = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bootstrapped) return;
    _bootstrapped = true;
    final session = StoreScope.of(context);
    _search.text = session.inventorySearch;
    if (session.inventory.isEmpty && !session.inventoryLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) StoreScope.of(context).reloadInventory();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 320) {
      StoreScope.of(context).loadMoreInventory();
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      StoreScope.of(context).setInventorySearch(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final summary = session.inventorySummary;
    final items = session.inventory;
    final code = session.account?.warehouseCode ?? '';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Inventory',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (code.isNotEmpty) code,
                        '${summary.total} SKUs',
                        '${summary.units} present units',
                      ].join(' • '),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const InStoreDataScreen()),
                  );
                },
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                label: const Text(
                  'In Store Scan',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search product, SKU or category...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                        session.setInventorySearch('');
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppColors.line.withValues(alpha: 0.9)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppColors.line.withValues(alpha: 0.9)),
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(
            children: [
              for (final filter in InventoryFilter.values) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      '${filter.label} (${_countFor(filter, summary)})',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: session.inventoryFilter == filter
                            ? Colors.white
                            : AppColors.ink,
                      ),
                    ),
                    selected: session.inventoryFilter == filter,
                    selectedColor: AppColors.primary,
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: session.inventoryFilter == filter
                          ? AppColors.primary
                          : AppColors.line,
                    ),
                    showCheckmark: false,
                    onSelected: (_) => session.setInventoryFilter(filter),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: session.reloadInventory,
            child: ListView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
              children: [
                if (session.inventoryError != null) ...[
                  Text(
                    session.inventoryError!,
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (items.isEmpty && session.inventoryLoading)
                  const Padding(
                    padding: EdgeInsets.only(top: 56),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.primary),
                    ),
                  )
                else if (items.isEmpty)
                  _EmptyInventory(hasSearch: session.inventorySearch.isNotEmpty)
                else ...[
                  for (final item in items) ...[
                    _StockCard(item: item),
                    const SizedBox(height: 10),
                  ],
                  if (session.inventoryHasMore)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: session.inventoryLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppColors.primary,
                                ),
                              )
                            : OutlinedButton(
                                onPressed: session.loadMoreInventory,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(horizontal: 20),
                                ),
                                child: const Text('Load more products'),
                              ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  int _countFor(InventoryFilter filter, InventorySummary summary) => switch (filter) {
        InventoryFilter.all => summary.total,
        InventoryFilter.inStock => summary.inStock,
        InventoryFilter.lowStock => summary.lowStock,
        InventoryFilter.outOfStock => summary.outOfStock,
      };
}

class _StockCard extends StatelessWidget {
  const _StockCard({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context) {
    final (badgeLabel, badgeColor) = !item.inStock
        ? ('Out of Stock', AppColors.danger)
        : item.isLowStock
            ? ('Low Stock', AppColors.warning)
            : ('In Stock', AppColors.online);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            _ProductThumb(url: item.imageUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      'SKU-${item.productId}',
                      if (item.category.isNotEmpty) item.category,
                      rupees(item.price),
                    ].join(' • '),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Present Stock: ${item.stockQty}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                badgeLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductThumb extends StatelessWidget {
  const _ProductThumb({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 56,
        height: 56,
        color: const Color(0xFFF6F5FA),
        child: url.isEmpty
            ? const Icon(Icons.icecream_outlined, color: AppColors.muted)
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.icecream_outlined, color: AppColors.muted),
              ),
      ),
    );
  }
}

class _EmptyInventory extends StatelessWidget {
  const _EmptyInventory({required this.hasSearch});

  final bool hasSearch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 56),
      child: Column(
        children: [
          const Icon(Icons.inventory_2_outlined, size: 52, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(
            hasSearch ? 'No matching products' : 'No products in this filter',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            hasSearch
                ? 'Try a different product name or SKU.'
                : 'Add incoming stock from Store → In Store Data.',
            style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
