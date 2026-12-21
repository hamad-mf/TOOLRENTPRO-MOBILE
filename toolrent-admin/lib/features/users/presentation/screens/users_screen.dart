import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/widgets/feedback/error_snackbar.dart';

import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../../shops/presentation/providers/shops_provider.dart';
import '../../domain/app_user.dart';
import '../providers/users_provider.dart';
import '../widgets/user_card.dart';
import 'user_detail_screen.dart';
import 'user_form_screen.dart';

enum _UserFilter {
  all('All'),
  superAdmin('Super Admin'),
  shopAdmin('Shop Admin'),
  manager('Manager'),
  counterStaff('Counter Staff'),
  floorStaff('Floor Staff'),
  active('Active'),
  inactive('Inactive');

  const _UserFilter(this.label);

  final String label;

  bool matches(AppUser user) {
    switch (this) {
      case _UserFilter.all:
        return true;
      case _UserFilter.superAdmin:
        return user.role == UserRole.superAdmin;
      case _UserFilter.shopAdmin:
        return user.role == UserRole.shopAdmin;
      case _UserFilter.manager:
        return user.role == UserRole.manager;
      case _UserFilter.counterStaff:
        return user.role == UserRole.counterStaff;
      case _UserFilter.floorStaff:
        return user.role == UserRole.floorStaff;
      case _UserFilter.active:
        return user.active;
      case _UserFilter.inactive:
        return !user.active;
    }
  }
}

/// Users management screen: search, filter by role/status, inspect,
/// create, edit, activate/deactivate and delete users.
class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _UserFilter _filter = _UserFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCreate() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const UserFormScreen()),
    );
  }

  void _openDetail(AppUser user) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserDetailScreen(userId: user.id)),
    );
  }

  void _openEdit(AppUser user) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserFormScreen(user: user)),
    );
  }

  bool _blockedAsLastSuperAdmin(AppUser user) {
    final blocked = ref
        .read(usersProvider.notifier)
        .isLastActiveSuperAdmin(user);
    if (blocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This is the last active Super Admin — add another one first.',
          ),
        ),
      );
    }
    return blocked;
  }

  Future<void> _toggleActive(AppUser user) async {
    if (user.active && _blockedAsLastSuperAdmin(user)) return;
    final confirmed = await showConfirmDialog(
      context,
      title: user.active ? 'Deactivate user?' : 'Activate user?',
      message: user.active
          ? '"${user.displayName}" will not be able to sign in until '
                'activated again.'
          : '"${user.displayName}" will be able to sign in again.',
      confirmLabel: user.active ? 'Deactivate' : 'Activate',
      destructive: user.active,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(usersProvider.notifier).setActive(user.id, !user.active);
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, e);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(user.active ? 'User deactivated' : 'User activated'),
      ),
    );
  }

  Future<void> _delete(AppUser user) async {
    if (_blockedAsLastSuperAdmin(user)) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete user?',
      message:
          '"${user.displayName}" (${user.email}) will be removed. '
          'This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(usersProvider.notifier).deleteUser(user.id);
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, e);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('User deleted')));
  }

  void _clearFilters() {
    setState(() {
      _query = '';
      _searchController.clear();
      _filter = _UserFilter.all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider);
    final shops = ref.watch(shopsProvider);
    final shopNames = {for (final shop in shops) shop.id: shop.name};

    final filtered = users.where((user) {
      final query = _query.trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          user.displayName.toLowerCase().contains(query) ||
          user.email.toLowerCase().contains(query);
      return matchesQuery && _filter.matches(user);
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search users by name or email',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: _UserFilter.values
                  .map(
                    (filter) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(filter.label),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: users.isEmpty
                ? EmptyState(
                    icon: Icons.people,
                    title: 'No users yet',
                    message: 'Add platform administrators and shop owners',
                    actionLabel: 'Add User',
                    onAction: _openCreate,
                  )
                : filtered.isEmpty
                ? EmptyState(
                    icon: Icons.search_off,
                    title: 'No matching users',
                    message: 'No users match your search and filters.',
                    actionLabel: 'Clear Filters',
                    onAction: _clearFilters,
                  )
                : RefreshIndicator(
                    onRefresh: () => ref.read(usersProvider.notifier).load(),
                    child: ListView.builder(
                      padding: const EdgeInsets.only(top: 8, bottom: 88),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final user = filtered[index];
                        return TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: Duration(milliseconds: 300 + (index * 60)),
                          curve: Curves.easeOut,
                          builder: (context, value, child) {
                            return Opacity(
                              opacity: value,
                              child: Transform.translate(
                                offset: Offset(0, 16 * (1 - value)),
                                child: child,
                              ),
                            );
                          },
                          child: UserCard(
                            user: user,
                            shopName: user.shopId == null
                                ? null
                                : shopNames[user.shopId],
                            onTap: () => _openDetail(user),
                            onEdit: () => _openEdit(user),
                            onToggleActive: () => _toggleActive(user),
                            onDelete: () => _delete(user),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        icon: const Icon(Icons.person_add),
        label: const Text('Add User'),
      ),
    );
  }
}
