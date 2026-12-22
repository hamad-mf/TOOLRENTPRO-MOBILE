import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/inputs/custom_text_field.dart';
import '../../data/settings_repository.dart';
import '../providers/settings_provider.dart';

/// Platform identity (name + support email), saved on its own
/// as a partial update — version/link/maintenance are untouched.
class PlatformIdentityScreen extends ConsumerStatefulWidget {
  const PlatformIdentityScreen({super.key});

  @override
  ConsumerState<PlatformIdentityScreen> createState() =>
      _PlatformIdentityScreenState();
}

class _PlatformIdentityScreenState
    extends ConsumerState<PlatformIdentityScreen> {
  final _platformNameController = TextEditingController(
    text: PlatformSettings.defaults.platformName,
  );
  final _supportEmailController = TextEditingController(
    text: PlatformSettings.defaults.supportEmail,
  );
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
    _platformNameController.dispose();
    _supportEmailController.dispose();
    super.dispose();
  }

  void _populate(PlatformSettings settings) {
    if (_populated) return;
    _populated = true;
    _platformNameController.text = settings.platformName;
    _supportEmailController.text = settings.supportEmail;
  }

  Future<void> _handleSave() async {
    setState(() => _isLoading = true);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .savePlatformIdentity(
            _platformNameController.text.trim(),
            _supportEmailController.text.trim(),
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
      appBar: AppBar(title: const Text('Platform Identity')),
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
            const SizedBox(height: 24),
            PrimaryButton(
              label: 'Save Changes',
              // Disabled until the stored values have loaded, so
              // defaults can never overwrite them unseen.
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
