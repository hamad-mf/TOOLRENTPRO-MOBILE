import 'package:flutter/material.dart';

/// Exact phrase the super admin must type to turn maintenance
/// mode ON. Turning it on hard-blocks the Shop app for every
/// shop user, so a stray tap on the switch must never do it.
const maintenanceOnPhrase = 'TURN ON MAINTENANCE MODE';

/// Confirmation dialog for turning maintenance mode ON.
/// Returns true only when the exact phrase was typed and the
/// confirm button pressed; cancel / dismiss returns false and
/// maintenance stays off.
Future<bool> showMaintenanceOnDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const _MaintenanceOnDialog(),
  );
  return result ?? false;
}

class _MaintenanceOnDialog extends StatefulWidget {
  const _MaintenanceOnDialog();

  @override
  State<_MaintenanceOnDialog> createState() => _MaintenanceOnDialogState();
}

class _MaintenanceOnDialogState extends State<_MaintenanceOnDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _matches => _controller.text == maintenanceOnPhrase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: Icon(
        Icons.construction_outlined,
        color: theme.colorScheme.error,
        size: 36,
      ),
      title: const Text('Turn on maintenance mode?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This immediately blocks the Shop app for ALL shop '
              'users. They will only see a maintenance screen '
              'until you turn it off.',
            ),
            const SizedBox(height: 16),
            const Text('Please enter the text below to confirm:'),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                maintenanceOnPhrase,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'Type the text exactly',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (_matches) Navigator.of(context).pop(true);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: _matches ? () => Navigator.of(context).pop(true) : null,
          child: const Text('Turn On'),
        ),
      ],
    );
  }
}
