import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/firebase/firestore_converters.dart';
import '../../../auth/domain/app_user.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/staff_server_client.dart';
import '../../domain/staff_logic.dart';

/// Builds the live staff stream for a shop. Separate provider so
/// tests can count how often the stream is (re)created.
final staffStreamFactoryProvider =
    Provider<Stream<List<AppUser>> Function(String shopId)>(
      (ref) =>
          (shopId) => FirebaseFirestore.instance
              .collection('users')
              .where('shopId', isEqualTo: shopId)
              .snapshots()
              .map(
                (snap) => sortStaff(
                  snap.docs
                      .map(
                        (doc) => AppUser.fromMap(
                          doc.id,
                          decodeFirestoreDates(doc.data()),
                        ),
                      )
                      .toList(),
                ),
              ),
    );

/// Live staff list for the signed-in user's shop (owner included).
/// Reads are allowed by Firestore rules only for the shop's owner;
/// writes go through the ToolRent server, never direct Firestore.
final staffListProvider = StreamProvider<List<AppUser>>((ref) {
  // Depend only on the shopId: watching the whole profile
  // recreated this Firestore stream on every profile re-emission,
  // flipping the staff screen back to its loading spinner
  // repeatedly (the reload loop reported 2026-12-22).
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) {
    return Stream.value(const []);
  }
  return ref.watch(staffStreamFactoryProvider)(shopId);
});

/// Server client authenticated with the owner's Firebase ID token.
final staffServerClientProvider = Provider<StaffServerClient>(
  (ref) => StaffServerClient(
    tokenProvider: ({bool forceRefresh = false}) async {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return null;
      return user.getIdToken(forceRefresh);
    },
  ),
);
