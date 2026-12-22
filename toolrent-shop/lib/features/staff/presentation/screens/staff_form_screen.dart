import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/inputs/custom_text_field.dart';
import '../../../auth/domain/app_user.dart';
import '../../data/staff_server_client.dart';
import '../../domain/staff_logic.dart';
import '../providers/staff_provider.dart';

/// Add staff (no [staff]) or edit staff ([staff] set).
/// Pops with a success message string for the list to show.
class StaffFormScreen extends ConsumerStatefulWidget {
  const StaffFormScreen({super.key, this.staff, this.isSelf = false});

  final AppUser? staff;

  /// Editing your own account: name only, role locked.
  final bool isSelf;

  bool get isEdit => staff != null;

  @override
  ConsumerState<StaffFormScreen> createState() => _StaffFormScreenState();
}

class _StaffFormScreenState extends ConsumerState<StaffFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late UserRole _role;
  bool _saving = false;

  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  void initState() {
    super.initState();
    final staff = widget.staff;
    _nameController = TextEditingController(text: staff?.displayName ?? '');
    _emailController = TextEditingController(text: staff?.email ?? '');
    _role = (staff != null && assignableStaffRoles.contains(staff.role))
        ? staff.role!
        : UserRole.counterStaff;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final client = ref.read(staffServerClientProvider);
    try {
      final String message;
      if (widget.isEdit) {
        await client.updateStaff(
          widget.staff!.id,
          displayName: _nameController.text,
          role: widget.isSelf ? null : _role,
        );
        message = 'Staff updated.';
      } else {
        final result = await client.createStaff(
          displayName: _nameController.text,
          email: _emailController.text,
          role: _role,
        );
        message = result.passwordEmailSent
            ? 'Staff added. A set-password email was sent to '
                  '${_emailController.text.trim()}.'
            : 'Staff added, but the set-password email could not '
                  'be sent. Use "Send password reset" from the '
                  'staff list.';
      }
      if (mounted) Navigator.of(context).pop(message);
    } on StaffServerException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.isEdit;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit Staff' : 'Add Staff')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CustomTextField(
              controller: _nameController,
              label: 'Full name',
              hint: 'e.g. Rahul Kumar',
              prefixIcon: Icons.person_outline,
              maxLength: 100,
              validator: (value) {
                final name = value?.trim() ?? '';
                if (name.isEmpty) return 'Name is required';
                if (name.length > 100) return 'Max 100 characters';
                return null;
              },
            ),
            const SizedBox(height: 16),
            CustomTextField(
              controller: _emailController,
              label: 'Email',
              hint: 'staff@example.com',
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              enabled: !isEdit,
              validator: (value) {
                final email = value?.trim() ?? '';
                if (!_emailRe.hasMatch(email)) {
                  return 'Enter a valid email';
                }
                return null;
              },
            ),
            if (isEdit) ...[
              const SizedBox(height: 8),
              Text(
                'Email is the login ID and cannot be changed. '
                'Delete and re-add the staff member to use a '
                'different email.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text(
                'The staff member gets an email to set their own '
                'password. You never need to share a password.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 16),
            DropdownButtonFormField<UserRole>(
              initialValue: _role,
              decoration: const InputDecoration(
                labelText: 'Role',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              items: assignableStaffRoles
                  .map(
                    (role) =>
                        DropdownMenuItem(value: role, child: Text(role.label)),
                  )
                  .toList(),
              onChanged: widget.isSelf
                  ? null
                  : (role) {
                      if (role != null) setState(() => _role = role);
                    },
            ),
            if (widget.isSelf) ...[
              const SizedBox(height: 8),
              Text(
                'You cannot change your own role.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 24),
            PrimaryButton(
              label: isEdit ? 'Save Changes' : 'Add Staff',
              icon: isEdit ? Icons.save_outlined : Icons.person_add_outlined,
              isLoading: _saving,
              isFullWidth: true,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
