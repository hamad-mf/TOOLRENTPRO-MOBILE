import 'package:cloud_firestore/cloud_firestore.dart';

/// Domain models serialize dates as ISO-8601 strings (see Shop.toMap /
/// AppUser.toMap). Firestore stores real Timestamps, so repositories
/// convert on the way in and out. These helpers convert the known date
/// fields of a document map in place on a copy.

const _dateFields = [
  'createdAt',
  'updatedAt',
  'lastLogin',
  'conditionUpdatedAt',
  // Rentals (Phase 4b). Payment entries inside `payments` keep ISO
  // strings, so they need no conversion.
  'startAt',
  'dueAt',
  'returnedAt',
];

Map<String, dynamic> encodeFirestoreDates(Map<String, dynamic> map) {
  final result = Map<String, dynamic>.of(map);
  for (final field in _dateFields) {
    final value = result[field];
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) result[field] = Timestamp.fromDate(parsed);
    }
  }
  return result;
}

Map<String, dynamic> decodeFirestoreDates(Map<String, dynamic> map) {
  final result = Map<String, dynamic>.of(map);
  for (final field in _dateFields) {
    final value = result[field];
    if (value is Timestamp) {
      result[field] = value.toDate().toIso8601String();
    }
  }
  return result;
}
