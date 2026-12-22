import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/invoice_data.dart';

/// PDF rendering + share/print for [InvoiceData].
///
/// Fonts: subsetted Noto Sans regular/bold (Latin, ₹, punctuation)
/// with Noto Sans Malayalam as fallback, embedded from app assets
/// so invoices render Unicode (₹, •, —, Malayalam names) instead
/// of the built-in Helvetica, which has no Unicode support and
/// failed generation. Font files ship base64-encoded
/// (assets/fonts/*.ttf.b64, ~260 KB total) to keep the repo
/// text-only; they are decoded once and cached. Noto fonts are
/// licensed under the SIL Open Font License 1.1. Note: the pdf
/// package does no complex-script shaping, so Malayalam renders
/// legibly but without conjunct shaping — never a crash.
Future<pw.ThemeData>? _themeFuture;

Future<pw.Font> _loadFont(String asset) async {
  final encoded = await rootBundle.loadString(asset);
  final bytes = base64Decode(encoded.replaceAll(RegExp(r'\s'), ''));
  return pw.Font.ttf(ByteData.sublistView(bytes));
}

Future<pw.ThemeData> _invoiceTheme() {
  return _themeFuture ??= () async {
    final fonts = await Future.wait([
      _loadFont('assets/fonts/NotoSans-Regular.ttf.b64'),
      _loadFont('assets/fonts/NotoSans-Bold.ttf.b64'),
      _loadFont('assets/fonts/NotoSansMalayalam-Regular.ttf.b64'),
      _loadFont('assets/fonts/NotoSansMalayalam-Bold.ttf.b64'),
    ]);
    return pw.ThemeData.withFont(
      base: fonts[0],
      bold: fonts[1],
      italic: fonts[0],
      boldItalic: fonts[1],
      fontFallback: [fonts[2], fonts[3]],
    );
  }();
}

Future<Uint8List> buildInvoicePdf(InvoiceData invoice) async {
  final theme = await _invoiceTheme();
  final doc = pw.Document(
    title: '${invoice.title} ${invoice.fileName}',
    author: invoice.shopName,
  );

  pw.Widget line(InvoiceLine entry) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Text(
            entry.label,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: entry.bold ? pw.FontWeight.bold : null,
            ),
          ),
        ),
        pw.SizedBox(width: 16),
        pw.Text(
          entry.value,
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: entry.bold ? pw.FontWeight.bold : null,
          ),
        ),
      ],
    ),
  );

  pw.Widget section(String title, List<InvoiceLine> lines) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.SizedBox(height: 14),
      pw.Text(
        title,
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
      ),
      pw.Divider(thickness: 0.7),
      ...lines.map(line),
    ],
  );

  doc.addPage(
    pw.Page(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            invoice.shopName,
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
          if (invoice.systemName.isNotEmpty &&
              invoice.systemName != invoice.shopName)
            pw.Text(
              invoice.systemName,
              style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700),
            ),
          pw.SizedBox(height: 4),
          pw.Text(
            invoice.isEstimate
                ? '${invoice.title} (final bill at return)'
                : invoice.title,
            style: const pw.TextStyle(fontSize: 14, color: PdfColors.grey800),
          ),
          section('INVOICE', invoice.metaLines),
          section('CUSTOMER', invoice.customerLines),
          section('RENTAL DETAILS', invoice.toolLines),
          section('CHARGES', invoice.chargeLines),
          if (invoice.paymentLines.isNotEmpty)
            section('PAYMENTS', invoice.paymentLines),
          pw.SizedBox(height: 24),
          pw.Divider(thickness: 0.7),
          for (final footer in invoice.footerLines)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
                footer,
                style: const pw.TextStyle(
                  fontSize: 10,
                  color: PdfColors.grey700,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  return doc.save();
}

/// System share sheet (WhatsApp etc.) with the PDF attached.
Future<void> shareInvoicePdf(InvoiceData invoice) async {
  final bytes = await buildInvoicePdf(invoice);
  await Printing.sharePdf(bytes: bytes, filename: invoice.fileName);
}

/// System print preview / save-to-files.
Future<void> printInvoicePdf(InvoiceData invoice) async {
  await Printing.layoutPdf(
    name: invoice.fileName,
    onLayout: (_) => buildInvoicePdf(invoice),
  );
}
