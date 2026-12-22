import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../../../shared/widgets/inputs/custom_text_field.dart';
import '../../data/settings_repository.dart';
import '../../domain/shop_app_update_validation.dart';
import '../providers/settings_provider.dart';

/// Shop App Update (force-update) version + link, saved on its
/// own as a partial update — identity/maintenance are untouched.
class VersionManagementScreen extends ConsumerStatefulWidget {
  const VersionManagementScreen({super.key});

  @override
  ConsumerState<VersionManagementScreen> createState() =>
      _VersionManagementScreenState();
}

class _VersionManagementScreenState
    extends ConsumerState<VersionManagementScreen> {
  final _shopAppVersionController = TextEditingController();
  final _shopAppUpdateUrlController = TextEditingController();
  bool _populated = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // The menu already watches platformSettingsProvider, so the
    // value is usually loaded before this screen is pushed and
    // ref.listen would never fire for it. Seed from the current
    // value; listen (in build) covers the still-loading case.
    final settings = ref.read(platformSettingsProvider).value;
    if (settings != null) _populate(settings);
  }

  @override
  void dispose() {
    _shopAppVersionController.dispose();
    _shopAppUpdateUrlController.dispose();
    super.dispose();
  }

  void _populate(PlatformSettings settings) {
    if (_populated) return;
    _populated = true;
    _shopAppVersionController.text = settings.shopAppVersion;
    _shopAppUpdateUrlController.text = settings.shopAppUpdateUrl;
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
          .saveShopAppUpdate(version, updateUrl);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Settings saved successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save settings: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Populate once from Firestore; after that the fields belong
    // to the user until they save.
    ref.listen(platformSettingsProvider, (previous, next) {
      final settings = next.value;
      if (settings != null && !_populated) {
        setState(() => _populate(settings));
      }
    });
    final settingsState = ref.watch(platformSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Version Management')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (settingsState.isLoading && !_populated) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 16),
            ],
            if (settingsState.hasError && !_populated) ...[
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
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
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
            const SizedBox(height: 24),
            PrimaryButton(
              label: 'Save Changes',
              // Disabled until the stored values have loaded, so
              // an empty form can never clear them unseen.
              onPressed: _populated ? _handleSave : null,
              isLoading: _isLoading,
              isFullWidth: true,
              icon: Icons.save,
            ),
          ],
        ),
      ),
    );
  }
}
