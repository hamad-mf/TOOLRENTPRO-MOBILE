import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../domain/inventory_logic.dart';
import '../domain/tool_item.dart';

/// User-facing inventory failure with a ready-to-show message.
class InventoryException implements Exception {
  const InventoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Categories + tools data access. Shop data lives in subcollections:
/// `shops/{shopId}/categories`, `shops/{shopId}/tools`. Rules let any
/// active shop member read/write those; role limits are enforced in
/// the UI (inventory_logic) — same model as the rest of the shop app.
///
/// `shops/{shopId}.currentToolsCount` is maintained transactionally
/// here on create/delete (rules allow members to update only that
/// counter + updatedAt on the shop doc).
abstract class InventoryRepository {
  Stream<List<ToolCategory>> watchCategories(String shopId);
  Stream<List<ToolItem>> watchTools(String shopId);

  Future<void> createCategory(
    String shopId, {
    required String name,
    required String iconKey,
    required int colorValue,
  });

  Future<void> updateCategory(
    String shopId,
    String categoryId, {
    required String name,
    required String iconKey,
    required int colorValue,
  });

  /// Throws [InventoryException] when tools still use the category.
  Future<void> deleteCategory(String shopId, ToolCategory category);

  /// Transactional: enforces maxTools and increments the counter.
  Future<void> createTool(
    String shopId,
    ToolItem tool, {
    required String createdBy,
  });

  Future<void> updateTool(
    String shopId,
    ToolItem tool, {
    required String updatedByName,
    required bool conditionChanged,
  });

  /// Transactional: deletes and decrements the counter (floor 0).
  Future<void> deleteTool(String shopId, ToolItem tool);

  Future<void> updateToolStatus(
    String shopId,
    String toolId,
    ToolStatus status,
  );

  Future<void> updateToolCondition(
    String shopId,
    String toolId,
    ToolCondition condition, {
    required String updatedByName,
  });
}

class FirestoreInventoryRepository implements InventoryRepository {
  FirestoreInventoryRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _categories(String shopId) =>
      _firestore.collection('shops').doc(shopId).collection('categories');

  CollectionReference<Map<String, dynamic>> _tools(String shopId) =>
      _firestore.collection('shops').doc(shopId).collection('tools');

  DocumentReference<Map<String, dynamic>> _shop(String shopId) =>
      _firestore.collection('shops').doc(shopId);

  @override
  Stream<List<ToolCategory>> watchCategories(String shopId) {
    return _categories(shopId).snapshots().map((snap) {
      final categories = snap.docs
          .map(
            (doc) =>
                ToolCategory.fromMap(doc.id, decodeFirestoreDates(doc.data())),
          )
          .toList();
      categories.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return categories;
    });
  }

  @override
  Stream<List<ToolItem>> watchTools(String shopId) {
    return _tools(shopId).snapshots().map((snap) {
      final tools = snap.docs
          .map(
            (doc) => ToolItem.fromMap(doc.id, decodeFirestoreDates(doc.data())),
          )
          .toList();
      tools.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return tools;
    });
  }

  @override
  Future<void> createCategory(
    String shopId, {
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {
    await _guard(
      () => _categories(shopId).add({
        'name': name.trim(),
        'slug': categorySlug(name),
        'icon': iconKey,
        'color': colorValue,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> updateCategory(
    String shopId,
    String categoryId, {
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {
    await _guard(
      () => _categories(shopId).doc(categoryId).update({
        'name': name.trim(),
        'slug': categorySlug(name),
        'icon': iconKey,
        'color': colorValue,
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> deleteCategory(String shopId, ToolCategory category) async {
    final inUse = await _guard(
      () => _tools(
        shopId,
      ).where('categoryId', isEqualTo: category.id).limit(1).get(),
    );
    if (inUse.docs.isNotEmpty) {
      throw InventoryException(
        'Cannot delete "${category.name}" — tools still use this '
        'category. Move or delete those tools first.',
      );
    }
    await _guard(() => _categories(shopId).doc(category.id).delete());
  }

  Map<String, dynamic> _toolData(ToolItem tool) => {
    'name': tool.name.trim(),
    'serialNumber': tool.serialNumber.trim(),
    'brand': tool.brand.trim(),
    'model': tool.model.trim(),
    'categoryId': tool.categoryId,
    'categoryName': tool.categoryName,
    'dailyRate': tool.dailyRate,
    'condition': tool.condition.value,
    'status': tool.status.value,
    'photoUrl': tool.photoUrl,
    'thumbUrl': tool.thumbUrl,
  };

  @override
  Future<void> createTool(
    String shopId,
    ToolItem tool, {
    required String createdBy,
  }) async {
    final shopRef = _shop(shopId);
    final toolRef = _tools(shopId).doc();
    await _guard(
      () => _firestore.runTransaction((tx) async {
        final shopSnap = await tx.get(shopRef);
        if (!shopSnap.exists) {
          throw const InventoryException(
            'Your shop could not be found. Contact support.',
          );
        }
        final shop = shopSnap.data()!;
        final count = (shop['currentToolsCount'] as num?)?.toInt() ?? 0;
        final max = (shop['maxTools'] as num?)?.toInt() ?? 0;
        if (count >= max) {
          throw InventoryException(
            'Tool limit reached ($count/$max). Contact support to increase it.',
          );
        }
        tx.set(toolRef, {
          ..._toolData(tool),
          'createdBy': createdBy,
          'conditionUpdatedBy': createdBy,
          'conditionUpdatedAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(shopRef, {
          'currentToolsCount': count + 1,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }),
    );
  }

  @override
  Future<void> updateTool(
    String shopId,
    ToolItem tool, {
    required String updatedByName,
    required bool conditionChanged,
  }) async {
    await _guard(
      () => _tools(shopId).doc(tool.id).update({
        ..._toolData(tool),
        if (conditionChanged) ...{
          'conditionUpdatedBy': updatedByName,
          'conditionUpdatedAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> deleteTool(String shopId, ToolItem tool) async {
    final shopRef = _shop(shopId);
    final toolRef = _tools(shopId).doc(tool.id);
    await _guard(
      () => _firestore.runTransaction((tx) async {
        final shopSnap = await tx.get(shopRef);
        tx.delete(toolRef);
        if (shopSnap.exists) {
          final count =
              (shopSnap.data()!['currentToolsCount'] as num?)?.toInt() ?? 0;
          tx.update(shopRef, {
            'currentToolsCount': count > 0 ? count - 1 : 0,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }),
    );
  }

  @override
  Future<void> updateToolStatus(
    String shopId,
    String toolId,
    ToolStatus status,
  ) async {
    await _guard(
      () => _tools(shopId).doc(toolId).update({
        'status': status.value,
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> updateToolCondition(
    String shopId,
    String toolId,
    ToolCondition condition, {
    required String updatedByName,
  }) async {
    await _guard(
      () => _tools(shopId).doc(toolId).update({
        'condition': condition.value,
        'conditionUpdatedBy': updatedByName,
        'conditionUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  /// Maps Firestore failures to friendly messages. InventoryException
  /// (limit / category-in-use) passes through untouched.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on InventoryException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const InventoryException(
          'Permission denied. The Firestore rules may need the '
          'Phase 3 update — ask the platform owner to publish them.',
        );
      }
      if (e.code == 'unavailable' || e.code == 'network-request-failed') {
        throw const InventoryException(
          'Network error. Check your connection and try again.',
        );
      }
      throw InventoryException('Something went wrong (${e.code}). Try again.');
    }
  }
}
