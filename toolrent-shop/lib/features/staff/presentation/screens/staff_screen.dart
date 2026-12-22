import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/app_user.dart';
import '../../../auth/domain/session.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/staff_server_client.dart';
import '../../domain/staff_logic.dart';
import '../providers/staff_provider.dart';
import 'staff_form_screen.dart';

enum _StaffAction { edit, resetPassword, toggleActive, delete }

/// Staff management (shop owner only). List streams live from
/// Firestore; every write goes through the ToolRent server.
class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key, required this.session});

  final ShopSession session;

  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  String _query = '';

  /// uid of the staff member with an action in flight.
  String? _busyUid;

  String get _currentUid => widget.session.user.id;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openForm({AppUser? staff}) async {
    final message = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            StaffFormScreen(staff: staff, isSelf: staff?.id == _currentUid),
      ),
    );
    if (message != null) _showMessage(message);
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _runAction(AppUser staff, _StaffAction action) async {
    if (action == _StaffAction.edit) {
      await _openForm(staff: staff);
      return;
    }
    if (action == _StaffAction.delete) {
      final ok = await _confirm(
        title: 'Delete staff?',
        body:
            '${staff.displayName} (${staff.email}) will lose '
            'access immediately and their login will be deleted. '
            'This cannot be undone.',
        confirmLabel: 'Delete',
      );
      if (!ok) return;
    }
    if (action == _StaffAction.toggleActive && staff.active) {
      final ok = await _confirm(
        title: 'Disable staff?',
        body:
            '${staff.displayName} will not be able to sign in '
            'until you enable them again.',
        confirmLabel: 'Disable',
      );
      if (!ok) return;
    }

    setState(() => _busyUid = staff.id);
    final client = ref.read(staffServerClientProvider);
    try {
      switch (action) {
        case _StaffAction.resetPassword:
          await client.sendPasswordReset(staff.id);
          _showMessage('Password reset email sent to ${staff.email}.');
        case _StaffAction.toggleActive:
          await client.updateStaff(staff.id, active: !staff.active);
          _showMessage(
            staff.active
                ? '${staff.displayName} disabled.'
                : '${staff.displayName} enabled.',
          );
        case _StaffAction.delete:
          await client.deleteStaff(staff.id);
          _showMessage('${staff.displayName} deleted.');
        case _StaffAction.edit:
          break; // handled above
      }
    } on StaffServerException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busyUid = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Live shop doc so the usage count moves as staff are added.
    final shop = ref.watch(currentShopProvider).value ?? widget.session.shop;
    final staffState = ref.watch(staffListProvider);
    final isFull = shop.currentUsersCount >= shop.maxUsers;

    return Scaffold(
      appBar: AppBar(title: const Text('Staff')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isFull ? null : () => _openForm(),
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Add Staff'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.group_outlined),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Users ${shop.currentUsersCount} of '
                            '${shop.maxUsers}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: shop.maxUsers <= 0
                          ? 0
                          : (shop.currentUsersCount / shop.maxUsers).clamp(
                              0,
                              1,
                            ),
                    ),
                    if (isFull) ...[
                      const SizedBox(height: 8),
                      Text(
                        'User limit reached. Contact support to '
                        'increase it before adding more staff.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              hintText: 'Search name or email',
              leading: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: staffState.when(
              // Keep the list on screen during stream refreshes
              // instead of flashing the spinner.
              skipLoadingOnReload: true,
              skipLoadingOnRefresh: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load staff',
                message:
                    'Check your connection and try again. '
                    'If this keeps happening, the Firestore rules '
                    'may need the Phase 2 update.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(staffListProvider),
              ),
              data: (staff) {
                final visible = filterStaff(staff, _query);
                if (staff.isEmpty) {
                  return const EmptyState(
                    icon: Icons.group_outlined,
                    title: 'No staff yet',
                    message:
                        'Tap Add Staff to create your first '
                        'staff login.',
                  );
                }
                if (visible.isEmpty) {
                  return const EmptyState(
                    icon: Icons.search_off_outlined,
                    title: 'No matches',
                    message: 'No staff match your search.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: visible.length,
                  itemBuilder: (context, index) =>
                      _staffCard(context, visible[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _staffCard(BuildContext context, AppUser staff) {
    final theme = Theme.of(context);
    final isSelf = staff.id == _currentUid;
    final manageable = canManageTarget(currentUid: _currentUid, target: staff);
    final busy = _busyUid == staff.id;
    final dark = theme.brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(child: Text(staff.initials)),
        title: Row(
          children: [
            Flexible(
              child: Text(
                staff.displayName.isEmpty ? '(no name)' : staff.displayName,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isSelf) ...[
              const SizedBox(width: 8),
              Chip(
                label: const Text('You'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(staff.email, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Chip(
                  label: Text(staff.role?.label ?? staff.roleValue),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                Chip(
                  label: Text(staff.active ? 'Active' : 'Disabled'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor:
                      (staff.active
                              ? (dark
                                    ? AppColors.successDark
                                    : AppColors.success)
                              : (dark ? AppColors.errorDark : AppColors.error))
                          .withValues(alpha: 0.15),
                ),
              ],
            ),
          ],
        ),
        isThreeLine: true,
        trailing: !manageable
            ? null
            : busy
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : PopupMenuButton<_StaffAction>(
                tooltip: 'Staff actions',
                onSelected: (action) => _runAction(staff, action),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: _StaffAction.edit,
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit'),
                    ),
                  ),
                  if (!isSelf) ...[
                    const PopupMenuItem(
                      value: _StaffAction.resetPassword,
                      child: ListTile(
                        leading: Icon(Icons.lock_reset_outlined),
                        title: Text('Send password reset'),
                      ),
                    ),
                    PopupMenuItem(
                      value: _StaffAction.toggleActive,
                      child: ListTile(
                        leading: Icon(
                          staff.active
                              ? Icons.block_outlined
                              : Icons.check_circle_outline,
                        ),
                        title: Text(staff.active ? 'Disable' : 'Enable'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: _StaffAction.delete,
                      child: ListTile(
                        leading: Icon(Icons.delete_outline),
                        title: Text('Delete'),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
