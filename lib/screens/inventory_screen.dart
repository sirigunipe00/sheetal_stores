import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _scroll = ScrollController();
  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter > 400) return;
    StoreScope.of(context).loadMoreInventory();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      StoreScope.of(context).setInventorySearch(value);
    });
    setState(() {});
  }

  Future<void> _openStockSheet(InventoryItem item) async {
    final result = await showModalBottomSheet<_StockEditResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StockEditSheet(item: item),
    );
    if (result == null || !mounted) return;
    final session = StoreScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await session.updateStock(
        item: item,
        qty: result.qty,
        add: result.add,
        isAvailable: result.isAvailable,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${updated.name}: stock is now ${updated.stockQty}${updated.inStock ? '' : ' (unavailable)'}.',
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(session.inventoryError ?? 'Could not save stock.')),
      );
    }
  }

  Future<void> _openAddProductSheet() async {
    final result = await showModalBottomSheet<_NewProductDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddProductSheet(),
    );
    if (result == null || !mounted) return;
    final session = StoreScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await session.createProduct(
        name: result.name,
        price: result.price,
        stockQty: result.stockQty,
        category: result.category,
        unit: result.unit,
        imageUrl: result.imageUrl,
        description: result.description,
      );
      final storeName = session.account?.warehouseName ?? 'this store';
      messenger.showSnackBar(
        SnackBar(
          content: Text('Added "${created.name}" (${created.stockQty} in stock) to $storeName.'),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(session.inventoryError ?? 'Could not add product.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final items = session.inventory;
    final summary = session.inventorySummary;
    final filter = session.inventoryFilter;
    final firstLoad = session.inventoryLoading && items.isEmpty;

    return Stack(
      children: [
        Column(
          children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search products or category',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final option in InventoryFilter.values) ...[
                      ChoiceChip(
                        label: Text(option.label),
                        selected: filter == option,
                        onSelected: (_) => session.setInventoryFilter(option),
                        selectedColor: AppColors.primary,
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: filter == option ? AppColors.primary : AppColors.line,
                        ),
                        labelStyle: TextStyle(
                          color: filter == option ? Colors.white : AppColors.plum,
                          fontWeight: FontWeight.w800,
                        ),
                        showCheckmark: false,
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: session.reloadInventory,
            child: ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
              itemCount: items.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _InventorySummaryBar(summary: summary),
                      const SizedBox(height: 12),
                      if (session.inventoryError != null) ...[
                        Text(
                          session.inventoryError!,
                          style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  );
                }

                if (index <= items.length) {
                  final item = items[index - 1];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _InventoryCard(
                      item: item,
                      saving: session.isSavingInventory(item.productId),
                      onTap: () => _openStockSheet(item),
                    ),
                  );
                }

                if (firstLoad || session.inventoryLoading) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2.4),
                    ),
                  );
                }

                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Center(
                      child: Text(
                        session.inventorySearch.isNotEmpty
                            ? 'No products match "${session.inventorySearch}".'
                            : _emptyText(filter),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                      ),
                    ),
                  );
                }

                if (session.inventoryHasMore) {
                  return Center(
                    child: TextButton(
                      onPressed: session.loadMoreInventory,
                      child: const Text('Load more'),
                    ),
                  );
                }

                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      'All products shown',
                      style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                    ),
                  ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      Positioned(
        right: 16,
        bottom: 16,
        child: FloatingActionButton.extended(
          heroTag: 'add-store-product',
          onPressed: _openAddProductSheet,
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add product', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
    ],
  );
  }

  String _emptyText(InventoryFilter filter) => switch (filter) {
        InventoryFilter.all => 'No active products found.',
        InventoryFilter.inStock => 'No products are in stock yet. Tap Add stock to add items received from admin.',
        InventoryFilter.outOfStock => 'Every active product is in stock.',
      };
}

class _InventorySummaryBar extends StatelessWidget {
  const _InventorySummaryBar({required this.summary});

  final InventorySummary summary;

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
          _Stat(label: 'Products', value: '${summary.total}'),
          _Stat(label: 'In stock', value: '${summary.inStock}', color: AppColors.online),
          _Stat(label: 'Out', value: '${summary.outOfStock}', color: AppColors.danger),
          _Stat(label: 'Units', value: '${summary.units}', color: AppColors.primary),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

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
              color: color ?? AppColors.plum,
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

class _InventoryCard extends StatelessWidget {
  const _InventoryCard({
    required this.item,
    required this.saving,
    required this.onTap,
  });

  final InventoryItem item;
  final bool saving;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badgeColor = item.inStock ? AppColors.online : AppColors.danger;
    final subtitle = [
      if (item.category.isNotEmpty) item.category,
      if (item.unit.isNotEmpty) item.unit,
      if (item.price > 0) rupees(item.price),
    ].join(' · ');

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: saving ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            item.inStock
                                ? 'In stock · ${item.stockQty}'
                                : item.stockQty > 0
                                    ? 'Paused · ${item.stockQty}'
                                    : 'Out of stock',
                            style: TextStyle(
                              color: badgeColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (saving) ...[
                          const SizedBox(width: 10),
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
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
        width: 58,
        height: 58,
        color: AppColors.page,
        child: url.isEmpty
            ? const Icon(Icons.icecream_outlined, color: AppColors.primary, size: 28)
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.icecream_outlined, color: AppColors.primary, size: 28),
              ),
      ),
    );
  }
}

class _StockEditResult {
  const _StockEditResult({
    required this.qty,
    required this.add,
    required this.isAvailable,
  });

  final int qty;
  final bool add;
  final bool isAvailable;
}

class _StockEditSheet extends StatefulWidget {
  const _StockEditSheet({required this.item});

  final InventoryItem item;

  @override
  State<_StockEditSheet> createState() => _StockEditSheetState();
}

class _StockEditSheetState extends State<_StockEditSheet> {
  final _qtyController = TextEditingController();
  bool _addMode = true;
  late bool _available;

  @override
  void initState() {
    super.initState();
    _available = true;
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  int get _entered => int.tryParse(_qtyController.text.trim()) ?? 0;

  int get _previewQty {
    final value = _entered < 0 ? 0 : _entered;
    return _addMode ? widget.item.stockQty + value : value;
  }

  void _switchMode(bool add) {
    if (_addMode == add) return;
    setState(() {
      _addMode = add;
      _qtyController.text = add ? '' : '${widget.item.stockQty}';
      if (!add) _available = widget.item.stockQty > 0 ? widget.item.isAvailable : true;
    });
  }

  void _pickQuick(int amount) {
    setState(() {
      _addMode = true;
      _qtyController.text = '$amount';
      _available = true;
    });
  }

  void _submit() {
    final text = _qtyController.text.trim();
    final value = int.tryParse(text);
    if (value == null || value < 0) return;
    if (_addMode && value == 0) return;
    Navigator.pop(
      context,
      _StockEditResult(
        qty: value,
        add: _addMode,
        isAvailable: _previewQty > 0 ? _available : false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final canSave = _qtyController.text.trim().isNotEmpty &&
        int.tryParse(_qtyController.text.trim()) != null &&
        (!_addMode || _entered > 0);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.item.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Current stock: ${widget.item.stockQty}',
                style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Add received stock')),
                      selected: _addMode,
                      onSelected: (_) => _switchMode(true),
                      selectedColor: AppColors.primary,
                      backgroundColor: Colors.white,
                      labelStyle: TextStyle(
                        color: _addMode ? Colors.white : AppColors.plum,
                        fontWeight: FontWeight.w800,
                      ),
                      showCheckmark: false,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Set exact stock')),
                      selected: !_addMode,
                      onSelected: (_) => _switchMode(false),
                      selectedColor: AppColors.primary,
                      backgroundColor: Colors.white,
                      labelStyle: TextStyle(
                        color: !_addMode ? Colors.white : AppColors.plum,
                        fontWeight: FontWeight.w800,
                      ),
                      showCheckmark: false,
                    ),
                  ),
                ],
              ),
              if (_addMode) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final amount in const [5, 10, 20, 50, 100])
                      ActionChip(
                        label: Text('+$amount'),
                        onPressed: () => _pickQuick(amount),
                        backgroundColor: AppColors.page,
                        side: const BorderSide(color: AppColors.line),
                        labelStyle: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                autofocus: true,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: _addMode ? 'Quantity received from admin' : 'Total stock at this store',
                  hintText: _addMode ? 'e.g. 20' : 'e.g. 50',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'New stock: $_previewQty',
                style: const TextStyle(
                  color: AppColors.purple,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_previewQty > 0)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Available for customers',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  value: _available,
                  activeThumbColor: AppColors.online,
                  onChanged: (value) => setState(() => _available = value),
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: canSave ? _submit : null,
                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                  child: Text(_addMode ? 'Add to store stock' : 'Save stock'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewProductDraft {
  const _NewProductDraft({
    required this.name,
    required this.price,
    required this.stockQty,
    this.category,
    this.unit,
    this.imageUrl,
    this.description,
  });

  final String name;
  final num price;
  final int stockQty;
  final String? category;
  final String? unit;
  final String? imageUrl;
  final String? description;
}

class _AddProductSheet extends StatefulWidget {
  const _AddProductSheet();

  @override
  State<_AddProductSheet> createState() => _AddProductSheetState();
}

class _AddProductSheetState extends State<_AddProductSheet> {
  static const _commonCategories = [
    'Kulfi',
    'Cone',
    'Big Cup',
    'Family Pack',
    'Candy',
    'Home Pack Tub',
    'Namkeen',
    'Sweets',
    'Flavoured Milk',
  ];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _unit = TextEditingController();
  final _price = TextEditingController();
  final _stock = TextEditingController(text: '10');
  final _imageUrl = TextEditingController();
  final _description = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    _unit.dispose();
    _price.dispose();
    _stock.dispose();
    _imageUrl.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final price = num.parse(_price.text.trim());
    final qty = int.parse(_stock.text.trim());
    Navigator.pop(
      context,
      _NewProductDraft(
        name: _name.text.trim(),
        price: price,
        stockQty: qty,
        category: _category.text.trim(),
        unit: _unit.text.trim(),
        imageUrl: _imageUrl.text.trim(),
        description: _description.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add new product',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Saved directly under this store\'s inventory.',
                  style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Product name *',
                    hintText: 'e.g. Kesar Pista Kulfi',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a product name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _category,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    hintText: 'e.g. Kulfi, Cone, Namkeen',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final cat in _commonCategories)
                      ActionChip(
                        label: Text(cat),
                        onPressed: () => setState(() => _category.text = cat),
                        backgroundColor: AppColors.page,
                        side: const BorderSide(color: AppColors.line),
                        labelStyle: const TextStyle(
                          color: AppColors.plum,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Price (₹) *',
                          hintText: '50',
                        ),
                        validator: (v) {
                          final parsed = num.tryParse(v?.trim() ?? '');
                          if (parsed == null || parsed < 0) return 'Valid price';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _stock,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(
                          labelText: 'Initial stock *',
                          hintText: '20',
                        ),
                        validator: (v) {
                          final parsed = int.tryParse(v?.trim() ?? '');
                          if (parsed == null || parsed < 0) return 'Valid qty';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _unit,
                  decoration: const InputDecoration(
                    labelText: 'Unit / Pack size',
                    hintText: 'e.g. 100 ml, Pack of 12',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _imageUrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Image URL (optional)',
                    hintText: 'https://...',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Save product to store inventory'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
