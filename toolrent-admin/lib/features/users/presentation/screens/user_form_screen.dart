import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/widgets/feedback/error_snackbar.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/buttons/secondary_button.dart';
import '../../../../shared/widgets/inputs/custom_text_field.dart';
import '../../../shops/presentation/providers/shops_provider.dart';
import '../../domain/app_user.dart';
import '../providers/users_provider.dart';

/// Create / edit user form. Pass [user] to edit, omit to create.
class UserFormScreen extends ConsumerStatefulWidget {
  final AppUser? user;

  const UserFormScreen({super.key, this.user});

  @override
  ConsumerState<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends ConsumerState<UserFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  late UserRole _role;
  String? _shopId;
  late bool _active;
  bool _obscurePassword = true;
  bool _saving = false;

  bool get _isEditing => widget.user != null;

  @override
  void initState() {
    super.initState();
    final user = widget.user;
    _nameController = TextEditingController(text: user?.displayName ?? '');
    _emailController = TextEditingController(text: user?.email ?? '');
    _role = user?.role ?? UserRole.shopAdmin;
    _shopId = user?.shopId;
    _active = user?.active ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final existing = widget.user;
    final usersNotifier = ref.read(usersProvider.notifier);

    // Guard: never leave the platform without an active super admin.
    if (existing != null &&
        usersNotifier.isLastActiveSuperAdmin(existing) &&
        (_role != UserRole.superAdmin || !_active)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This is the last active Super Admin — add another one first.',
          ),
        ),
      );
      return;
    }

    // Guard: destination shop capacity (active users only).
    if (!_role.isSuperAdmin && _active && _shopId != null) {
      final shops = ref.read(shopsProvider);
      for (final shop in shops) {
        if (shop.id == _shopId) {
          final activeCount = usersNotifier.activeUsersInShop(
            _shopId!,
            excludingId: existing?.id,
          );
          if (activeCount >= shop.maxUsers) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '"${shop.name}" is at its user limit '
                  '(${shop.maxUsers}). Increase the limit or pick '
                  'another shop.',
                ),
              ),
            );
            return;
          }
        }
      }
    }

    setState(() => _saving = true);
    final now = DateTime.now();
    final user = AppUser(
      id: existing?.id ?? 'user-${now.microsecondsSinceEpoch}',
      displayName: _nameController.text.trim(),
      email: _emailController.text.trim().toLowerCase(),
      role: _role,
      shopId: _role.isSuperAdmin ? null : _shopId,
      active: _active,
      lastLogin: existing?.lastLogin,
      processedRentalsCount: existing?.processedRentalsCount ?? 0,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      if (_isEditing) {
        await usersNotifier.updateUser(
          user,
          newPassword: _passwordController.text.isEmpty
              ? null
              : _passwordController.text,
        );
      } else {
        await usersNotifier.addUser(user, password: _passwordController.text);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showErrorSnackBar(context, e);
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isEditing ? 'User updated' : 'User "${user.displayName}" added',
        ),
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shops = ref.watch(shopsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit User' : 'Add User')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CustomTextField(
              controller: _nameController,
              label: 'Full Name *',
              hint: 'e.g. Rafeeq Udma',
              prefixIcon: Icons.person_outline,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Full name is required'
                  : null,
            ),
            const SizedBox(height: 16),
            CustomTextField(
              controller: _emailController,
              label: 'Email *',
              hint: 'name@shop.example',
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return 'Email is required';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                  return 'Enter a valid email address';
                }
                final taken = ref
                    .read(usersProvider.notifier)
                    .isEmailTaken(email, excludingId: widget.user?.id);
                if (taken) return 'This email is already used by another user';
                return null;
              },
            ),
            const SizedBox(height: 16),
            CustomTextField(
              controller: _passwordController,
              label: _isEditing
                  ? 'New Password (leave blank to keep)'
                  : 'Password *',
              prefixIcon: Icons.lock_outline,
              obscureText: _obscurePassword,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
              validator: (value) {
                final password = value ?? '';
                if (!_isEditing && password.isEmpty) {
                  return 'Password is required';
                }
                if (password.isNotEmpty && password.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            CustomTextField(
              controller: _confirmPasswordController,
              label: 'Confirm Password${_isEditing ? '' : ' *'}',
              prefixIcon: Icons.lock_outline,
              obscureText: _obscurePassword,
              validator: (value) {
                if (_passwordController.text.isEmpty) return null;
                if (value != _passwordController.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            Text('Role & Shop', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            DropdownButtonFormField<UserRole>(
              // initialValue does not react to external changes, so the
              // key recreates the field when the role changes.
              key: ValueKey(_role),
              initialValue: _role,
              decoration: const InputDecoration(
                labelText: 'System Role *',
                prefixIcon: Icon(Icons.admin_panel_settings_outlined),
              ),
              items: UserRole.values
                  .map(
                    (role) =>
                        DropdownMenuItem(value: role, child: Text(role.label)),
                  )
                  .toList(),
              onChanged: (role) {
                if (role == null) return;
                setState(() {
                  _role = role;
                  if (role.isSuperAdmin) _shopId = null;
                });
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              // Recreate when role/shop selection changes so initialValue
              // reflects the reset (null for Super Admin) or the pick.
              key: ValueKey('shop-${_role.name}-$_shopId'),
              initialValue: _role.isSuperAdmin ? null : _shopId,
              decoration: InputDecoration(
                labelText: _role.isSuperAdmin
                    ? 'Shop (Global access)'
                    : 'Assign to Shop *',
                prefixIcon: const Icon(Icons.store_outlined),
              ),
              items: shops
                  .map(
                    (shop) => DropdownMenuItem(
                      value: shop.id,
                      child: Text(
                        shop.active ? shop.name : '${shop.name} (suspended)',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _role.isSuperAdmin
                  ? null
                  : (shopId) => setState(() => _shopId = shopId),
              validator: (value) {
                if (_role.isSuperAdmin) return null;
                if (value == null) return 'Select a shop for this user';
                return null;
              },
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('Active'),
              subtitle: Text(
                _active
                    ? 'User can sign in.'
                    : 'Inactive — user cannot sign in.',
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
                    label: _isEditing ? 'Save Changes' : 'Add User',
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
