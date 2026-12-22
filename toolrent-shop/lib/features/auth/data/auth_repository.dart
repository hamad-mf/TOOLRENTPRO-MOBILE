import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../domain/app_user.dart';
import '../domain/session.dart';
import '../domain/shop.dart';

/// Authentication, profile/shop/settings streams, dashboard counts.
///
/// The Shop app admits active shop users (shop-admin / manager /
/// counter-staff / floor-staff) whose shop is active. Accounts are
/// created by the Super Admin (shop owner) and by owners through
/// the ToolRent server (staff) — never self-registered here.
abstract class AuthRepository {
  Stream<User?> authStateChanges();
  Future<void> signIn({required String email, required String password});
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
  Stream<AppUser?> watchProfile(String uid);
  Stream<Shop?> watchShop(String shopId);
  Stream<PlatformSettings> watchSettings();
  Future<DashboardCounts> fetchCounts(String shopId);
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Stream<User?> authStateChanges() => _auth.authStateChanges();

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapAuthErrorCode(e.code));
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapAuthErrorCode(e.code));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Stream<AppUser?> watchProfile(String uid) {
    return _firestore.collection('users').doc(uid).snapshots().map((doc) {
      final data = doc.data();
      if (data == null) return null;
      return AppUser.fromMap(doc.id, decodeFirestoreDates(data));
    });
  }

  @override
  Stream<Shop?> watchShop(String shopId) {
    return _firestore.collection('shops').doc(shopId).snapshots().map((doc) {
      final data = doc.data();
      if (data == null) return null;
      return Shop.fromMap(doc.id, decodeFirestoreDates(data));
    });
  }

  @override
  Stream<PlatformSettings> watchSettings() {
    // Errors surface to the gate, which fails open (defaults,
    // maintenance off) — a settings read failure must never
    // lock every shop out of the app.
    return _firestore
        .collection('settings')
        .doc('platform')
        .snapshots()
        .map((doc) => PlatformSettings.fromMap(doc.data()));
  }

  /// Count-aggregation queries over the shop subcollections.
  /// Missing subcollections count as zero; any failure degrades
  /// to zeros instead of breaking the dashboard.
  @override
  Future<DashboardCounts> fetchCounts(String shopId) async {
    final shopRef = _firestore.collection('shops').doc(shopId);
    Future<int> count(Query<Map<String, dynamic>> query) async {
      try {
        final snap = await query.count().get();
        return snap.count ?? 0;
      } catch (_) {
        return 0;
      }
    }

    final tools = shopRef.collection('tools');
    final results = await Future.wait([
      count(tools),
      count(tools.where('status', isEqualTo: 'available')),
      count(tools.where('status', isEqualTo: 'rented')),
      count(tools.where('status', isEqualTo: 'maintenance')),
      count(shopRef.collection('customers')),
      count(shopRef.collection('rentals').where('status', isEqualTo: 'active')),
    ]);
    return DashboardCounts(
      totalTools: results[0],
      availableTools: results[1],
      rentedTools: results[2],
      maintenanceTools: results[3],
      customers: results[4],
      activeRentals: results[5],
    );
  }
}

/// User-facing authentication failure with a ready-to-show message.
class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Maps FirebaseAuth error codes to messages safe to show in the UI.
/// Pure function, unit-tested without Firebase. Same mapping as the
/// Admin app.
String mapAuthErrorCode(String code) {
  switch (code) {
    case 'invalid-email':
      return 'That email address is not valid.';
    case 'user-not-found':
    case 'invalid-credential':
    case 'wrong-password':
      return 'Incorrect email or password.';
    case 'user-disabled':
      return 'This account has been disabled. Contact your shop owner.';
    case 'too-many-requests':
      return 'Too many attempts. Wait a few minutes and try again.';
    case 'network-request-failed':
      return 'Network error. Check your connection and try again.';
    case 'operation-not-allowed':
      return 'Email/password sign-in is not enabled for this project yet.';
    default:
      return 'Sign-in failed ($code). Please try again.';
  }
}
