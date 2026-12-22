import 'package:flutter/material.dart';

/// Approved ToolRent logo (white crossed wrench + hammer + gear
/// on brand blue #0361EB), shown on login and My Shop.
///
/// Ships as a proper PNG asset (assets/logo.png). Launcher icons
/// are managed separately and are not generated from this widget.
class ToolRentLogo extends StatelessWidget {
  const ToolRentLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/logo.png',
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
      ),
    );
  }
}
