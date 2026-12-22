/// Pure subscription-cycle logic shared (by contract) with the Shop
/// app. The shop document carries:
///
/// - `subscriptionDueDay`: int 1-31, or null/absent = disabled.
/// - `subscriptionPaidMonths`: array of `"YYYY-MM"` strings.
///
/// This file has no Flutter/Firebase dependency so the phase matrix
/// can be unit-tested directly. All comparisons are date-only: the
/// time-of-day of `today` never changes the result.
library;

/// `"YYYY-MM"` key for the month containing [date].
String monthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

/// Whether [dueDay] is a usable subscription due day. Anything else
/// (null, < 1, > 31) means the subscription is disabled — fail open,
/// so a malformed document can never block a shop.
bool isValidSubscriptionDueDay(int? dueDay) =>
    dueDay != null && dueDay >= 1 && dueDay <= 31;

/// How a shop's subscription stands today.
///
/// - [disabled]: no (valid) due day set; never banner/block.
/// - [ok]: nothing to show (paid, or still before the banner window).
/// - [bannerDue]: unpaid and inside the reminder window
///   (due-5 days through the due day).
/// - [bannerOverdueGrace]: unpaid, 1-3 days past due; banner only.
/// - [blocked]: unpaid, 4+ days past due; shop app blocks access.
enum SubscriptionPhase { disabled, ok, bannerDue, bannerOverdueGrace, blocked }

/// The evaluated status of one subscription cycle.
///
/// [dueDate], [blockDate] and [monthKey] describe the cycle that
/// decided the result (the worst of the previous, current and next
/// month cycles; on a tie the earlier cycle wins, as it is the more
/// overdue one). For an [SubscriptionPhase.ok] result they describe
/// the current month's cycle. All three are null when disabled.
class SubscriptionStatus {
  final SubscriptionPhase phase;
  final DateTime? dueDate;

  /// First blocked day (due + 4) of the deciding cycle.
  final DateTime? blockDate;

  /// `"YYYY-MM"` of the deciding cycle.
  final String? monthKey;

  const SubscriptionStatus({
    required this.phase,
    this.dueDate,
    this.blockDate,
    this.monthKey,
  });

  /// First reminder-banner day of the deciding cycle (due - 5).
  DateTime? get bannerStartDate => dueDate?.subtract(const Duration(days: 5));

  /// Last grace day of the deciding cycle (due + 3).
  DateTime? get graceEndDate => dueDate?.add(const Duration(days: 3));

  bool get isBlocked => phase == SubscriptionPhase.blocked;
}

/// Due date of the cycle for [month] (any day in that month) with
/// [dueDay] clamped to the month's length, e.g. due day 31 in
/// February 2027 lands on 28 Feb. Date-only (midnight local).
///
/// Assumes [dueDay] is valid (see [isValidSubscriptionDueDay]);
/// out-of-range values are clamped into 1-31 first.
DateTime subscriptionDueDate(int dueDay, DateTime month) {
  final clampedDay = dueDay.clamp(1, 31);
  // Day 0 of the next month is the last day of this month.
  final lastDay = DateTime(month.year, month.month + 1, 0).day;
  return DateTime(
    month.year,
    month.month,
    clampedDay > lastDay ? lastDay : clampedDay,
  );
}

int _severity(SubscriptionPhase phase) => switch (phase) {
  SubscriptionPhase.disabled => -1,
  SubscriptionPhase.ok => 0,
  SubscriptionPhase.bannerDue => 1,
  SubscriptionPhase.bannerOverdueGrace => 2,
  SubscriptionPhase.blocked => 3,
};

/// Evaluates the previous, current and next month cycles against [today]
/// and returns the worst result (blocked > grace > banner > ok).
///
/// A paid cycle is skipped entirely. An unpaid cycle is:
/// banner from due-5 through the due day, grace due+1..due+3, and
/// blocked from due+4 onwards (so a previous month left unpaid
/// keeps the shop blocked into the next month until it is marked
/// paid). The next cycle is included so an early due day (1-5)
/// still gets its full banner window starting due-5 in the
/// previous month; it can only raise a banner, never grace/block.
SubscriptionStatus subscriptionStatus({
  required int? dueDay,
  required List<String> paidMonths,
  required DateTime today,
}) {
  if (!isValidSubscriptionDueDay(dueDay)) {
    return const SubscriptionStatus(phase: SubscriptionPhase.disabled);
  }
  final validDueDay = dueDay!;
  final todayDate = DateTime(today.year, today.month, today.day);
  final paid = paidMonths.toSet();

  SubscriptionStatus? worst;
  // Previous month first so it wins ties (more overdue).
  for (final month in [
    DateTime(today.year, today.month - 1),
    DateTime(today.year, today.month),
    DateTime(today.year, today.month + 1),
  ]) {
    final key = monthKey(month);
    final due = subscriptionDueDate(validDueDay, month);
    final block = due.add(const Duration(days: 4));

    if (paid.contains(key)) {
      // Paid cycles never raise the phase, but the current cycle
      // still provides the dates for an "ok" result.
      if (month.month == today.month && month.year == today.year) {
        worst ??= SubscriptionStatus(
          phase: SubscriptionPhase.ok,
          dueDate: due,
          blockDate: block,
          monthKey: key,
        );
      }
      continue;
    }

    final bannerStart = due.subtract(const Duration(days: 5));
    final phase = !todayDate.isBefore(block)
        ? SubscriptionPhase.blocked
        : todayDate.isAfter(due)
        ? SubscriptionPhase.bannerOverdueGrace
        : !todayDate.isBefore(bannerStart)
        ? SubscriptionPhase.bannerDue
        : SubscriptionPhase.ok;

    final candidate = SubscriptionStatus(
      phase: phase,
      dueDate: due,
      blockDate: block,
      monthKey: key,
    );
    if (worst == null || _severity(phase) > _severity(worst.phase)) {
      worst = candidate;
    }
  }

  // The current cycle always produces a candidate (paid or not),
  // so worst is never null here.
  return worst!;
}

/// The [count] most recent month starts, descending, including the
/// current month. E.g. `lastMonths(DateTime(2027, 1, 15), 3)` is
/// Jan 2027, Dec 2026, Nov 2026. Returns empty for count <= 0.
List<DateTime> lastMonths(DateTime today, int count) {
  if (count <= 0) return const [];
  return [
    for (var i = 0; i < count; i++) DateTime(today.year, today.month - i),
  ];
}
