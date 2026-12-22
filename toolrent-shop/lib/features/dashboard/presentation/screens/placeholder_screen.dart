import 'package:flutter/material.dart';

import '../../../../shared/widgets/feedback/empty_state.dart';

/// Honest placeholder for modules arriving in later phases.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.icon,
    required this.title,
    required this.phase,
  });

  final IconData icon;
  final String title;
  final String phase;

  @override
  Widget build(BuildContext context) {
    return EmptyState(icon: icon, title: title, message: 'Coming in $phase.');
  }
}
