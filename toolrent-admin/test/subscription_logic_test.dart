import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/features/shops/data/shops_repository.dart';
import 'package:toolrent_admin/features/shops/domain/shop.dart';
import 'package:toolrent_admin/features/shops/domain/subscription_logic.dart';

void main() {
  group('monthKey / lastMonths / due date clamp', () {
    test('monthKey zero-pads', () {
      expect(monthKey(DateTime(2026, 12, 22)), '2026-12');
      expect(monthKey(DateTime(2027, 1, 5)), '2027-01');
    });

    test('lastMonths descends across the year boundary', () {
      expect(lastMonths(DateTime(2027, 1, 15), 6), [
        DateTime(2027, 1),
        DateTime(2026, 12),
        DateTime(2026, 11),
        DateTime(2026, 10),
        DateTime(2026, 9),
        DateTime(2026, 8),
      ]);
      expect(lastMonths(DateTime(2026, 12, 22), 1), [DateTime(2026, 12)]);
      expect(lastMonths(DateTime(2026, 12, 22), 0), isEmpty);
      expect(lastMonths(DateTime(2026, 12, 22), -3), isEmpty);
    });

    test('due day clamps to month length', () {
      expect(subscriptionDueDate(31, DateTime(2027, 2)), DateTime(2027, 2, 28));
      expect(subscriptionDueDate(31, DateTime(2028, 2)), DateTime(2028, 2, 29));
      expect(subscriptionDueDate(31, DateTime(2026, 4)), DateTime(2026, 4, 30));
      expect(subscriptionDueDate(15, DateTime(2026, 4)), DateTime(2026, 4, 15));
    });
  });

  group('subscriptionStatus phases (due day 10, previous month paid)', () {
    SubscriptionStatus at(
      DateTime today, {
      List<String> paid = const ['2026-11'],
    }) => subscriptionStatus(dueDay: 10, paidMonths: paid, today: today);

    test('before the banner window is ok, with current-cycle dates', () {
      final status = at(DateTime(2026, 12, 4)); // due - 6
      expect(status.phase, SubscriptionPhase.ok);
      expect(status.monthKey, '2026-12');
      expect(status.dueDate, DateTime(2026, 12, 10));
      expect(status.blockDate, DateTime(2026, 12, 14));
      expect(status.bannerStartDate, DateTime(2026, 12, 5));
      expect(status.graceEndDate, DateTime(2026, 12, 13));
    });

    test('banner from due-5 through the due day', () {
      expect(at(DateTime(2026, 12, 5)).phase, SubscriptionPhase.bannerDue);
      expect(at(DateTime(2026, 12, 9)).phase, SubscriptionPhase.bannerDue);
      expect(at(DateTime(2026, 12, 10)).phase, SubscriptionPhase.bannerDue);
    });

    test('grace due+1..due+3, blocked from due+4', () {
      for (final day in [11, 12, 13]) {
        expect(
          at(DateTime(2026, 12, day)).phase,
          SubscriptionPhase.bannerOverdueGrace,
          reason: 'Dec $day',
        );
      }
      expect(at(DateTime(2026, 12, 14)).phase, SubscriptionPhase.blocked);
      expect(at(DateTime(2026, 12, 31)).phase, SubscriptionPhase.blocked);
    });

    test('time of day does not change the phase', () {
      expect(
        at(DateTime(2026, 12, 10, 23, 59)).phase,
        SubscriptionPhase.bannerDue,
      );
      expect(at(DateTime(2026, 12, 14, 0, 1)).phase, SubscriptionPhase.blocked);
    });

    test('paid current + previous month is ok even after the due day', () {
      final status = at(
        DateTime(2026, 12, 20),
        paid: const ['2026-11', '2026-12'],
      );
      expect(status.phase, SubscriptionPhase.ok);
      expect(status.monthKey, '2026-12');
    });
  });

  group('previous month cycle', () {
    test('previous month unpaid blocks even when current is paid', () {
      final status = subscriptionStatus(
        dueDay: 10,
        paidMonths: const ['2026-12'],
        today: DateTime(2026, 12, 20),
      );
      expect(status.phase, SubscriptionPhase.blocked);
      expect(status.monthKey, '2026-11');
      expect(status.dueDate, DateTime(2026, 11, 10));
      expect(status.blockDate, DateTime(2026, 11, 14));
    });

    test('previous month grace beats current month ok', () {
      // Due 28: Feb 2027 due 28 Feb, grace 1-3 Mar, blocked 4 Mar.
      // March itself is paid, so only the previous cycle matters.
      for (final day in [1, 2, 3]) {
        final status = subscriptionStatus(
          dueDay: 28,
          paidMonths: const ['2027-03'],
          today: DateTime(2027, 3, day),
        );
        expect(
          status.phase,
          SubscriptionPhase.bannerOverdueGrace,
          reason: 'Mar $day',
        );
        expect(status.monthKey, '2027-02');
        expect(status.blockDate, DateTime(2027, 3, 4));
      }
      expect(
        subscriptionStatus(
          dueDay: 28,
          paidMonths: const ['2027-03'],
          today: DateTime(2027, 3, 4),
        ).phase,
        SubscriptionPhase.blocked,
      );
    });

    test('both months blocked reports the earlier (more overdue) one', () {
      final status = subscriptionStatus(
        dueDay: 10,
        paidMonths: const [],
        today: DateTime(2026, 12, 20),
      );
      expect(status.phase, SubscriptionPhase.blocked);
      expect(status.monthKey, '2026-11');
    });
  });

  group('early due day and month-end clamp', () {
    test('due 2: banner on 1-2 Feb, grace 3-5, blocked 6 Feb', () {
      SubscriptionStatus at(DateTime today) => subscriptionStatus(
        dueDay: 2,
        paidMonths: const ['2027-01'],
        today: today,
      );
      expect(at(DateTime(2027, 2, 1)).phase, SubscriptionPhase.bannerDue);
      expect(at(DateTime(2027, 2, 2)).phase, SubscriptionPhase.bannerDue);
      for (final day in [3, 4, 5]) {
        expect(
          at(DateTime(2027, 2, day)).phase,
          SubscriptionPhase.bannerOverdueGrace,
          reason: 'Feb $day',
        );
      }
      final blocked = at(DateTime(2027, 2, 6));
      expect(blocked.phase, SubscriptionPhase.blocked);
      expect(blocked.blockDate, DateTime(2027, 2, 6));
    });

    test('next cycle banner starts due-5 in previous month', () {
      // Due 2 Feb: banner from 28 Jan, even though Jan is paid.
      SubscriptionStatus at(DateTime today) => subscriptionStatus(
        dueDay: 2,
        paidMonths: const ['2026-12', '2027-01'],
        today: today,
      );
      expect(at(DateTime(2027, 1, 27)).phase, SubscriptionPhase.ok);
      final banner = at(DateTime(2027, 1, 28));
      expect(banner.phase, SubscriptionPhase.bannerDue);
      expect(banner.monthKey, '2027-02');
      expect(banner.dueDate, DateTime(2027, 2, 2));
    });

    test('due 31 in February clamps to 28 Feb (2027)', () {
      SubscriptionStatus at(DateTime today) => subscriptionStatus(
        dueDay: 31,
        paidMonths: const ['2027-01'],
        today: today,
      );
      expect(at(DateTime(2027, 2, 22)).phase, SubscriptionPhase.ok);
      expect(at(DateTime(2027, 2, 23)).phase, SubscriptionPhase.bannerDue);
      expect(at(DateTime(2027, 2, 28)).phase, SubscriptionPhase.bannerDue);
      expect(
        at(DateTime(2027, 3, 1)).phase,
        SubscriptionPhase.bannerOverdueGrace,
      );
      expect(
        at(DateTime(2027, 3, 3)).phase,
        SubscriptionPhase.bannerOverdueGrace,
      );
      final blocked = at(DateTime(2027, 3, 4));
      expect(blocked.phase, SubscriptionPhase.blocked);
      expect(blocked.monthKey, '2027-02');
      expect(blocked.dueDate, DateTime(2027, 2, 28));
      expect(blocked.blockDate, DateTime(2027, 3, 4));
    });

    test('due 31 in leap February clamps to 29 Feb (2028)', () {
      final status = subscriptionStatus(
        dueDay: 31,
        paidMonths: const ['2028-01'],
        today: DateTime(2028, 2, 24),
      );
      expect(status.phase, SubscriptionPhase.bannerDue);
      expect(status.dueDate, DateTime(2028, 2, 29));
      expect(status.blockDate, DateTime(2028, 3, 4));
    });
  });

  group('year boundary Dec -> Jan', () {
    test('December grace runs into January, then blocks', () {
      // Due 30: Dec due 30 Dec, grace 31 Dec-2 Jan, blocked 3 Jan.
      SubscriptionStatus at(DateTime today) => subscriptionStatus(
        dueDay: 30,
        paidMonths: const ['2027-01'],
        today: today,
      );
      expect(
        at(DateTime(2027, 1, 1)).phase,
        SubscriptionPhase.bannerOverdueGrace,
      );
      expect(
        at(DateTime(2027, 1, 2)).phase,
        SubscriptionPhase.bannerOverdueGrace,
      );
      final blocked = at(DateTime(2027, 1, 3));
      expect(blocked.phase, SubscriptionPhase.blocked);
      expect(blocked.monthKey, '2026-12');
      expect(blocked.blockDate, DateTime(2027, 1, 3));
    });

    test('January banner is showing on 1 Jan for due day 5', () {
      final status = subscriptionStatus(
        dueDay: 5,
        paidMonths: const ['2026-12'],
        today: DateTime(2027, 1, 1),
      );
      expect(status.phase, SubscriptionPhase.bannerDue);
      expect(status.monthKey, '2027-01');
      expect(status.dueDate, DateTime(2027, 1, 5));
    });
  });

  group('disabled / invalid due day fails open', () {
    for (final dueDay in <int?>[null, 0, -1, 32, 99]) {
      test('dueDay $dueDay is disabled', () {
        final status = subscriptionStatus(
          dueDay: dueDay,
          paidMonths: const [],
          today: DateTime(2026, 12, 22),
        );
        expect(status.phase, SubscriptionPhase.disabled);
        expect(status.dueDate, isNull);
        expect(status.blockDate, isNull);
        expect(status.monthKey, isNull);
      });
    }
  });

  group('shop model subscription fields', () {
    Shop shop({int? dueDay = 5, List<String> paid = const ['2026-11']}) => Shop(
      id: 's1',
      name: 'Test Shop',
      slug: 'test-shop',
      systemName: 'Test Shop',
      phone: '9876543210',
      maxUsers: 5,
      maxTools: 50,
      active: true,
      features: const [],
      currentUsersCount: 1,
      currentToolsCount: 0,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      subscriptionDueDay: dueDay,
      subscriptionPaidMonths: paid,
    );

    test('toMap/fromMap round-trip', () {
      final restored = Shop.fromMap('s1', shop().toMap());
      expect(restored.subscriptionDueDay, 5);
      expect(restored.subscriptionPaidMonths, ['2026-11']);
    });

    test('old docs without subscription fields load as disabled', () {
      final restored = Shop.fromMap('s1', {'name': 'Old Shop'});
      expect(restored.subscriptionDueDay, isNull);
      expect(restored.subscriptionPaidMonths, isEmpty);
    });

    test('malformed stored values are sanitized on read', () {
      final restored = Shop.fromMap('s1', {
        'subscriptionDueDay': '5',
        'subscriptionPaidMonths': [
          '2026-12',
          'junk',
          '2026-13',
          '2026-11',
          '2026-12',
          202610,
        ],
      });
      expect(restored.subscriptionDueDay, isNull);
      expect(restored.subscriptionPaidMonths, ['2026-11', '2026-12']);
    });

    test('copyWith keeps, sets and clears the due day', () {
      final original = shop();
      expect(original.copyWith(active: false).subscriptionDueDay, 5);
      expect(original.copyWith(subscriptionDueDay: 10).subscriptionDueDay, 10);
      expect(
        original.copyWith(subscriptionDueDay: null).subscriptionDueDay,
        isNull,
      );
      expect(original.copyWith().subscriptionPaidMonths, ['2026-11']);
    });
  });

  group('repository subscription updates', () {
    Shop seed() => Shop(
      id: 's1',
      name: 'Test Shop',
      slug: 'test-shop',
      systemName: 'Test Shop',
      phone: '9876543210',
      maxUsers: 5,
      maxTools: 50,
      active: true,
      features: const [],
      currentUsersCount: 1,
      currentToolsCount: 0,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      subscriptionDueDay: 5,
      subscriptionPaidMonths: const ['2026-11'],
    );

    test('update fields contain only what was given', () {
      expect(subscriptionUpdateFields(dueDay: 10), {'subscriptionDueDay': 10});
      expect(subscriptionUpdateFields(dueDay: null), {
        'subscriptionDueDay': null,
      });
      expect(
        subscriptionUpdateFields(paidMonths: const ['2026-12', '2026-11']),
        {
          'subscriptionPaidMonths': ['2026-11', '2026-12'],
        },
      );
      expect(subscriptionUpdateFields(), isEmpty);
    });

    test('invalid values are rejected before any write', () {
      expect(() => subscriptionUpdateFields(dueDay: 0), throwsArgumentError);
      expect(() => subscriptionUpdateFields(dueDay: 32), throwsArgumentError);
      expect(
        () => subscriptionUpdateFields(paidMonths: const ['Dec 2026']),
        throwsArgumentError,
      );
    });

    test('mock partial updates leave the other field untouched', () async {
      final repo = MockShopsRepository(seed: [seed()]);
      await repo.updateSubscription('s1', dueDay: 10);
      var shop = (await repo.fetchShops()).single;
      expect(shop.subscriptionDueDay, 10);
      expect(shop.subscriptionPaidMonths, ['2026-11']);

      await repo.updateSubscription(
        's1',
        paidMonths: const ['2026-12', '2026-11', '2026-12'],
      );
      shop = (await repo.fetchShops()).single;
      expect(shop.subscriptionDueDay, 10);
      expect(shop.subscriptionPaidMonths, ['2026-11', '2026-12']);

      await repo.updateSubscription('s1', dueDay: null);
      shop = (await repo.fetchShops()).single;
      expect(shop.subscriptionDueDay, isNull);
      expect(shop.subscriptionPaidMonths, ['2026-11', '2026-12']);
    });

    test('shop form save (updateShop) cannot wipe subscription', () async {
      final repo = MockShopsRepository(seed: [seed()]);
      // A stale/form copy with no subscription data at all.
      final formCopy = seed().copyWith(
        name: 'Renamed Shop',
        subscriptionDueDay: null,
        subscriptionPaidMonths: const [],
      );
      await repo.updateShop(formCopy);
      final shop = (await repo.fetchShops()).single;
      expect(shop.name, 'Renamed Shop');
      expect(shop.subscriptionDueDay, 5);
      expect(shop.subscriptionPaidMonths, ['2026-11']);
    });
  });
}
