import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/buttons/secondary_button.dart';
import '../../../../shared/widgets/inputs/custom_text_field.dart';
import '../../domain/shop.dart';
import '../providers/shops_provider.dart';

/// Create / edit shop form. Pass [shop] to edit, omit to create.
class ShopFormScreen extends ConsumerStatefulWidget {
  final Shop? shop;

  const ShopFormScreen({super.key, this.shop});

  @override
  ConsumerState<ShopFormScreen> createState() => _ShopFormScreenState();
}

class _ShopFormScreenState extends ConsumerState<ShopFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _slugController;
  late final TextEditingController _systemNameController;
  late final TextEditingController _maxUsersController;
  late final TextEditingController _maxToolsController;

  late ShopPlan _plan;
  late bool _active;
  late Set<ShopFeature> _features;
  bool _slugEdited = false;
  bool _saving = false;

  bool get _isEditing => widget.shop != null;

  @override
  void initState() {
    super.initState();
    final shop = widget.shop;
    _nameController = TextEditingController(text: shop?.name ?? '');
    _slugController = TextEditingController(text: shop?.slug ?? '');
    _systemNameController = TextEditingController(text: shop?.systemName ?? '');
    _maxUsersController = TextEditingController(text: '${shop?.maxUsers ?? 5}');
    _maxToolsController = TextEditingController(
      text: '${shop?.maxTools ?? 100}',
    );
    _plan = shop?.plan ?? ShopPlan.standard;
    _active = shop?.active ?? true;
    _features = Set.of(
      shop?.features ??
          const [
            ShopFeature.toolsInventory,
            ShopFeature.customers,
            ShopFeature.rentals,
          ],
    );
    _slugEdited = _isEditing;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _slugController.dispose();
    _systemNameController.dispose();
    _maxUsersController.dispose();
    _maxToolsController.dispose();
    super.dispose();
  }

  String _slugify(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final now = DateTime.now();
    final existing = widget.shop;
    final name = _nameController.text.trim();
    final shop = Shop(
      id: existing?.id ?? 'shop-${now.microsecondsSinceEpoch}',
      name: name,
      slug: _slugController.text.trim().toLowerCase(),
      systemName: _systemNameController.text.trim().isEmpty
          ? name
          : _systemNameController.text.trim(),
      plan: _plan,
      maxUsers: int.parse(_maxUsersController.text.trim()),
      maxTools: int.parse(_maxToolsController.text.trim()),
      active: _active,
      features: _features.toList(),
      currentUsersCount: existing?.currentUsersCount ?? 0,
      currentToolsCount: existing?.currentToolsCount ?? 0,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final notifier = ref.read(shopsProvider.notifier);
    if (_isEditing) {
      await notifier.updateShop(shop);
    } else {
      await notifier.addShop(shop);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isEditing ? 'Shop updated' : 'Shop "${shop.name}" created',
        ),
      ),
    );
    Navigator.pop(context);
  }

  String? _validatePositiveInt(String? value, String label) {
    final parsed = int.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed < 1) {
      return '$label must be a whole number of at least 1';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit Shop' : 'Create Shop')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Identity', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            CustomTextField(
              controller: _nameController,
              label: 'Shop Name *',
              hint: 'e.g. Udma Tools Rent',
              prefixIcon: Icons.store_outlined,
              onChanged: (value) {
                if (!_slugEdited) {
                  _slugController.text = _slugify(value);
                }
              },
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Shop name is required'
                  : null,
            ),
            const SizedBox(height: 16),
            CustomTextField(
              controller: _slugController,
              label: 'Shop Identifier (slug) *',
              hint: 'lowercase-letters-and-hyphens',
              prefixIcon: Icons.link,
              onChanged: (_) => _slugEdited = true,
              validator: (value) {
                final slug = value?.trim() ?? '';
                if (slug.isEmpty) return 'Slug is required';
                if (!RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(slug)) {
                  return 'Use lowercase letters, numbers and hyphens only';
                }
                final taken = ref
                    .read(shopsProvider.notifier)
                    .isSlugTaken(slug, excludingId: widget.shop?.id);
                if (taken) return 'This slug is already used by another shop';
                return null;
              },
            ),
            const SizedBox(height: 16),
            CustomTextField(
              controller: _systemNameController,
              label: 'System Name (optional)',
              hint: 'Defaults to the shop name',
              prefixIcon: Icons.badge_outlined,
            ),
            const SizedBox(height: 24),
            Text('Plan & Limits', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            SegmentedButton<ShopPlan>(
              showSelectedIcon: false,
              // Fill the form width with equal segments instead of
              // shrink-wrapping the labels.
              expandedInsets: EdgeInsets.zero,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
              segments: ShopPlan.values
                  .map(
                    (plan) => ButtonSegment(
                      value: plan,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(plan.label, softWrap: false),
                      ),
                    ),
                  )
                  .toList(),
              selected: {_plan},
              onSelectionChanged: (selection) {
                setState(() => _plan = selection.first);
              },
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CustomTextField(
                    controller: _maxUsersController,
                    label: 'Max Users *',
                    prefixIcon: Icons.people_outline,
                    keyboardType: TextInputType.number,
                    validator: (value) =>
                        _validatePositiveInt(value, 'Max users'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: CustomTextField(
                    controller: _maxToolsController,
                    label: 'Max Tools *',
                    prefixIcon: Icons.build_outlined,
                    keyboardType: TextInputType.number,
                    validator: (value) =>
                        _validatePositiveInt(value, 'Max tools'),
                  ),
                ),
              ],
            ),
            if (_isEditing) ...[
              const SizedBox(height: 8),
              Text(
                'Currently using ${widget.shop!.currentUsersCount} users '
                'and ${widget.shop!.currentToolsCount} tools.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text('Features', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            ...ShopFeature.values.map(
              (feature) => SwitchListTile(
                title: Text(feature.label),
                value: _features.contains(feature),
                onChanged: (enabled) {
                  setState(() {
                    if (enabled) {
                      _features.add(feature);
                    } else {
                      _features.remove(feature);
                    }
                  });
                },
              ),
            ),
            const SizedBox(height: 16),
            Text('Status', style: theme.textTheme.titleMedium),
            SwitchListTile(
              title: const Text('Active'),
              subtitle: Text(
                _active
                    ? 'Shop users can sign in and use the platform.'
                    : 'Suspended — shop users cannot sign in.',
              ),
              value: _active,
              onChanged: (value) => setState(() => _active = value),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Cancel',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: PrimaryButton(
                    label: _isEditing ? 'Save Changes' : 'Create Shop',
                    icon: Icons.check,
                    isLoading: _saving,
                    onPressed: _save,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
