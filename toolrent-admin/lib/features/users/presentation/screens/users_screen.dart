import 'package:flutter/material.dart';
import 'package:toolrent_admin/shared/widgets/feedback/empty_state.dart';

/// Users management screen
class UsersScreen extends StatelessWidget {
  const UsersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: const EmptyState(
        icon: Icons.people,
        title: 'No users yet',
        message: 'Add platform administrators and shop owners',
        actionLabel: 'Add User',
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Add user screen coming soon!')),
          );
        },
        icon: const Icon(Icons.person_add),
        label: const Text('Add User'),
      ),
    );
  }
}
