import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../../admin_key/data/firebase_admin_api.dart';
import '../domain/app_user.dart';

/// Data layer for users (`users/{uid}` in Firestore + Firebase Auth).
///
/// The UI only talks to this interface (through [UsersNotifier]).
/// [FirestoreUsersRepository] is the real implementation: Auth account
/// operations go through the Admin REST API (imported service-account
/// key), profile documents through Firestore. [MockUsersRepository]
/// remains for widget tests.
abstract class UsersRepository {
  Stream<List<AppUser>> watchUsers();
  Future<List<AppUser>> fetchUsers();

  /// Creates the Auth account + profile document and returns the user
  /// with its real uid (the incoming [AppUser.id] is temporary).
  Future<AppUser> createUser(AppUser user, {required String password});
  Future<void> updateUser(AppUser user, {String? newPassword});
  Future<void> deleteUser(String userId);
}

Map<String, dynamic> _claimsFor(AppUser user) => {
  'role': user.role.value,
  'shopId': user.shopId,
};

class FirestoreUsersRepository implements UsersRepository {
  FirestoreUsersRepository({
    required FirebaseAdminApi adminApi,
    FirebaseFirestore? firestore,
  }) : _adminApi = adminApi,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAdminApi _adminApi;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  DocumentReference<Map<String, dynamic>> _shopDoc(String shopId) =>
      _firestore.collection('shops').doc(shopId);

  @override
  Stream<List<AppUser>> watchUsers() {
    return _users
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) =>
                    AppUser.fromMap(doc.id, decodeFirestoreDates(doc.data())),
              )
              .toList(),
        );
  }

  @override
  Future<List<AppUser>> fetchUsers() async {
    final snapshot = await _users.orderBy('createdAt', descending: true).get();
    return snapshot.docs
        .map((doc) => AppUser.fromMap(doc.id, decodeFirestoreDates(doc.data())))
        .toList();
  }

  @override
  Future<AppUser> createUser(AppUser user, {required String password}) async {
    // Auth first: if this throws (no key imported, email exists, …)
    // nothing has been written anywhere.
    final uid = await _adminApi.createUser(
      email: user.email,
      password: password,
      displayName: user.displayName,
      disabled: !user.active,
      customClaims: _claimsFor(user),
    );
    final created = AppUser(
      id: uid,
      displayName: user.displayName,
      email: user.email,
      role: user.role,
      shopId: user.shopId,
      active: user.active,
      lastLogin: user.lastLogin,
      processedRentalsCount: user.processedRentalsCount,
      createdAt: user.createdAt,
      updatedAt: user.updatedAt,
    );
    try {
      final batch = _firestore.batch();
      batch.set(_users.doc(uid), encodeFirestoreDates(created.toMap()));
      if (created.shopId != null) {
        batch.update(_shopDoc(created.shopId!), {
          'currentUsersCount': FieldValue.increment(1),
        });
      }
      await batch.commit();
    } catch (e) {
      // No silent orphan: tell the admin exactly which Auth account
      // exists without a profile document.
      throw AdminApiException(
        'Auth user created (uid: $uid) but saving the profile failed: '
        '$e Create users/$uid manually in the Firestore console, or '
        'delete uid $uid in Authentication and try again.',
      );
    }
    return created;
  }

  @override
  Future<void> updateUser(AppUser user, {String? newPassword}) async {
    final existingDoc = await _users.doc(user.id).get();
    final existingData = existingDoc.data();
    final previousShopId = existingData == null
        ? null
        : existingData['shopId'] as String?;

    // Auth side first (email/password/disabled/claims). Throws the
    // "import key in Settings" prompt when no key is imported.
    await _adminApi.updateUser(
      user.id,
      email: user.email,
      password: newPassword,
      displayName: user.displayName,
      disabled: !user.active,
      customClaims: _claimsFor(user),
    );

    try {
      final batch = _firestore.batch();
      batch.set(
        _users.doc(user.id),
        encodeFirestoreDates(user.toMap()),
        SetOptions(merge: true),
      );
      if (previousShopId != user.shopId) {
        if (previousShopId != null) {
          batch.update(_shopDoc(previousShopId), {
            'currentUsersCount': FieldValue.increment(-1),
          });
        }
        if (user.shopId != null) {
          batch.update(_shopDoc(user.shopId!), {
            'currentUsersCount': FieldValue.increment(1),
          });
        }
      }
      await batch.commit();
    } catch (e) {
      throw AdminApiException(
        'Auth account updated (uid: ${user.id}) but saving the profile '
        'failed: $e Retry the edit to sync the profile document.',
      );
    }
  }

  @override
  Future<void> deleteUser(String userId) async {
    final existingDoc = await _users.doc(userId).get();
    final shopId = existingDoc.data()?['shopId'] as String?;

    // Auth first; a missing Auth account is treated as already
    // deleted so a retry can finish removing the profile.
    await _adminApi.deleteUser(userId);

    final batch = _firestore.batch();
    batch.delete(_users.doc(userId));
    if (shopId != null) {
      batch.update(_shopDoc(shopId), {
        'currentUsersCount': FieldValue.increment(-1),
      });
    }
    await batch.commit();
  }
}

/// In-memory mock implementation with realistic demo data.
/// Changes live for the app session only — nothing is persisted yet,
/// and passwords are accepted but never stored.
class MockUsersRepository implements UsersRepository {
  MockUsersRepository({List<AppUser>? seed})
    : _users = List.of(seed ?? _seedUsers);

  final List<AppUser> _users;

  @override
  Stream<List<AppUser>> watchUsers() async* {
    yield List.unmodifiable(_users);
  }

  @override
  Future<List<AppUser>> fetchUsers() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return List.unmodifiable(_users);
  }

  @override
  Future<AppUser> createUser(AppUser user, {required String password}) async {
    _users.insert(0, user);
    return user;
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
