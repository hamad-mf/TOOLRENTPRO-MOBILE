/// Pure subscription-payment logic, unit-tested without Firebase.
/// Mirrors the Admin app's subscription logic — keep the two in
/// sync.
///
/// Data contract (written by the Super Admin):
/// `shops/{id}.subscriptionDueDay` is an int 1–31, or null/absent
/// when subscription tracking is disabled for the shop;
/// `shops/{id}.subscriptionPaidMonths` is an array of `"YYYY-MM"`
/// month keys the admin has marked paid.
///
/// For each monthly cycle, with the due date clamped to the
/// month's length (due day 31 in February is due on Feb 28/29):
///   * banner window: due − 5 days … due date
///   * grace window:  due + 1 … due + 3 days
///   * blocked:       due + 4 days onwards, while unpaid
/// A paid month never warns or blocks. The previous and current
/// cycles are both evaluated and the worst phase wins, so a
/// late-month due date still blocks in the first days of the
/// next month (e.g. due 31 Jan, unpaid → blocked from 4 Feb,
/// evaluated as January's cycle while February is current). The
/// next cycle is evaluated too, solely so an early-month due
/// day still gets its full banner window: due on the 2nd warns
/// from 28 Jan, not only from 1 Feb. It can only ever add a
/// banner — its grace/blocked days are still in the future.
///
/// Fail-open rule: a null or out-of-range due day disables the
/// check entirely — bad data must never lock a shop out. All
/// comparisons are date-only; the time of day never matters.
library;

/// Where a shop stands on its subscription payment.
enum SubscriptionPhase {
  /// Tracking off (no/invalid due day): never warn or block.
  disabled,

  /// Tracking on, nothing to show (before the banner window,
  /// or the relevant months are paid).
  ok,

  /// Inside the banner window (due − 5 … due), unpaid.
  bannerDue,

  /// Overdue but inside the grace window (due + 1 … due + 3).
  bannerOverdueGrace,

  /// Grace over (due + 4 onwards), unpaid: app is blocked.
  blocked,
}

/// The evaluated subscription state for one shop on one day.
class SubscriptionStatus {
  const SubscriptionStatus({
    required this.phase,
    this.dueDate,
    this.blockDate,
    this.monthKey,
  });

  /// Tracking disabled / invalid data: fail open.
  static const disabled = SubscriptionStatus(phase: SubscriptionPhase.disabled);

  final SubscriptionPhase phase;

  /// Due date of the cycle that produced [phase] (date-only).
  /// Null when [phase] is [SubscriptionPhase.disabled].
  final DateTime? dueDate;

  /// First blocked day of that cycle: [dueDate] + 4 days.
  /// Null when [phase] is [SubscriptionPhase.disabled].
  final DateTime? blockDate;

  /// `"YYYY-MM"` key of that cycle. Null when disabled.
  final String? monthKey;

  bool get isBlocked => phase == SubscriptionPhase.blocked;

  bool get showsBanner =>
      phase == SubscriptionPhase.bannerDue ||
      phase == SubscriptionPhase.bannerOverdueGrace;

  @override
  bool operator ==(Object other) =>
      other is SubscriptionStatus &&
      other.phase == phase &&
      other.dueDate == dueDate &&
      other.blockDate == blockDate &&
      other.monthKey == monthKey;

  @override
  int get hashCode => Object.hash(phase, dueDate, blockDate, monthKey);

  @override
  String toString() =>
      'SubscriptionStatus($phase, due: $dueDate, '
      'block: $blockDate, month: $monthKey)';
}

/// `"YYYY-MM"` key for the month containing [date], matching the
/// entries stored in `subscriptionPaidMonths`.
String monthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

String _monthKeyFor(int year, int month) => monthKey(DateTime(year, month));

/// Evaluates [dueDay]/[paidMonths] as of [today] (date-only).
///
/// Previous + current cycles (plus next, for the banner window
/// crossing a month start), worst phase wins; on a tie the
/// earlier cycle is reported, as it is the more overdue one.
/// Paid cycles are skipped; when every evaluated cycle is paid
/// the result is [SubscriptionPhase.ok] for the current cycle.
SubscriptionStatus subscriptionStatus({
  required int? dueDay,
  required Iterable<String> paidMonths,
  required DateTime today,
}) {
  if (dueDay == null || dueDay < 1 || dueDay > 31) {
    return SubscriptionStatus.disabled;
  }
  final day = DateTime(today.year, today.month, today.day);
  final paid = paidMonths.toSet();

  SubscriptionStatus? worst;
  // Previous month first so it wins ties (see doc comment).
  for (final offset in const [-1, 0, 1]) {
    final cycle = DateTime(day.year, day.month + offset);
    final key = _monthKeyFor(cycle.year, cycle.month);
    if (paid.contains(key)) continue;
    final status = _cycleStatus(
      dueDay: dueDay,
      year: cycle.year,
      month: cycle.month,
      key: key,
      today: day,
    );
    if (worst == null || status.phase.index > worst.phase.index) {
      worst = status;
    }
  }
  if (worst != null) return worst;

  // Every evaluated cycle paid: ok, against the current cycle.
  final due = _dueDate(dueDay, day.year, day.month);
  return SubscriptionStatus(
    phase: SubscriptionPhase.ok,
    dueDate: due,
    blockDate: _addDays(due, 4),
    monthKey: monthKey(day),
  );
}

SubscriptionStatus _cycleStatus({
  required int dueDay,
  required int year,
  required int month,
  required String key,
  required DateTime today,
}) {
  final due = _dueDate(dueDay, year, month);
  final block = _addDays(due, 4);
  final phase = switch (today.compareTo(_addDays(due, -5))) {
    < 0 => SubscriptionPhase.ok,
    _ when !today.isAfter(due) => SubscriptionPhase.bannerDue,
    _ when today.isBefore(block) => SubscriptionPhase.bannerOverdueGrace,
    _ => SubscriptionPhase.blocked,
  };
  return SubscriptionStatus(
    phase: phase,
    dueDate: due,
    blockDate: block,
    monthKey: key,
  );
}

/// Due date for [dueDay] in a month, clamped to its length
/// (31 → Feb 28, or Feb 29 in a leap year).
DateTime _dueDate(int dueDay, int year, int month) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, dueDay > lastDay ? lastDay : dueDay);
}

/// Date-only arithmetic; normalizes across month/year bounds.
DateTime _addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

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

/// "2 Jan 2027" without an intl dependency — same style as the
/// rental/inventory date formatters.
String formatSubscriptionDate(DateTime? date) {
  if (date == null) return '—';
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}
