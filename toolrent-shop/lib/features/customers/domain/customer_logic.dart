import '../../auth/domain/app_user.dart';
import 'customer.dart';

/// Pure customer logic: role matrix, phone handling, validation,
/// masking, filtering. Unit-tested without Firebase.

/// Floor staff never see customers (also enforced in nav gating).
bool canViewCustomers(UserRole role) =>
    role == UserRole.shopAdmin ||
    role == UserRole.manager ||
    role == UserRole.counterStaff;

/// Owner, manager and counter staff register/edit customers —
/// counter staff are the ones facing the customer at checkout.
bool canEditCustomers(UserRole role) => canViewCustomers(role);

/// Only owner/manager delete; counter staff deactivate instead.
bool canDeleteCustomers(UserRole role) =>
    role == UserRole.shopAdmin || role == UserRole.manager;

/// Normalizes an Indian mobile number to its 10 digits.
/// Accepts "+91 98765 43210", "919876543210", "09876543210",
/// "98765 43210". Returns null when not a valid Indian mobile
/// (10 digits starting 6-9).
String? normalizeIndianPhone(String? value) {
  if (value == null) return null;
  var digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  } else if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (digits.length != 10) return null;
  if (!RegExp(r'^[6-9]').hasMatch(digits)) return null;
  return digits;
}

/// "+91 98765 43210" display form; falls back to the raw value.
String formatIndianPhone(String phone) {
  final normalized = normalizeIndianPhone(phone);
  if (normalized == null) return phone.trim();
  return '+91 ${normalized.substring(0, 5)} ${normalized.substring(5)}';
}

String? validateCustomerName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Enter the customer name';
  if (name.length > 100) return 'Max 100 characters';
  return null;
}

String? validateCustomerPhone(String? value) {
  if ((value ?? '').trim().isEmpty) return 'Enter the phone number';
  if (normalizeIndianPhone(value) == null) {
    return 'Enter a valid 10-digit mobile number';
  }
  return null;
}

/// Email is optional; validated only when present.
String? validateCustomerEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return null;
  final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  return valid ? null : 'Enter a valid email address';
}

/// Masks an ID number for list/detail: only the last 4 characters
/// show, e.g. "•••• •••• 9012". Full value only in the edit form.
String maskIdNumber(String idNumber) {
  final compact = idNumber.replaceAll(RegExp(r'\s+'), '');
  if (compact.isEmpty) return '';
  if (compact.length <= 4) return '••••';
  return '•••• •••• ${compact.substring(compact.length - 4)}';
}

/// Message shown when a phone already belongs to another customer.
String duplicatePhoneMessage(Customer existing) =>
    'This phone number is already registered to ${existing.name}. '
    'Open that customer instead of creating a duplicate.';

enum CustomerStatusFilter { all, active, inactive }

/// Search (name/phone/email) + active filter, name-sorted.
/// Phone search matches on digits so "98765" finds "+91 98765…".
List<Customer> filterCustomers(
  List<Customer> customers, {
  String query = '',
  CustomerStatusFilter status = CustomerStatusFilter.all,
}) {
  final q = query.trim().toLowerCase();
  final qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');
  final filtered = customers.where((customer) {
    if (status == CustomerStatusFilter.active && !customer.active) {
      return false;
    }
    if (status == CustomerStatusFilter.inactive && customer.active) {
      return false;
    }
    if (q.isEmpty) return true;
    if (customer.name.toLowerCase().contains(q)) return true;
    if (customer.email.toLowerCase().contains(q)) return true;
    if (qDigits.isNotEmpty) {
      final phoneDigits = customer.phoneNormalized.isNotEmpty
          ? customer.phoneNormalized
          : customer.phone.replaceAll(RegExp(r'[^0-9]'), '');
      if (phoneDigits.contains(qDigits)) return true;
    }
    return false;
  }).toList();
  filtered.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return filtered;
}

/// Finds a duplicate by normalized phone in an already-loaded list
/// (repository also checks Firestore; this is the pure core).
Customer? findDuplicateByPhone(
  List<Customer> customers,
  String phoneNormalized, {
  String? excludeId,
}) {
  if (phoneNormalized.isEmpty) return null;
  for (final customer in customers) {
    if (customer.id == excludeId) continue;
    final existing = customer.phoneNormalized.isNotEmpty
        ? customer.phoneNormalized
        : normalizeIndianPhone(customer.phone);
    if (existing == phoneNormalized) return customer;
  }
  return null;
}
