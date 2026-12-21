import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/users_repository.dart';
import '../../domain/app_user.dart';

final usersRepositoryProvider = Provider<UsersRepository>(
  (ref) => MockUsersRepository(),
);

/// Holds the user list and applies in-memory CRUD on top of the
/// repository. Swap [usersRepositoryProvider] for a Firebase
/// implementation later and this notifier stays as-is.
class UsersNotifier extends Notifier<List<AppUser>> {
  @override
  List<AppUser> build() {
    // Rebuild (and reload) if the repository implementation changes,
    // e.g. when the mock is swapped for Firebase.
    ref.watch(usersRepositoryProvider);
    // load() assigns state only after its await, so this does not
    // set state during build.
    load();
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
    await _repository.createUser(user, password: password);
    state = [user, ...state];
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
