import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/feedback/status_badge.dart';
import '../providers/settings_provider.dart';
import '../widgets/maintenance_confirm_dialog.dart';

/// Maintenance mode switch. Persists immediately on its own —
/// turning ON needs the typed confirmation phrase, turning OFF
/// a simple confirm. No other settings fields are touched.
class MaintenanceModeScreen extends ConsumerStatefulWidget {
  const MaintenanceModeScreen({super.key});

  @override
  ConsumerState<MaintenanceModeScreen> createState() =>
      _MaintenanceModeScreenState();
}

class _MaintenanceModeScreenState extends ConsumerState<MaintenanceModeScreen> {
  bool _maintenanceBusy = false;

  Future<void> _handleMaintenanceToggle(bool value) async {
    if (_maintenanceBusy) return;
    final bool confirmed;
    if (value) {
      confirmed = await showMaintenanceOnDialog(context);
    } else {
      confirmed = await showConfirmDialog(
        context,
        title: 'Turn off maintenance mode?',
        message:
            'Shop users will be able to use the Shop app again '
            'immediately.',
        confirmLabel: 'Turn Off',
      );
    }
    if (!confirmed || !mounted) return;
    setState(() => _maintenanceBusy = true);
    try {
      await ref.read(settingsRepositoryProvider).setMaintenanceMode(value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value
                ? 'Maintenance mode ON — Shop app is now blocked '
                      'for all shop users.'
                : 'Maintenance mode OFF — Shop app is accessible '
                      'again.',
          ),
          backgroundColor: value ? Colors.red.shade700 : Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update maintenance mode: $e')),
      );
    } finally {
      if (mounted) setState(() => _maintenanceBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The switch always shows the persisted state (our own
    // toggle or a change made elsewhere).
    final settingsState = ref.watch(platformSettingsProvider);
    final settings = settingsState.value;
    final maintenanceMode = settings?.maintenanceMode ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Maintenance Mode')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (settingsState.isLoading && settings == null) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 16),
            ],
            if (settingsState.hasError && settings == null) ...[
              Text(
                'Could not load current settings: ${settingsState.error}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              const SizedBox(height: 16),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'System Status',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SwitchListTile(
                      title: const Text('Maintenance Mode'),
                      subtitle: const Text(
                        'Hard-blocks the Shop app for all shop users '
                        'until turned off. Turning on needs typed '
                        'confirmation and applies immediately.',
                      ),
                      value: maintenanceMode,
                      onChanged: (_maintenanceBusy || settings == null)
                          ? null
                          : _handleMaintenanceToggle,
                      contentPadding: EdgeInsets.zero,
                    ),
                    if (maintenanceMode) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_outlined,
                              color: theme.colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Maintenance mode is ON. Every shop '
                                'user is blocked from the Shop app '
                                'right now.',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
