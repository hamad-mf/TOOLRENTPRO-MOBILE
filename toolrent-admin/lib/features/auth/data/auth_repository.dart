import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../../users/domain/app_user.dart';

/// Authentication + current-user profile.
///
/// The admin app only admits active super admins: [watchProfile]
/// streams the `users/{uid}` document so the route guard can react if
/// the profile is missing, deactivated, or not a super admin. The
/// first super-admin profile is created manually in the Firebase
/// console (see FIREBASE_SETUP.md) — the app never auto-creates one.
abstract class AuthRepository {
  Stream<User?> authStateChanges();
  Future<void> signIn({required String email, required String password});
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();

  /// The `users/{uid}` profile, or null if the document does not exist.
  Stream<AppUser?> watchProfile(String uid);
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
}

/// User-facing authentication failure with a ready-to-show message.
class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Maps FirebaseAuth error codes to messages safe to show in the UI.
/// Kept as a pure function so it can be unit-tested without Firebase.
String mapAuthErrorCode(String code) {
  switch (code) {
    case 'invalid-email':
      return 'That email address is not valid.';
    case 'user-not-found':
    case 'invalid-credential':
    case 'wrong-password':
      return 'Incorrect email or password.';
    case 'user-disabled':
      return 'This account has been disabled. Contact the platform owner.';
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
