import 'package:flutter/material.dart';
import 'package:toolrent_admin/shared/widgets/feedback/empty_state.dart';

/// Shops management screen
class ShopsScreen extends StatelessWidget {
  const ShopsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: const EmptyState(
        icon: Icons.store,
        title: 'No shops yet',
        message: 'Create your first shop to get started with the platform',
        actionLabel: 'Create Shop',
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Create shop screen coming soon!')),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Create Shop'),
      ),
    );
  }
}
