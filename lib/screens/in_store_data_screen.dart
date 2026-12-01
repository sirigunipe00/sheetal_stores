import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/state/store_scope.dart';

enum _InwardMode { restock, newProduct }

class InStoreDataScreen extends StatefulWidget {
  const InStoreDataScreen({super.key});

  @override
  State<InStoreDataScreen> createState() => _InStoreDataScreenState();
}

class _InStoreDataScreenState extends State<InStoreDataScreen> {
  _InwardMode _mode = _InwardMode.restock;

  // Restock existing form
  final _searchController = TextEditingController();
  final _qtyController = TextEditingController(text: '10');
  final _sourceController = TextEditingController(text: 'Store Inward Scan');

  // New product form
  final _barcodeController = TextEditingController();
  final _nameController = TextEditingController();
  final _categoryController = TextEditingController();
  final _unitController = TextEditingController();
  final _priceController = TextEditingController();
  final _openingStockController = TextEditingController(text: '20');

  List<InventoryItem> _products = const [];
  List<StockLogEntry> _logs = const [];
  InventoryItem? _selected;
  int _qty = 10;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _errorDetail;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _qtyController.dispose();
    _sourceController.dispose();
    _barcodeController.dispose();
    _nameController.dispose();
    _categoryController.dispose();
    _unitController.dispose();
    _priceController.dispose();
    _openingStockController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final session = StoreScope.of(context);
    setState(() {
      _loading = true;
      _error = null;
      _errorDetail = null;
    });
    try {
      await session.reloadInventory();
      final logs = await session.fetchStockLogs(limit: 40);
      if (!mounted) return;
      final products = session.inventory;
      setState(() {
        _products = products;
        _logs = logs;
        if (_selected != null) {
          _selected = products.cast<InventoryItem?>().firstWhere(
                (p) => p?.productId == _selected!.productId,
                orElse: () => null,
              );
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = explainError(e);
        _errorDetail = kDebugMode ? e.toString() : null;
      });
    }
  }

  List<InventoryItem> get _filteredProducts {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return _products.take(6).toList();
    final cleanId = q.replaceFirst('sku-', '');
    return _products
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q) ||
              p.productId.toString() == cleanId,
        )
        .take(8)
        .toList();
  }

  void _setQty(int value) {
    final next = value < 1 ? 1 : value;
    setState(() {
      _qty = next;
      _qtyController.text = '$next';
    });
  }

  Future<void> _openScanner({bool forNewProduct = false}) async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _BarcodeScannerPage()),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    final clean = code.trim();

    if (forNewProduct) {
      setState(() => _barcodeController.text = clean);
      return;
    }

    final session = StoreScope.of(context);
    try {
      final found = await session.findProductByBarcode(clean);
      if (!mounted) return;
      if (found != null) {
        setState(() {
          _mode = _InwardMode.restock;
          _selected = found;
          _searchController.text = found.name;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Matched ${found.name} (Stock: ${found.stockQty} pcs)')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No product found for barcode "$clean".'),
            action: SnackBarAction(
              label: 'Add New',
              onPressed: () {
                setState(() {
                  _mode = _InwardMode.newProduct;
                  _barcodeController.text = clean;
                });
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(explainError(e))));
    }
  }

  Future<void> _submitRestock(int delta) async {
    final product = _selected;
    if (product == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Scan or select a product first.')),
      );
      return;
    }
    if (delta <= 0 || _saving) return;
    final session = StoreScope.of(context);
    setState(() => _saving = true);
    try {
      final entry = await session.logInwardStock(
        productId: product.productId,
        qty: delta,
        source: _sourceController.text.trim().isEmpty
            ? 'Store Inward Scan'
            : _sourceController.text.trim(),
      );
      if (!mounted) return;
      final updatedProducts = _products
          .map(
            (p) => p.productId == product.productId
                ? p.copyWith(stockQty: entry.newQty, isAvailable: entry.newQty > 0)
                : p,
          )
          .toList();
      setState(() {
        _products = updatedProducts;
        _selected = updatedProducts.cast<InventoryItem?>().firstWhere(
              (p) => p?.productId == product.productId,
              orElse: () => product.copyWith(
                stockQty: entry.newQty,
                isAvailable: entry.newQty > 0,
              ),
            );
        _logs = [entry, ..._logs];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added +$delta to ${entry.productName} (${entry.previousQty} → ${entry.newQty} pcs)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(explainError(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submitNewProduct() async {
    final name = _nameController.text.trim();
    final price = num.tryParse(_priceController.text.trim()) ?? 0;
    final stockQty = int.tryParse(_openingStockController.text.trim()) ?? 0;

    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid product name.')),
      );
      return;
    }
    if (price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a selling price greater than 0.')),
      );
      return;
    }
    if (_saving) return;

    final session = StoreScope.of(context);
    setState(() => _saving = true);
    try {
      final created = await session.createProduct(
        name: name,
        price: price,
        stockQty: stockQty < 0 ? 0 : stockQty,
        category: _categoryController.text.trim(),
        unit: _unitController.text.trim(),
        barcode: _barcodeController.text.trim(),
      );
      final logs = await session.fetchStockLogs(limit: 40);
      if (!mounted) return;
      _barcodeController.clear();
      _nameController.clear();
      _categoryController.clear();
      _unitController.clear();
      _priceController.clear();
      _openingStockController.text = '20';
      setState(() {
        _products = session.inventory;
        _logs = logs;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Created "${created.name}" with ${created.stockQty} pcs in inventory.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(explainError(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('In Store Data')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text(
              'In Store Data',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            const Text(
              'Scan barcodes or add incoming stock directly to store inventory',
              style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ModeTab(
                    label: 'Restock Existing',
                    icon: Icons.qr_code_scanner_rounded,
                    selected: _mode == _InwardMode.restock,
                    onTap: () => setState(() => _mode = _InwardMode.restock),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ModeTab(
                    label: 'New Product',
                    icon: Icons.add_box_outlined,
                    selected: _mode == _InwardMode.newProduct,
                    onTap: () => setState(() => _mode = _InwardMode.newProduct),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _loading ? null : _load,
                          child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    if (_errorDetail != null)
                      Text(
                        _errorDetail!,
                        style: const TextStyle(color: AppColors.muted, fontSize: 11),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_mode == _InwardMode.restock)
              _buildRestockCard()
            else
              _buildNewProductCard(),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'In-Store Scanned Stock Log (${_logs.length})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
                const Text(
                  'Auto-updates Inventory',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_logs.isEmpty && !_loading)
              const Material(
                color: Colors.white,
                borderRadius: BorderRadius.all(Radius.circular(16)),
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No stock scans logged yet. Scan or add stock above and it will appear here and in Inventory immediately.',
                    style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                  ),
                ),
              )
            else
              for (final log in _logs) ...[
                _StockLogCard(log: log),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildRestockCard() {
    final selected = _selected;
    final matches = _filteredProducts;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilledButton.icon(
            onPressed: _openScanner,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scan Product Barcode / QR'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.purple,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Or Search Product / SKU',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Type product name or SKU (e.g. SKU-12)',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 10),
          if (_loading && _products.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            )
          else if (selected != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.inventory_2_rounded, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected.name,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                        ),
                        Text(
                          'SKU-${selected.productId} • Current Stock: ${selected.stockQty} pcs',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _selected = null),
                    child: const Text('Change', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ] else if (matches.isEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No matching products found. Switch to "New Product" to add it.',
                style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
              ),
            ),
          ] else ...[
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF9F8FC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < matches.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      dense: true,
                      title: Text(
                        matches[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                      subtitle: Text(
                        'SKU-${matches[i].productId} • Stock: ${matches[i].stockQty} pcs',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.add_circle_outline_rounded,
                        color: AppColors.primary,
                      ),
                      onTap: () => setState(() => _selected = matches[i]),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Text(
            'Quantity to Add',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final preset in const [5, 10, 25, 50])
                ChoiceChip(
                  label: Text(
                    '+$preset',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: _qty == preset ? Colors.white : AppColors.ink,
                    ),
                  ),
                  selected: _qty == preset,
                  selectedColor: AppColors.primary,
                  backgroundColor: const Color(0xFFF6F5FA),
                  showCheckmark: false,
                  onSelected: (_) => _setQty(preset),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _StepButton(
                icon: Icons.remove,
                onTap: _qty > 1 ? () => _setQty(_qty - 1) : null,
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 84,
                child: TextField(
                  controller: _qtyController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onChanged: (v) {
                    final parsed = int.tryParse(v.trim());
                    if (parsed != null && parsed > 0) setState(() => _qty = parsed);
                  },
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _StepButton(
                icon: Icons.add,
                onTap: () => _setQty(_qty + 1),
              ),
              const SizedBox(width: 12),
              if (selected != null)
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                      children: [
                        TextSpan(text: '${selected.stockQty} → '),
                        TextSpan(
                          text: '${selected.stockQty + _qty} pcs',
                          style: const TextStyle(
                            color: AppColors.online,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Source / Batch Note',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _sourceController,
            decoration: InputDecoration(
              hintText: 'e.g. Store Inward Scan, Morning Dispatch',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton(
                onPressed: (_saving || selected == null) ? null : () => _submitRestock(1),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('+1 Unit', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: (_saving || selected == null) ? null : () => _submitRestock(_qty),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    _saving ? 'Saving...' : 'Add +$_qty to Inventory',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNewProductCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Barcode (optional)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _barcodeController,
                  decoration: InputDecoration(
                    hintText: 'Scan or type product barcode',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _openScanner(forNewProduct: true),
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                label: const Text('Scan'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Product Name *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: 'e.g. Belgian Chocolate Tub 500ml',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Category', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _categoryController,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        hintText: 'e.g. Tubs',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Unit / Pack', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _unitController,
                      decoration: InputDecoration(
                        hintText: 'e.g. 500 ml',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Selling Price (₹) *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _priceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        hintText: '199',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Opening Stock *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _openingStockController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: '20',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _submitNewProduct,
            icon: const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Saving...' : 'Create Product & Add to Inventory'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? AppColors.primary : AppColors.line),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? Colors.white : AppColors.ink),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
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

class _StockLogCard extends StatelessWidget {
  const _StockLogCard({required this.log});

  final StockLogEntry log;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    log.productName,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.online,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '+${log.deltaQty} Scanned',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Scan ID: ${log.scanCode} • SKU-${log.productId}',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Stock updated: ${log.previousQty} → ${log.newQty} pcs',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Scanned by ${log.scannedByName} • ${log.source}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatWhen(log.createdAt),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: onTap == null ? AppColors.muted : AppColors.ink),
      ),
    );
  }
}

class _BarcodeScannerPage extends StatefulWidget {
  const _BarcodeScannerPage();

  @override
  State<_BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<_BarcodeScannerPage> {
  final _controller = MobileScannerController();
  bool _handled = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scan Barcode / QR', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            onPressed: () {
              _controller.toggleTorch();
              setState(() => _torchOn = !_torchOn);
            },
            icon: Icon(
              _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (_handled) return;
              for (final barcode in capture.barcodes) {
                final raw = barcode.rawValue?.trim();
                if (raw != null && raw.isNotEmpty) {
                  _handled = true;
                  Navigator.of(context).pop(raw);
                  return;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 260,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.primary, width: 3),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          const Positioned(
            left: 24,
            right: 24,
            bottom: 48,
            child: Text(
              'Point camera at the product barcode or SKU QR code',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
