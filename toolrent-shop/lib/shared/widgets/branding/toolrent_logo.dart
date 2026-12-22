import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Approved ToolRent logo (white crossed wrench + hammer + gear
/// on brand blue #0361EB), shown on login and My Shop.
///
/// The PNG ships base64-encoded (assets/logo.png.b64) so the
/// repo stays text-only, same pattern as the PDF fonts; decoded
/// once and cached. Launcher icons are generated from the same
/// source by tool/generate_icons.dart.
class ToolRentLogo extends StatelessWidget {
  const ToolRentLogo({super.key, this.size = 96});

  final double size;

  static Future<Uint8List>? _bytesFuture;

  static Future<Uint8List> _load() {
    return _bytesFuture ??= rootBundle
        .loadString('assets/logo.png.b64')
        .then((s) => base64Decode(s.replaceAll(RegExp(r'\s'), '')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: FutureBuilder<Uint8List>(
        future: _load(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            // Brand-blue placeholder while the asset decodes (one
            // frame in practice); storefront if it ever fails.
            return Container(
              width: size,
              height: size,
              color: const Color(0xFF0361EB),
              child: snapshot.hasError
                  ? Icon(
                      Icons.storefront,
                      size: size * 0.55,
                      color: Colors.white,
                    )
                  : null,
            );
          }
          return Image.memory(
            snapshot.data!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: 512,
            semanticLabel: 'ToolRent logo',
            errorBuilder: (context, error, stack) => Container(
              width: size,
              height: size,
              color: theme.colorScheme.primary,
              child: Icon(
                Icons.storefront,
                size: size * 0.55,
                color: Colors.white,
              ),
            ),
          );
        },
      ),
    );
  }
}
