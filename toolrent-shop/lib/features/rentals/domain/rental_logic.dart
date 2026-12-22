import 'package:flutter/material.dart';

import '../../auth/domain/app_user.dart';
import 'rental.dart';

/// Pure rental logic: role matrix, money calculation, filtering,
/// validation. Unit-tested without Firebase.
///
/// Money rules (agreed for Phase 4b):
/// - Billed days = calendar days between start date and end date,
///   minimum 1 (same-day return bills 1 day; today→tomorrow = 1).
/// - Charge = days × daily rate − discount + other charges,
///   never below ₹0. All amounts rounded to 2dp (paise).
/// - Only Advance is collected up front (Phase 5: deposit removed
///   at Hamad's request — one money field at the counter).
/// - Balance = charge − amount paid, never below ₹0; collecting
///   more than the balance is blocked (overpay guard).

/// Owner, manager and counter staff run rentals. Floor staff never
/// see the Rentals tab (also enforced in nav gating).
bool canProcessRentals(UserRole role) =>
    role == UserRole.shopAdmin ||
    role == UserRole.manager ||
    role == UserRole.counterStaff;

/// Discounts need owner/manager approval; counter staff don't even
/// see the field at checkout.
bool canGiveDiscount(UserRole role) =>
    role == UserRole.shopAdmin || role == UserRole.manager;

/// Cancelling a booking: anyone who processes rentals. Cancelling
/// an already-active rental: owner/manager only.
bool canCancelBooking(UserRole role) => canProcessRentals(role);
bool canCancelActiveRental(UserRole role) => canGiveDiscount(role);

/// Round to paise (2 decimal places), half away from zero.
double roundMoney(double amount) => (amount * 100).round() / 100;

/// Calendar days billed between [start] and [end], minimum 1.
/// Time of day is ignored: Mon 10:00 → Tue 09:00 bills 1 day,
/// Mon → Mon bills 1, Mon → Wed bills 2.
int billedDays(DateTime start, DateTime end) {
  final startDay = DateTime(start.year, start.month, start.day);
  final endDay = DateTime(end.year, end.month, end.day);
  final days = endDay.difference(startDay).inDays;
  return days < 1 ? 1 : days;
}

/// Result of a charge calculation, all amounts in ₹ at 2dp.
class ChargeBreakdown {
  const ChargeBreakdown({
    required this.days,
    required this.baseCharge,
    required this.discount,
    required this.otherCharges,
    required this.totalCharge,
    required this.amountPaid,
    required this.balanceDue,
    required this.paymentStatus,
  });

  final int days;
  final double baseCharge;
  final double discount;
  final double otherCharges;
  final double totalCharge;
  final double amountPaid;
  final double balanceDue;
  final PaymentStatus paymentStatus;

  /// Paid more than the final charge (e.g. big advance, early
  /// return) — refund due to the customer.
  double get excessPaid =>
      amountPaid > totalCharge ? roundMoney(amountPaid - totalCharge) : 0;
}

PaymentStatus paymentStatusFor({
  required double totalCharge,
  required double amountPaid,
}) {
  if (amountPaid >= totalCharge) return PaymentStatus.paid;
  if (amountPaid > 0) return PaymentStatus.partial;
  return PaymentStatus.unpaid;
}

/// The one charge calculation used at checkout (estimate, end =
/// due date) and at return (final, end = return time).
ChargeBreakdown calculateCharge({
  required DateTime startAt,
  required DateTime endAt,
  required double dailyRate,
  double discount = 0,
  double otherCharges = 0,
  double amountPaid = 0,
}) {
  final days = billedDays(startAt, endAt);
  final base = roundMoney(days * dailyRate);
  final safeDiscount = roundMoney(discount < 0 ? 0 : discount);
  final safeOther = roundMoney(otherCharges < 0 ? 0 : otherCharges);
  var total = roundMoney(base - safeDiscount + safeOther);
  if (total < 0) total = 0;
  final paid = roundMoney(amountPaid < 0 ? 0 : amountPaid);
  var balance = roundMoney(total - paid);
  if (balance < 0) balance = 0;
  return ChargeBreakdown(
    days: days,
    baseCharge: base,
    discount: safeDiscount,
    otherCharges: safeOther,
    totalCharge: total,
    amountPaid: paid,
    balanceDue: balance,
    paymentStatus: paymentStatusFor(totalCharge: total, amountPaid: paid),
  );
}

/// Overpay guard: a collection may not exceed the balance due.
/// Returns an error message, or null when the amount is acceptable.
String? validateCollection(double amount, double balanceDue) {
  if (amount <= 0) return 'Enter an amount above ₹0';
  if (roundMoney(amount) > roundMoney(balanceDue)) {
    return 'Amount is more than the balance due';
  }
  return null;
}

/// Parses a money field ("500", "1,500.50", "₹500"). Null = invalid.
/// Empty parses to 0 when [emptyAsZero] (optional money fields).
double? parseMoney(String? value, {bool emptyAsZero = true}) {
  final text = (value ?? '').trim().replaceAll(',', '').replaceAll('₹', '');
  if (text.isEmpty) return emptyAsZero ? 0 : null;
  final amount = double.tryParse(text);
  if (amount == null || amount < 0 || amount > 100000000) return null;
  return roundMoney(amount);
}

String? validateMoneyField(String? value, {required String label}) {
  if (parseMoney(value) == null) return 'Enter a valid $label in ₹';
  return null;
}

enum RentalFilter { active, overdue, booked, returned, all }

/// Filter + search (customer/tool/number/phone), newest first.
/// Overdue is derived: active and past the due time.
List<Rental> filterRentals(
  List<Rental> rentals, {
  String query = '',
  RentalFilter filter = RentalFilter.all,
  required DateTime now,
}) {
  final q = query.trim().toLowerCase();
  final qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');
  final filtered = rentals.where((rental) {
    final matchesFilter = switch (filter) {
      RentalFilter.active => rental.status == RentalStatus.active,
      RentalFilter.overdue => rental.isOverdueAt(now),
      RentalFilter.booked => rental.status == RentalStatus.booked,
      RentalFilter.returned => rental.status == RentalStatus.returned,
      RentalFilter.all => true,
    };
    if (!matchesFilter) return false;
    if (q.isEmpty) return true;
    final haystack =
        '${rental.customerName} ${rental.toolName} '
                '${rental.toolSerial} ${rental.displayNumber} '
                '${rental.rentalNumber}'
            .toLowerCase();
    if (haystack.contains(q)) return true;
    if (qDigits.isNotEmpty &&
        rental.customerPhone
            .replaceAll(RegExp(r'[^0-9]'), '')
            .contains(qDigits)) {
      return true;
    }
    return false;
  }).toList();
  filtered.sort((a, b) {
    final aDate = a.createdAt ?? a.startAt;
    final bDate = b.createdAt ?? b.startAt;
    return bDate.compareTo(aDate);
  });
  return filtered;
}

/// Outstanding balance across rentals (cancelled excluded).
double totalOutstanding(List<Rental> rentals) => roundMoney(
  rentals
      .where((r) => r.status != RentalStatus.cancelled)
      .fold<double>(0, (sum, r) => sum + r.balanceDue),
);

int overdueCount(List<Rental> rentals, DateTime now) =>
    rentals.where((r) => r.isOverdueAt(now)).length;

/// Status chip colors (background tint applied by the widget).
Color rentalStatusColor(
  Rental rental, {
  required bool dark,
  required DateTime now,
}) {
  if (rental.isOverdueAt(now)) {
    return dark ? const Color(0xFFF87171) : const Color(0xFFEF4444);
  }
  switch (rental.status) {
    case RentalStatus.active:
      return dark ? const Color(0xFF60A5FA) : const Color(0xFF0D6EFD);
    case RentalStatus.booked:
      return dark ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B);
    case RentalStatus.returned:
      return dark ? const Color(0xFF34D399) : const Color(0xFF10B981);
    case RentalStatus.cancelled:
      return dark ? const Color(0xFF9AA1AB) : const Color(0xFF6B7280);
  }
}

/// Display label, with Overdue taking over the Active label.
String rentalStatusLabel(Rental rental, DateTime now) =>
    rental.isOverdueAt(now) ? 'Overdue' : rental.status.label;

/// "Due today" / "Overdue 2d" / "Due 24 Dec" badge text for
/// active rentals; null for other statuses.
String? dueBadgeLabel(Rental rental, DateTime now) {
  if (rental.status != RentalStatus.active) return null;
  if (rental.isOverdueAt(now)) {
    final days = rental.overdueDaysAt(now);
    return days <= 0 ? 'Overdue' : 'Overdue ${days}d';
  }
  if (rental.isDueTodayAt(now)) return 'Due today';
  return 'Due ${formatRentalDate(rental.dueAt)}';
}

const _months = [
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

/// "22 Dec 2026" without an intl dependency.
String formatRentalDate(DateTime? date) {
  if (date == null) return '—';
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}

/// "22 Dec 2026, 4:30 PM".
String formatRentalDateTime(DateTime? date) {
  if (date == null) return '—';
  final hour12 = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final suffix = date.hour < 12 ? 'AM' : 'PM';
  return '${formatRentalDate(date)}, $hour12:$minute $suffix';
}
