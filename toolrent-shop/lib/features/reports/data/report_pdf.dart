import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/pdf/pdf_fonts.dart';
import '../domain/report_export.dart';

/// Report PDF rendering + share/print. Multi-page landscape so
/// the rentals table fits; fonts from the shared embedded Noto
/// theme (core/pdf/pdf_fonts.dart), so ₹ and Malayalam render.
Future<Uint8List> buildReportPdf(ReportExportData data) async {
  final theme = await pdfFontTheme();
  final doc = pw.Document(
    title: 'ToolRent Report ${data.periodLabel}',
    author: data.shopName,
  );

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
    ),
  );

  pw.Widget summaryTable() => pw.Table(
    columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(2)},
    children: [
      for (final (label, value) in data.summaryLines)
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
            ),
          ),
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Text(label, style: const pw.TextStyle(fontSize: 11)),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Text(
                value,
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
    ],
  );

  pw.Widget cell(String text, {bool bold = false, bool right = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: pw.Text(
          text,
          textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: bold ? pw.FontWeight.bold : null,
          ),
        ),
      );

  pw.Widget rentalsTable() {
    const headers = [
      '#',
      'Customer',
      'Tool',
      'Start',
      'Due/Returned',
      'Status',
      'Total',
      'Paid',
      'Balance',
    ];
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.1),
        1: pw.FlexColumnWidth(2.2),
        2: pw.FlexColumnWidth(2.4),
        3: pw.FlexColumnWidth(1.4),
        4: pw.FlexColumnWidth(1.5),
        5: pw.FlexColumnWidth(1.2),
        6: pw.FlexColumnWidth(1.2),
        7: pw.FlexColumnWidth(1.2),
        8: pw.FlexColumnWidth(1.2),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            for (var i = 0; i < headers.length; i++)
              cell(headers[i], bold: true, right: i >= 6),
          ],
        ),
        for (final row in data.rentalRows)
          pw.TableRow(
            children: [
              for (var i = 0; i < row.length; i++) cell(row[i], right: i >= 6),
            ],
          ),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey100),
          children: [
            for (var i = 0; i < data.totalsRow.length; i++)
              cell(data.totalsRow[i], bold: true, right: i >= 6),
          ],
        ),
      ],
    );
  }

  doc.addPage(
    pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(36),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'ToolRent report • ${data.shopName}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ],
      ),
      build: (context) => [
        pw.Text(
          data.shopName,
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
        ),
        if (data.shopPhone.isNotEmpty || data.shopEmail.isNotEmpty)
          pw.Text(
            [
              if (data.shopPhone.isNotEmpty) data.shopPhone,
              if (data.shopEmail.isNotEmpty) data.shopEmail,
            ].join('  •  '),
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
          ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Rental Report — ${data.periodLabel}',
          style: const pw.TextStyle(fontSize: 14, color: PdfColors.grey800),
        ),
        pw.Text(
          data.generatedLabel,
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
        ),
        heading('SUMMARY'),
        summaryTable(),
        heading('TOP TOOLS'),
        if (data.topToolLines.isEmpty)
          pw.Text(
            'No rentals started in this period.',
            style: const pw.TextStyle(fontSize: 11),
          )
        else
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: const {
              0: pw.FlexColumnWidth(4),
              1: pw.FlexColumnWidth(1.5),
              2: pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  cell('Tool', bold: true),
                  cell('Rentals', bold: true, right: true),
                  cell('Billed', bold: true, right: true),
                ],
              ),
              for (final (tool, count, billed) in data.topToolLines)
                pw.TableRow(
                  children: [
                    cell(tool),
                    cell(count, right: true),
                    cell(billed, right: true),
                  ],
                ),
            ],
          ),
        heading('RENTALS IN PERIOD (${data.rentalRows.length})'),
        if (data.rentalRows.isEmpty)
          pw.Text(
            'No rentals started in this period.',
            style: const pw.TextStyle(fontSize: 11),
          )
        else
          rentalsTable(),
      ],
    ),
  );

  return doc.save();
}

/// System share sheet (WhatsApp etc.) with the PDF attached.
Future<void> shareReportPdf(ReportExportData data) async {
  final bytes = await buildReportPdf(data);
  await Printing.sharePdf(bytes: bytes, filename: data.fileName);
}

/// System print preview / save-to-files.
Future<void> printReportPdf(ReportExportData data) async {
  await Printing.layoutPdf(
    name: data.fileName,
    onLayout: (_) => buildReportPdf(data),
  );
}
