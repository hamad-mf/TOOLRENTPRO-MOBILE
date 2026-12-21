import 'package:flutter/material.dart';
import 'package:toolrent_admin/shared/widgets/inputs/custom_text_field.dart';
import 'package:toolrent_admin/shared/widgets/buttons/primary_button.dart';

/// Platform settings screen
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _platformNameController =
      TextEditingController(text: 'ToolRent Pro');
  final _supportEmailController =
      TextEditingController(text: 'support@toolrent.com');
  String _defaultPlan = 'Basic';
  bool _maintenanceMode = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _platformNameController.dispose();
    _supportEmailController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    setState(() => _isLoading = true);
    await Future.delayed(const Duration(seconds: 1));
    if (mounted) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Settings saved successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        // Stretch so every card is full width. With CrossAxisAlignment.start
        // each card shrink-wraps its widest child, and the Default Settings
        // card (widest child: the plan SegmentedButton) ended up visibly
        // narrower than the text-field / switch cards.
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

          // Default Settings Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Default Settings',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Default Plan for New Shops',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    // Fill the card width with equal segments instead of
                    // shrink-wrapping the labels.
                    expandedInsets: EdgeInsets.zero,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: 'Basic',
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Basic', softWrap: false),
                        ),
                      ),
                      ButtonSegment(
                        value: 'Standard',
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Standard', softWrap: false),
                        ),
                      ),
                      ButtonSegment(
                        value: 'Premium',
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Premium', softWrap: false),
                        ),
                      ),
                    ],
                    selected: {_defaultPlan},
                    onSelectionChanged: _isLoading
                        ? null
                        : (Set<String> selected) {
                            setState(() {
                              _defaultPlan = selected.first;
                            });
                          },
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
                      'Displays a warning to users. Does not block access.',
                    ),
                    value: _maintenanceMode,
                    onChanged: _isLoading
                        ? null
                        : (value) {
                            setState(() {
                              _maintenanceMode = value;
                            });
                          },
                    contentPadding: EdgeInsets.zero,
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
