import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/core/widgets/ice_cream_loader.dart';
import 'package:sheetal_stores/data/admin/admin_inventory_repository.dart';
import 'package:sheetal_stores/data/models/warehouse.dart';
import 'package:sheetal_stores/features/admin/presentation/add_product_sheet.dart';
import 'package:sheetal_stores/data/admin/admin_repository.dart';
import 'package:sheetal_stores/models/inventory_item.dart';

/// Admin Inventory — per-store stock from `warehouse_inventory`.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _repo = AdminInventoryRepository();
  final _catalogRepo = AdminRepository();
  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  List<Warehouse> _stores = const [];
  Warehouse? _selectedStore;
  InventorySummary _summary = const InventorySummary();
  List<InventoryItem> _items = const [];
  InventoryFilter _filter = InventoryFilter.all;
  String _sort = 'name_asc';
  String _query = '';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  int _lowStockThreshold = 20;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _bootstrap();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loadingMore || !_hasMore) return;
    if (_scroll.position.extentAfter < 320) {
      unawaited(_loadMore());
    }
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final stores = await _repo.fetchStores();
      if (!mounted) return;
      setState(() {
        _stores = stores;
        _selectedStore = stores.isEmpty ? null : stores.first;
      });
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _reload() async {
    final store = _selectedStore;
    if (store == null) {
      setState(() {
        _items = const [];
        _summary = const InventorySummary();
        _loading = false;
        _error = 'No active stores found.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _repo.fetchInventory(
        warehouseId: store.id,
        search: _query,
        filter: _filter,
        sort: _sort,
        offset: 0,
      );
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _summary = page.summary;
        _hasMore = page.hasMore;
        _lowStockThreshold = page.lowStockThreshold;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    final store = _selectedStore;
    if (store == null || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.fetchInventory(
        warehouseId: store.id,
        search: _query,
        filter: _filter,
        sort: _sort,
        offset: _items.length,
      );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...page.items];
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      _query = value.trim();
      _reload();
    });
  }

  Future<void> _openAdjust(InventoryItem item) async {
    final store = _selectedStore;
    if (store == null) return;
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AdjustStockSheet(
        item: item,
        warehouse: store,
        lowStockThreshold: _lowStockThreshold,
        repository: _repo,
      ),
    );
    if (changed == true && mounted) {
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Stock updated'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openLogs() async {
    final store = _selectedStore;
    if (store == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => _StockLogsSheet(
        warehouse: store,
        repository: _repo,
      ),
    );
  }

  Future<void> _openAddProduct() async {
    final created = await AddProductSheet.show(
      context,
      repository: _catalogRepo,
      categories: const [],
    );
    if (created == true) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.pageGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          automaticallyImplyLeading: !widget.embedded,
          iconTheme: const IconThemeData(color: AppColors.royalPurple),
          title: const Text(
            'Inventory',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.royalPurple,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Stock history',
              onPressed: _selectedStore == null ? null : _openLogs,
              icon: const Icon(Icons.history_rounded),
            ),
            IconButton(
              tooltip: 'Add catalogue product',
              onPressed: _openAddProduct,
              icon: const Icon(Icons.add_box_outlined),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: DropdownButtonFormField<String>(
                value: _selectedStore?.id,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Store',
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.borderPink),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.borderPink),
                  ),
                ),
                items: [
                  for (final s in _stores)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text('${s.name} (${s.code})'),
                    ),
                ],
                onChanged: (id) {
                  if (id == null) return;
                  Warehouse? store;
                  for (final s in _stores) {
                    if (s.id == id) {
                      store = s;
                      break;
                    }
                  }
                  if (store == null) return;
                  setState(() => _selectedStore = store);
                  _reload();
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Search products',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.borderPink),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.borderPink),
                  ),
                ),
              ),
            ),
            if (!_loading && _error == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: _SummaryRow(summary: _summary),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final f in InventoryFilter.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(f.label),
                                selected: _filter == f,
                                selectedColor: AppColors.primary,
                                checkmarkColor: Colors.white,
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _filter == f
                                      ? Colors.white
                                      : AppColors.royalPurple,
                                ),
                                side: BorderSide(
                                  color: _filter == f
                                      ? AppColors.primary
                                      : AppColors.linePink,
                                ),
                                onSelected: (_) {
                                  setState(() => _filter = f);
                                  _reload();
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Sort',
                    initialValue: _sort,
                    onSelected: (v) {
                      setState(() => _sort = v);
                      _reload();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'name_asc', child: Text('Name A–Z')),
                      PopupMenuItem(value: 'name_desc', child: Text('Name Z–A')),
                      PopupMenuItem(
                        value: 'stock_asc',
                        child: Text('Stock low → high'),
                      ),
                      PopupMenuItem(
                        value: 'stock_desc',
                        child: Text('Stock high → low'),
                      ),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.sort_rounded, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: IceCreamLoader(label: 'Loading inventory…'));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFE53935)),
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _reload, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Text(
          'No products match this filter.',
          style: TextStyle(color: AppColors.softMuted, fontWeight: FontWeight.w600),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      color: AppColors.primary,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final item = _items[index];
          return _InventoryTile(
            item: item,
            lowStockThreshold: _lowStockThreshold,
            onTap: () => _openAdjust(item),
          );
        },
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.summary});

  final InventorySummary summary;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatChip(label: 'Total', value: '${summary.total}', color: AppColors.royalPurple),
        const SizedBox(width: 8),
        _StatChip(label: 'In stock', value: '${summary.inStock}', color: const Color(0xFF059669)),
        const SizedBox(width: 8),
        _StatChip(label: 'Low', value: '${summary.lowStock}', color: const Color(0xFFD97706)),
        const SizedBox(width: 8),
        _StatChip(label: 'Out', value: '${summary.outOfStock}', color: const Color(0xFFDC2626)),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderPink),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.softMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InventoryTile extends StatelessWidget {
  const _InventoryTile({
    required this.item,
    required this.lowStockThreshold,
    required this.onTap,
  });

  final InventoryItem item;
  final int lowStockThreshold;
  final VoidCallback onTap;

  Color get _statusColor {
    if (!item.inStock) return const Color(0xFFDC2626);
    if (item.stockQty <= lowStockThreshold) return const Color(0xFFD97706);
    return const Color(0xFF059669);
  }

  String get _statusLabel {
    if (!item.inStock) return 'Out of stock';
    if (item.stockQty <= lowStockThreshold) return 'Low stock';
    return 'In stock';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderPink),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: item.imageUrl.isEmpty
                      ? Container(
                          color: const Color(0xFFFFF0F7),
                          child: const Icon(
                            Icons.icecream_outlined,
                            color: AppColors.primary,
                          ),
                        )
                      : Image.network(
                          item.imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: const Color(0xFFFFF0F7),
                            child: const Icon(
                              Icons.icecream_outlined,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppColors.deepInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${rupees(item.price)} · ${item.unit.isEmpty ? 'Pack' : item.unit}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.softMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Stock ${item.stockQty} · Threshold ≤ $lowStockThreshold',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.deepInk,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdjustStockSheet extends StatefulWidget {
  const _AdjustStockSheet({
    required this.item,
    required this.warehouse,
    required this.lowStockThreshold,
    required this.repository,
  });

  final InventoryItem item;
  final Warehouse warehouse;
  final int lowStockThreshold;
  final AdminInventoryRepository repository;

  @override
  State<_AdjustStockSheet> createState() => _AdjustStockSheetState();
}

class _AdjustStockSheetState extends State<_AdjustStockSheet> {
  AdminStockMode _mode = AdminStockMode.add;
  final _qtyCtrl = TextEditingController(text: '1');
  final _reasonCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final qty = int.tryParse(_qtyCtrl.text.trim());
    if (qty == null || qty < 0 || (_mode != AdminStockMode.set && qty <= 0)) {
      setState(() => _error = 'Enter a valid quantity.');
      return;
    }

    if (_mode == AdminStockMode.reduce) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm stock reduction'),
          content: Text(
            'Reduce "${widget.item.name}" by $qty from ${widget.warehouse.name}?\n\n'
            'Current: ${widget.item.stockQty}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reduce'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.adjustStock(
        warehouseId: widget.warehouse.id,
        productId: widget.item.productId,
        mode: _mode,
        qty: qty,
        reason: _reasonCtrl.text.trim().isEmpty ? null : _reasonCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.linePink,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                widget.item.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: AppColors.royalPurple,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.warehouse.name} · ${rupees(widget.item.price)} · '
                'Stock ${widget.item.stockQty} · Threshold ≤ ${widget.lowStockThreshold}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.softMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in AdminStockMode.values)
                    ChoiceChip(
                      label: Text(switch (m) {
                        AdminStockMode.add => 'Add stock',
                        AdminStockMode.reduce => 'Reduce stock',
                        AdminStockMode.set => 'Set quantity',
                      }),
                      selected: _mode == m,
                      selectedColor: AppColors.primary,
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _mode == m ? Colors.white : AppColors.royalPurple,
                      ),
                      onSelected: (_) => setState(() => _mode = m),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _qtyCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: _mode == AdminStockMode.set
                      ? 'New stock quantity'
                      : 'Quantity',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reasonCtrl,
                decoration: InputDecoration(
                  labelText: 'Reason (optional)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFE53935),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Save stock change',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StockLogsSheet extends StatefulWidget {
  const _StockLogsSheet({
    required this.warehouse,
    required this.repository,
  });

  final Warehouse warehouse;
  final AdminInventoryRepository repository;

  @override
  State<_StockLogsSheet> createState() => _StockLogsSheetState();
}

class _StockLogsSheetState extends State<_StockLogsSheet> {
  bool _loading = true;
  String? _error;
  List<AdminStockLog> _logs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final logs = await widget.repository.fetchStockLogs(
        warehouseId: widget.warehouse.id,
      );
      if (!mounted) return;
      setState(() {
        _logs = logs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Text(
              'Stock history · ${widget.warehouse.name}',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.royalPurple,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: IceCreamLoader(label: 'Loading logs…'))
                  : _error != null
                      ? Center(child: Text(_error!))
                      : _logs.isEmpty
                          ? const Center(child: Text('No stock movements yet.'))
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                              itemCount: _logs.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, i) {
                                final log = _logs[i];
                                final delta = log.qtyAdded;
                                final color = delta >= 0
                                    ? const Color(0xFF059669)
                                    : const Color(0xFFDC2626);
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF8FB),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppColors.borderPink),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        log.productName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${delta >= 0 ? '+' : ''}$delta  ·  '
                                        '${log.previousQty} → ${log.newQty}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: color,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${log.source} · ${log.scannedByName}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.softMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
