import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

/// Shared embedded Unicode fonts for every PDF the app generates
/// (invoice, report export).
///
/// Subsetted Noto Sans regular/bold (Latin, ₹, punctuation) with
/// Noto Sans Malayalam as fallback, embedded from app assets so
/// PDFs render Unicode (₹, •, —, Malayalam names) instead of the
/// built-in Helvetica, which has no Unicode support and failed
/// generation. Font files ship base64-encoded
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

Future<pw.ThemeData> pdfFontTheme() {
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
