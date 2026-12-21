import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../admin_key/presentation/providers/admin_key_provider.dart';
import '../../data/users_repository.dart';
import '../../domain/app_user.dart';

final usersRepositoryProvider = Provider<UsersRepository>(
  (ref) =>
      FirestoreUsersRepository(adminApi: ref.watch(firebaseAdminApiProvider)),
);

/// Holds the user list, driven live by the repository stream
/// (Firestore snapshots in the real app).
class UsersNotifier extends Notifier<List<AppUser>> {
  StreamSubscription<List<AppUser>>? _subscription;

  @override
  List<AppUser> build() {
    final repository = ref.watch(usersRepositoryProvider);
    _subscription?.cancel();
    _subscription = repository.watchUsers().listen(
      (users) => state = users,
      // Keep the last known list on stream errors; pull-to-refresh
      // surfaces the error instead.
      onError: (_) {},
    );
    ref.onDispose(() => _subscription?.cancel());
    return const [];
  }

  UsersRepository get _repository => ref.read(usersRepositoryProvider);

  Future<void> load() async {
    state = await _repository.fetchUsers();
  }

  AppUser? byId(String id) {
    for (final user in state) {
      if (user.id == id) return user;
    }
    return null;
  }

  bool isEmailTaken(String email, {String? excludingId}) {
    final normalized = email.trim().toLowerCase();
    return state.any(
      (user) =>
          user.id != excludingId && user.email.toLowerCase() == normalized,
    );
  }

  int get activeSuperAdminCount =>
      state.where((user) => user.isSuperAdmin && user.active).length;

  /// True if deactivating/deleting/demoting [user] would leave the
  /// platform with no active super admin.
  bool isLastActiveSuperAdmin(AppUser user) {
    return user.isSuperAdmin && user.active && activeSuperAdminCount <= 1;
  }

  int activeUsersInShop(String shopId, {String? excludingId}) {
    return state
        .where(
          (user) =>
              user.shopId == shopId && user.active && user.id != excludingId,
        )
        .length;
  }

  Future<void> addUser(AppUser user, {required String password}) async {
    final created = await _repository.createUser(user, password: password);
    if (!state.any((item) => item.id == created.id)) {
      state = [created, ...state];
    }
  }

  Future<void> updateUser(AppUser user, {String? newPassword}) async {
    await _repository.updateUser(user, newPassword: newPassword);
    state = [
      for (final item in state)
        if (item.id == user.id) user else item,
    ];
  }

  Future<void> setActive(String userId, bool active) async {
    final user = byId(userId);
    if (user == null) return;
    await updateUser(user.copyWith(active: active, updatedAt: DateTime.now()));
  }

  Future<void> deleteUser(String userId) async {
    await _repository.deleteUser(userId);
    state = state.where((user) => user.id != userId).toList();
  }
}

final usersProvider = NotifierProvider<UsersNotifier, List<AppUser>>(
  UsersNotifier.new,
);
