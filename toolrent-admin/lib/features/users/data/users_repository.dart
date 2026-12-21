import '../domain/app_user.dart';

/// Data layer for users.
///
/// The UI only talks to this interface (through [UsersNotifier]), so a
/// Firebase Auth + Firestore implementation can replace
/// [MockUsersRepository] later without touching any screen.
abstract class UsersRepository {
  Future<List<AppUser>> fetchUsers();
  Future<void> createUser(AppUser user, {required String password});
  Future<void> updateUser(AppUser user, {String? newPassword});
  Future<void> deleteUser(String userId);
}

/// In-memory mock implementation with realistic demo data.
/// Changes live for the app session only — nothing is persisted yet,
/// and passwords are accepted but never stored.
class MockUsersRepository implements UsersRepository {
  final List<AppUser> _users = List.of(_seedUsers);

  @override
  Future<List<AppUser>> fetchUsers() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return List.unmodifiable(_users);
  }

  @override
  Future<void> createUser(AppUser user, {required String password}) async {
    _users.insert(0, user);
  }

  @override
  Future<void> updateUser(AppUser user, {String? newPassword}) async {
    final index = _users.indexWhere((item) => item.id == user.id);
    if (index != -1) _users[index] = user;
  }

  @override
  Future<void> deleteUser(String userId) async {
    _users.removeWhere((item) => item.id == userId);
  }
}

final List<AppUser> _seedUsers = [
  AppUser(
    id: 'user-1',
    displayName: 'Platform Admin',
    email: 'admin@toolrent.com',
    role: UserRole.superAdmin,
    shopId: null,
    active: true,
    lastLogin: DateTime(2026, 12, 21, 9, 30),
    processedRentalsCount: 0,
    createdAt: DateTime(2026, 7, 1),
    updatedAt: DateTime(2026, 12, 21),
  ),
  AppUser(
    id: 'user-2',
    displayName: 'Platform Support',
    email: 'support@toolrent.com',
    role: UserRole.superAdmin,
    shopId: null,
    active: true,
    lastLogin: DateTime(2026, 12, 20, 16, 5),
    processedRentalsCount: 0,
    createdAt: DateTime(2026, 7, 1),
    updatedAt: DateTime(2026, 12, 20),
  ),
  AppUser(
    id: 'user-3',
    displayName: 'Rafeeq Udma',
    email: 'rafeeq@udmatools.example',
    role: UserRole.shopAdmin,
    shopId: 'shop-1',
    active: true,
    lastLogin: DateTime(2026, 12, 21, 8, 12),
    processedRentalsCount: 142,
    createdAt: DateTime(2026, 7, 4),
    updatedAt: DateTime(2026, 12, 10),
  ),
  AppUser(
    id: 'user-4',
    displayName: 'Suresh Kumar',
    email: 'suresh@toolspoint.example',
    role: UserRole.shopAdmin,
    shopId: 'shop-2',
    active: true,
    lastLogin: DateTime(2026, 12, 19, 11, 40),
    processedRentalsCount: 98,
    createdAt: DateTime(2026, 8, 12),
    updatedAt: DateTime(2026, 12, 8),
  ),
  AppUser(
    id: 'user-5',
    displayName: 'Anjali Nair',
    email: 'anjali@kochipower.example',
    role: UserRole.manager,
    shopId: 'shop-3',
    active: true,
    lastLogin: DateTime(2026, 12, 18, 15, 22),
    processedRentalsCount: 76,
    createdAt: DateTime(2026, 9, 2),
    updatedAt: DateTime(2026, 11, 28),
  ),
  AppUser(
    id: 'user-6',
    displayName: 'Vijay Menon',
    email: 'vijay@thrissurtool.example',
    role: UserRole.counterStaff,
    shopId: 'shop-4',
    active: true,
    lastLogin: DateTime(2026, 12, 17, 10, 3),
    processedRentalsCount: 210,
    createdAt: DateTime(2026, 10, 15),
    updatedAt: DateTime(2026, 12, 1),
  ),
  AppUser(
    id: 'user-7',
    displayName: 'Femi Adeyemi',
    email: 'femi@lagosgen.example',
    role: UserRole.floorStaff,
    shopId: 'shop-6',
    active: true,
    lastLogin: DateTime(2026, 12, 16, 13, 47),
    processedRentalsCount: 54,
    createdAt: DateTime(2026, 11, 18),
    updatedAt: DateTime(2026, 12, 15),
  ),
  AppUser(
    id: 'user-8',
    displayName: 'Old Staff Account',
    email: 'former@malabar.example',
    role: UserRole.counterStaff,
    shopId: 'shop-5',
    active: false,
    lastLogin: DateTime(2026, 11, 2, 9, 15),
    processedRentalsCount: 31,
    createdAt: DateTime(2026, 10, 30),
    updatedAt: DateTime(2026, 11, 20),
  ),
];
