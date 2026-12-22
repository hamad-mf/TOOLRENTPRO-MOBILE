import '../../auth/domain/app_user.dart';

/// Roles a shop owner may assign to their own staff. Owners cannot
/// create another shop-admin or a super-admin — the ToolRent server
/// enforces the same list (toolrent-server/src/logic.js).
const List<UserRole> assignableStaffRoles = [
  UserRole.manager,
  UserRole.counterStaff,
  UserRole.floorStaff,
];

/// Owner first, then alphabetical by name (email as tie-breaker).
List<AppUser> sortStaff(List<AppUser> staff) {
  final sorted = [...staff];
  sorted.sort((a, b) {
    final aOwner = a.role == UserRole.shopAdmin;
    final bOwner = b.role == UserRole.shopAdmin;
    if (aOwner != bOwner) return aOwner ? -1 : 1;
    final byName = a.displayName.toLowerCase().compareTo(
      b.displayName.toLowerCase(),
    );
    if (byName != 0) return byName;
    return a.email.toLowerCase().compareTo(b.email.toLowerCase());
  });
  return sorted;
}

/// Case-insensitive search over name and email.
List<AppUser> filterStaff(List<AppUser> staff, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return staff;
  return staff
      .where(
        (user) =>
            user.displayName.toLowerCase().contains(q) ||
            user.email.toLowerCase().contains(q),
      )
      .toList();
}

/// Whether the owner may manage [target] from this app. Owners manage
/// manager/counter/floor staff and their own name — never another
/// shop-admin or super-admin (server enforces this too).
bool canManageTarget({required String currentUid, required AppUser target}) {
  if (target.id == currentUid) return true;
  return assignableStaffRoles.contains(target.role);
}
