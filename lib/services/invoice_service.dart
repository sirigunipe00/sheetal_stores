import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_account.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/widgets/sheetal_mart_logo.dart';

class StoreInvoice {
  const StoreInvoice._();

  static const _gstinFallback = '36AABCS1429B1ZB';

  static String fileName(StoreOrder order) {
    final safe = order.invoiceLabel.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return 'Sheetal_Invoice_$safe';
  }

  static Future<pw.MemoryImage?> _loadLogo() async {
    try {
      final data = await rootBundle.load(SheetalMartLogo.asset);
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> buildPdf(StoreOrder order, StoreAccount? store) async {
    final total = order.total.toDouble();
    final gst = _round2(total * 5 / 105);
    final half = _round2(gst / 2);
    final taxable = _round2(total - gst);
    final sellerName = _text(store?.warehouseName, 'Sheetal Ice Cream');
    final sellerAddress = [
      store?.warehouseAddress,
      store?.warehouseCity,
    ].where((part) => part != null && part.trim().isNotEmpty).join(', ');
    final sellerPhone = _text(store?.warehousePhone, '+91 73000 51000');
    final gstin = _text(store?.gstin, _gstinFallback);

    final logo = await _loadLogo();

    final doc = pw.Document(
      title: 'Invoice ${order.invoiceLabel}',
      author: 'Sheetal Ice Cream',
    );

    const pink = PdfColor.fromInt(0xFFDA3A7B);
    const ink = PdfColor.fromInt(0xFF2D1A4F);
    const muted = PdfColor.fromInt(0xFF6B5F85);
    const line = PdfColor.fromInt(0xFFF3CEE6);

    String rs(num value) => 'Rs. ${value.toStringAsFixed(2)}';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'TAX INVOICE',
                    style: pw.TextStyle(
                      color: pink,
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(sellerName, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: ink)),
                  pw.Text(sellerAddress.isEmpty ? 'Sheetal Ice Cream' : sellerAddress, style: const pw.TextStyle(fontSize: 10, color: muted)),
                  pw.Text(sellerPhone, style: const pw.TextStyle(fontSize: 10, color: muted)),
                  pw.Text('GSTIN: $gstin', style: const pw.TextStyle(fontSize: 10, color: muted)),
                  if ((store?.warehouseCode ?? '').isNotEmpty)
                    pw.Text('Store code: ${store!.warehouseCode}', style: const pw.TextStyle(fontSize: 10, color: muted)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  if (logo != null) ...[
                    pw.ClipRRect(
                      horizontalRadius: 8,
                      verticalRadius: 8,
                      child: pw.Image(logo, width: 56, height: 56),
                    ),
                    pw.SizedBox(height: 6),
                  ],
                  pw.Text(order.invoiceLabel, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: ink)),
                  pw.Text('Order #${order.orderNumber}', style: const pw.TextStyle(fontSize: 10, color: muted)),
                  pw.Text(formatWhen(order.createdAt), style: const pw.TextStyle(fontSize: 10, color: muted)),
                  pw.Text(order.paymentLabel, style: const pw.TextStyle(fontSize: 10, color: muted)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: line),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Billed to', style: pw.TextStyle(fontSize: 9, color: muted, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Text(order.customerName, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: ink)),
                if (order.customerPhone.isNotEmpty)
                  pw.Text(order.customerPhone, style: const pw.TextStyle(fontSize: 10, color: muted)),
                pw.Text(order.address.isEmpty ? '-' : order.address, style: const pw.TextStyle(fontSize: 10, color: ink)),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: pink),
            cellStyle: const pw.TextStyle(fontSize: 10, color: ink),
            cellAlignment: pw.Alignment.centerLeft,
            headerAlignment: pw.Alignment.centerLeft,
            columnWidths: {
              0: const pw.FlexColumnWidth(4),
              1: const pw.FlexColumnWidth(1.2),
              2: const pw.FlexColumnWidth(1.4),
              3: const pw.FlexColumnWidth(1.6),
            },
            headers: const ['Item', 'Qty', 'Rate', 'Amount'],
            data: [
              for (final item in order.items)
                [
                  item.unitLabel.isEmpty ? item.name : '${item.name} (${item.unitLabel})',
                  '${item.quantity}',
                  rs(item.unitPrice),
                  rs(item.lineTotal),
                ],
              if (order.items.isEmpty) ['Ice cream order', '1', rs(total), rs(total)],
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 230,
              child: pw.Column(
                children: [
                  _totalRow('Subtotal', rs(order.subtotal)),
                  _totalRow('Delivery fee', rs(order.deliveryFee)),
                  _totalRow('Handling fee', rs(order.handlingFee)),
                  _totalRow('Taxable value', rs(taxable)),
                  _totalRow('CGST 2.5%', rs(half)),
                  _totalRow('SGST 2.5%', rs(half)),
                  pw.Divider(color: line),
                  _totalRow('Grand total', rs(total), bold: true),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 28),
          pw.Text(
            'Store copy. Keep this invoice for your records.',
            style: const pw.TextStyle(fontSize: 9, color: muted),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _totalRow(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  static Future<void> printInvoice(
    BuildContext context,
    StoreOrder order,
    StoreAccount? store,
  ) async {
    try {
      await Printing.layoutPdf(
        name: fileName(order),
        onLayout: (_) => buildPdf(order, store),
      );
    } catch (_) {
      if (context.mounted) {
        _toast(context, 'Could not open the invoice for printing.');
      }
    }
  }

  static Future<void> downloadInvoice(
    BuildContext context,
    StoreOrder order,
    StoreAccount? store,
  ) async {
    try {
      final bytes = await buildPdf(order, store);
      await Printing.sharePdf(
        bytes: bytes,
        filename: '${fileName(order)}.pdf',
      );
    } catch (_) {
      if (context.mounted) {
        _toast(context, 'Could not download the invoice.');
      }
    }
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  static double _round2(double value) => double.parse(value.toStringAsFixed(2));

  static String _text(String? value, String fallback) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? fallback : trimmed;
  }
}
