import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/buttons/secondary_button.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../../admin_key/domain/service_account_key.dart';
import '../../../admin_key/presentation/providers/admin_key_provider.dart';

/// Imported service-account key used for user management.
/// Stored only in this device's secure storage.
class ServiceAccountKeyScreen extends ConsumerStatefulWidget {
  const ServiceAccountKeyScreen({super.key});

  @override
  ConsumerState<ServiceAccountKeyScreen> createState() =>
      _ServiceAccountKeyScreenState();
}

class _ServiceAccountKeyScreenState
    extends ConsumerState<ServiceAccountKeyScreen> {
  bool _keyBusy = false;

  Future<void> _importKey() async {
    setState(() => _keyBusy = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Select service-account key JSON',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return; // User cancelled.
      final bytes = await file.readAsBytes();
      final key = await ref
          .read(adminKeyProvider.notifier)
          .importFromJson(utf8.decode(bytes));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Key imported for ${key.clientEmail}'),
          backgroundColor: Colors.green,
        ),
      );
    } on ServiceAccountKeyException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not import key: $e')));
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  Future<void> _removeKey() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove service-account key?',
      message:
          'User management (create, delete, disable, reset '
          'password) will stop working until you import the key again. '
          'The key file itself is not deleted.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _keyBusy = true);
    try {
      await ref.read(adminKeyProvider.notifier).remove();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service-account key removed')),
      );
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyState = ref.watch(adminKeyProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Service Account Key')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Service Account Key',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Needed to create, delete, disable and reset '
                      'passwords for shop users. Stored only in this '
                      'device\'s secure storage.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    keyState.when(
                      loading: () => const Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Expanded(child: Text('Checking imported key…')),
                        ],
                      ),
                      error: (error, _) => Text(
                        'Could not read secure storage: $error',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      data: (key) => key == null
                          ? const ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.key_off_outlined),
                              title: Text(
                                'No key imported — user management '
                                'is disabled.',
                              ),
                            )
                          : Row(
                              children: [
                                Icon(
                                  Icons.key,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        key.clientEmail,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      Text(
                                        'Project: ${key.projectId}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: PrimaryButton(
                            label: keyState.value == null
                                ? 'Import Key'
                                : 'Replace Key',
                            icon: Icons.upload_file,
                            isLoading: _keyBusy,
                            onPressed: _keyBusy ? null : _importKey,
                          ),
                        ),
                        if (keyState.value != null) ...[
                          const SizedBox(width: 16),
                          Expanded(
                            child: SecondaryButton(
                              label: 'Remove',
                              icon: Icons.delete_outline,
                              onPressed: _keyBusy ? null : _removeKey,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
