import 'package:flutter/material.dart';

import '../../auth/domain/app_user.dart';
import 'tool_item.dart';

/// Pure inventory logic: role matrix, filtering, validation.
/// Unit-tested without Firebase.

/// Owner + manager manage categories and tools (create/edit/delete).
bool canManageCategories(UserRole role) =>
    role == UserRole.shopAdmin || role == UserRole.manager;

bool canManageTools(UserRole role) =>
    role == UserRole.shopAdmin || role == UserRole.manager;

/// Counter staff (plus owner/manager) may change a tool's status.
bool canChangeToolStatus(UserRole role) =>
    canManageTools(role) || role == UserRole.counterStaff;

/// Floor staff (plus owner/manager) may update physical condition.
bool canUpdateToolCondition(UserRole role) =>
    canManageTools(role) || role == UserRole.floorStaff;

/// URL-friendly slug preview for a category name.
String categorySlug(String name) {
  final slug = name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'category' : slug;
}

String? validateCategoryName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Enter a category name';
  if (name.length > 100) return 'Max 100 characters';
  return null;
}

String? validateToolName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Enter a tool name';
  if (name.length > 150) return 'Max 150 characters';
  return null;
}

/// Parses a daily-rate field. Returns null when invalid.
double? parseDailyRate(String? value) {
  final text = (value ?? '').trim().replaceAll(',', '').replaceAll('₹', '');
  if (text.isEmpty) return null;
  final rate = double.tryParse(text);
  if (rate == null || rate < 0 || rate > 10000000) return null;
  return rate;
}

String? validateDailyRate(String? value) {
  if ((value ?? '').trim().isEmpty) return 'Enter the daily rate';
  if (parseDailyRate(value) == null) return 'Enter a valid amount in ₹';
  return null;
}

/// Search (name/serial/brand/model/category) + status + category filter.
List<ToolItem> filterTools(
  List<ToolItem> tools, {
  String query = '',
  ToolStatus? status,
  String? categoryId,
}) {
  final q = query.trim().toLowerCase();
  final filtered = tools.where((tool) {
    if (status != null && tool.status != status) return false;
    if (categoryId != null && tool.categoryId != categoryId) return false;
    if (q.isEmpty) return true;
    final haystack =
        '${tool.name} ${tool.serialNumber} ${tool.brand} '
                '${tool.model} ${tool.categoryName}'
            .toLowerCase();
    return haystack.contains(q);
  }).toList();
  filtered.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return filtered;
}

/// Tool count per category id, computed from the tools stream.
Map<String, int> toolCountsByCategory(List<ToolItem> tools) {
  final counts = <String, int>{};
  for (final tool in tools) {
    final id = tool.categoryId;
    if (id != null && id.isNotEmpty) counts[id] = (counts[id] ?? 0) + 1;
  }
  return counts;
}

/// Selectable category icons, stored by key in Firestore.
const Map<String, IconData> categoryIcons = {
  'build': Icons.build_outlined,
  'drill': Icons.handyman_outlined,
  'power': Icons.power_outlined,
  'generator': Icons.electrical_services_outlined,
  'ladder': Icons.stairs_outlined,
  'saw': Icons.carpenter_outlined,
  'paint': Icons.format_paint_outlined,
  'garden': Icons.yard_outlined,
  'cleaning': Icons.cleaning_services_outlined,
  'lighting': Icons.lightbulb_outline,
  'vehicle': Icons.local_shipping_outlined,
  'other': Icons.category_outlined,
};

IconData categoryIcon(String key) =>
    categoryIcons[key] ?? Icons.category_outlined;

/// Selectable category colors (ARGB ints stored in Firestore).
const List<int> categoryColors = [
  0xFF0D6EFD, // blue
  0xFF10B981, // green
  0xFFF59E0B, // amber
  0xFFEF4444, // red
  0xFF8B5CF6, // purple
  0xFFEC4899, // pink
  0xFF14B8A6, // teal
  0xFF6B7280, // gray
];

/// Status chip colors (background tint applied by the widget).
Color toolStatusColor(ToolStatus status, {required bool dark}) {
  switch (status) {
    case ToolStatus.available:
      return dark ? const Color(0xFF34D399) : const Color(0xFF10B981);
    case ToolStatus.reserved:
      return dark ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B);
    case ToolStatus.rented:
      return dark ? const Color(0xFF60A5FA) : const Color(0xFF0D6EFD);
    case ToolStatus.maintenance:
      return dark ? const Color(0xFFF87171) : const Color(0xFFEF4444);
  }
}

/// Short date like "22 Dec 2026" without an intl dependency.
String formatInventoryDate(DateTime? date) {
  if (date == null) return '—';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}
