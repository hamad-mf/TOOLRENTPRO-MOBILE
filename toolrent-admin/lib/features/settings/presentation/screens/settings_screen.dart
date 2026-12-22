import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/buttons/secondary_button.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../../../shared/widgets/inputs/custom_text_field.dart';
import '../../../admin_key/domain/service_account_key.dart';
import '../../../admin_key/presentation/providers/admin_key_provider.dart';
import '../../data/settings_repository.dart';
import '../../domain/shop_app_update_validation.dart';
import '../providers/settings_provider.dart';
import '../widgets/maintenance_confirm_dialog.dart';

/// Platform settings screen: identity + system status (Firestore
/// `settings/platform`) and the imported service-account key used for
/// user management.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _platformNameController = TextEditingController(
    text: PlatformSettings.defaults.platformName,
  );
  final _supportEmailController = TextEditingController(
    text: PlatformSettings.defaults.supportEmail,
  );
  final _shopAppVersionController = TextEditingController();
  final _shopAppUpdateUrlController = TextEditingController();
  bool _maintenanceMode = false;
  bool _maintenanceBusy = false;
  bool _populated = false;
  bool _isLoading = false;
  bool _keyBusy = false;

  @override
  void dispose() {
    _platformNameController.dispose();
    _supportEmailController.dispose();
    _shopAppVersionController.dispose();
    _shopAppUpdateUrlController.dispose();
    super.dispose();
  }

  void _populate(PlatformSettings settings) {
    if (_populated) return;
    _populated = true;
    _platformNameController.text = settings.platformName;
    _supportEmailController.text = settings.supportEmail;
    _shopAppVersionController.text = settings.shopAppVersion;
    _shopAppUpdateUrlController.text = settings.shopAppUpdateUrl;
    _maintenanceMode = settings.maintenanceMode;
  }

  /// Maintenance toggle persists immediately (not via Save
  /// Changes). Turning ON needs the typed confirmation phrase;
  /// turning OFF a simple confirm. Cancel leaves it untouched.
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
      setState(() => _maintenanceMode = value);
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

  Future<void> _handleSave() async {
    final version = _shopAppVersionController.text.trim();
    final updateUrl = _shopAppUpdateUrlController.text.trim();
    // Inline errors already show under the fields; block the
    // save until both are valid.
    if (validateShopAppVersion(version) != null ||
        validateShopAppUpdateUrl(updateUrl) != null) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Fix the Shop App Update fields before saving.'),
        ),
      );
      return;
    }
    // Version set but no link: older installs get blocked with
    // a disabled Update button. Warn, but allow saving.
    if (shopAppUpdateNeedsLinkWarning(version: version, updateUrl: updateUrl)) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Save without an update link?',
        message:
            'Shop installs older than $version will be blocked '
            'by the update popup, but its Update button will be '
            'disabled because no link is set. Add the Play '
            'Store link first if you have it.',
        confirmLabel: 'Save Anyway',
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _isLoading = true);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .saveSettings(
            PlatformSettings(
              platformName: _platformNameController.text.trim(),
              supportEmail: _supportEmailController.text.trim(),
              maintenanceMode: _maintenanceMode,
              shopAppVersion: version,
              shopAppUpdateUrl: updateUrl,
            ),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Settings saved successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not save settings: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not import key: $e')));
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

    // Populate the form once from Firestore; after that the fields
    // belong to the user until they save.
    ref.listen(platformSettingsProvider, (previous, next) {
      final settings = next.value;
      if (settings == null) return;
      if (!_populated) {
        setState(() => _populate(settings));
      } else if (!_maintenanceBusy &&
          settings.maintenanceMode != _maintenanceMode) {
        // Persisted value changed (our own toggle or elsewhere):
        // the switch always shows the real state.
        setState(() => _maintenanceMode = settings.maintenanceMode);
      }
    });

    final keyState = ref.watch(adminKeyProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        // Stretch so every card is full width instead of shrink-wrapping
        // its widest child.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Platform Identity Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Platform Identity',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  CustomTextField(
                    controller: _platformNameController,
                    label: 'Platform Name',
                    prefixIcon: Icons.business,
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _supportEmailController,
                    label: 'Support Email',
                    prefixIcon: Icons.email,
                    keyboardType: TextInputType.emailAddress,
                    enabled: !_isLoading,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Shop App Update Card (force update)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Shop App Update',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Set this to the latest released Shop app '
                    'version. Older installs are blocked by a '
                    'non-closable update popup until they update. '
                    'Only raise it after the new version is live '
                    'on the Play Store — setting it higher than '
                    'the available version locks every shop out. '
                    'Leave the version empty to disable.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _shopAppVersionController,
                    label: 'Latest Shop App Version',
                    hint: '1.0.0+1',
                    prefixIcon: Icons.system_update_outlined,
                    enabled: !_isLoading,
                    errorText: validateShopAppVersion(
                      _shopAppVersionController.text,
                    ),
                    helperText:
                        'Pubspec format, e.g. 1.0.0+1. Saved with '
                        'Save Changes below.',
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _shopAppUpdateUrlController,
                    label: 'Update Link',
                    hint: 'https://play.google.com/store/apps/details?id=…',
                    prefixIcon: Icons.link_outlined,
                    keyboardType: TextInputType.url,
                    enabled: !_isLoading,
                    errorText: validateShopAppUpdateUrl(
                      _shopAppUpdateUrlController.text,
                    ),
                    helperText:
                        'Opened by the popup\'s Update button '
                        '(usually the Play Store link).',
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // System Status Card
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
                    value: _maintenanceMode,
                    onChanged: (_isLoading || _maintenanceBusy)
                        ? null
                        : _handleMaintenanceToggle,
                    contentPadding: EdgeInsets.zero,
                  ),
                  if (_maintenanceMode) ...[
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
          const SizedBox(height: 16),

          // Service-account key Card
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
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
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
                              Icon(Icons.key, color: theme.colorScheme.primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
          const SizedBox(height: 24),

          // Save Button
          PrimaryButton(
            label: 'Save Changes',
            onPressed: _handleSave,
            isLoading: _isLoading,
            isFullWidth: true,
            icon: Icons.save,
          ),
        ],
      ),
    );
  }
}
