import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/core/theme/app_theme.dart';
import 'package:toolrent_admin/features/shops/data/shops_repository.dart';
import 'package:toolrent_admin/features/shops/domain/shop.dart';
import 'package:toolrent_admin/features/shops/domain/subscription_logic.dart';
import 'package:toolrent_admin/features/shops/presentation/providers/shops_provider.dart';
import 'package:toolrent_admin/features/shops/presentation/screens/shop_detail_screen.dart';
import 'package:toolrent_admin/features/shops/presentation/screens/subscription_screen.dart';
import 'package:toolrent_admin/features/shops/presentation/widgets/shop_card.dart';

/// Mock repository that also records updateSubscription calls, so
/// tests can assert the partial-update contract (only the changed
/// field is sent).
class _RecordingShopsRepository extends MockShopsRepository {
  _RecordingShopsRepository({super.seed});

  final List<String> subscriptionCalls = [];

  @override
  Future<void> updateSubscription(
    String shopId, {
    Object? dueDay = subscriptionDueDayUnset,
    List<String>? paidMonths,
  }) {
    final due = identical(dueDay, subscriptionDueDayUnset)
        ? 'unchanged'
        : '$dueDay';
    final paid = paidMonths == null ? 'unchanged' : '$paidMonths';
    subscriptionCalls.add('$shopId dueDay:$due paidMonths:$paid');
    return super.updateSubscription(
      shopId,
      dueDay: dueDay,
      paidMonths: paidMonths,
    );
  }
}

Shop _shop({
  String id = 's1',
  String name = 'Udma Tools Rent',
  int? dueDay = 5,
  List<String> paid = const ['2026-11'],
}) => Shop(
  id: id,
  name: name,
  slug: 'udma-tools-rent',
  systemName: name,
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

void main() {
  // Fixed "today" for the screen tests: 22 Dec 2026. With due day 5
  // and November paid, December is unpaid and blocked (from 9 Dec).
  final today = DateTime(2026, 12, 22);

  Future<_RecordingShopsRepository> pumpSubscription(
    WidgetTester tester, {
    Shop? shop,
    ThemeData? theme,
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = _RecordingShopsRepository(seed: [shop ?? _shop()]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shopsRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: theme ?? AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: SubscriptionScreen(shopId: 's1', today: today),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return repo;
  }

  // Drags the ListView until [finder] is actually hit-testable.
  // (scrollUntilVisible stops as soon as the widget is built in the
  // ListView cache, which can still be off-screen for tapping.)
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 30; i++) {
      if (finder.hitTestable().evaluate().isNotEmpty) return;
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 100));
    }
    fail('Could not scroll $finder into view');
  }

  Future<void> scrollToTop(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // MockShopsRepository.fetchShops delays 300ms; in fake-async
  // widget tests that future only completes if we pump past it.
  Future<Shop> fetchOne(
    WidgetTester tester,
    _RecordingShopsRepository repo,
  ) async {
    final future = repo.fetchShops();
    await tester.pump(const Duration(milliseconds: 400));
    return (await future).single;
  }

  testWidgets('shows blocked status, preview dates and history', (
    tester,
  ) async {
    await pumpSubscription(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Blocked'), findsOneWidget);
    expect(find.textContaining('Blocked since 9 Dec 2026'), findsOneWidget);

    await scrollTo(tester, find.text('Status preview'));
    expect(
      find.textContaining('Reminder banner from 30 Nov 2026'),
      findsOneWidget,
    );
    expect(find.textContaining('Due date 5 Dec 2026'), findsOneWidget);
    expect(
      find.textContaining('Grace period until 8 Dec 2026'),
      findsOneWidget,
    );
    expect(find.textContaining('Blocked from 9 Dec 2026'), findsOneWidget);

    await scrollTo(tester, find.text('Last 6 months'));
    expect(find.text('December 2026 (current)'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    await scrollTo(tester, find.text('July 2026'));
    expect(find.text('July 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saving a new due day sends only the due day', (tester) async {
    final repo = await pumpSubscription(tester);

    await scrollTo(tester, find.byKey(const ValueKey('subscription-due-10')));
    await tester.tap(find.byKey(const ValueKey('subscription-due-10')));
    await tester.pump();
    // Preview follows the unsaved selection.
    await scrollTo(tester, find.text('Status preview'));
    expect(find.textContaining('unsaved due day'), findsOneWidget);
    expect(find.textContaining('Due date 10 Dec 2026'), findsOneWidget);

    await scrollTo(
      tester,
      find.byKey(const ValueKey('subscription-save-due-day')),
    );
    await tester.tap(find.byKey(const ValueKey('subscription-save-due-day')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.subscriptionCalls, ['s1 dueDay:10 paidMonths:unchanged']);
    final saved = await fetchOne(tester, repo);
    expect(saved.subscriptionDueDay, 10);
    expect(saved.subscriptionPaidMonths, ['2026-11']);
    expect(find.text('Subscription due day saved: 10'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabling sends dueDay null and hides the preview', (
    tester,
  ) async {
    final repo = await pumpSubscription(tester);

    await tester.tap(find.byKey(const ValueKey('subscription-due-disabled')));
    await tester.pump();
    await scrollTo(
      tester,
      find.byKey(const ValueKey('subscription-save-due-day')),
    );
    await tester.tap(find.byKey(const ValueKey('subscription-save-due-day')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.subscriptionCalls, ['s1 dueDay:null paidMonths:unchanged']);
    expect((await fetchOne(tester, repo)).subscriptionDueDay, isNull);

    // Back to the top: chip now reads Not set, no preview card.
    await scrollToTop(tester);
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Status preview'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mark current month paid saves immediately, only paidMonths', (
    tester,
  ) async {
    final repo = await pumpSubscription(tester);

    await scrollTo(tester, find.text('Mark paid'));
    await tester.tap(find.text('Mark paid'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.subscriptionCalls, [
      's1 dueDay:unchanged paidMonths:[2026-11, 2026-12]',
    ]);
    // UI reflects the save: button flips, header no longer blocked.
    expect(find.text('Mark unpaid'), findsOneWidget);
    expect(find.text('December 2026 marked paid'), findsOneWidget);
    await scrollToTop(tester);
    expect(find.text('Paid'), findsWidgets);
    expect(find.text('Blocked'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('history toggle marks a previous month paid', (tester) async {
    final repo = await pumpSubscription(tester, shop: _shop(paid: const []));

    final novemberToggle = find.byKey(
      const ValueKey('subscription-toggle-2026-11'),
    );
    await scrollTo(tester, novemberToggle);
    await tester.tap(novemberToggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.subscriptionCalls, [
      's1 dueDay:unchanged paidMonths:[2026-11]',
    ]);
    expect(find.text('November 2026 marked paid'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('not-set shop shows setup prompt and no preview', (tester) async {
    await pumpSubscription(tester, shop: _shop(dueDay: null, paid: const []));
    expect(find.text('Not set'), findsOneWidget);
    expect(find.textContaining('not set up'), findsOneWidget);
    expect(find.text('Status preview'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (name, theme) in [
    ('light', AppTheme.lightTheme),
    ('dark', AppTheme.darkTheme),
  ]) {
    testWidgets('subscription screen fits 360px, $name, 1.5x text', (
      tester,
    ) async {
      await pumpSubscription(
        tester,
        shop: _shop(name: 'A Very Long Shop Name Rentals And Equipments'),
        theme: theme,
        textScale: 1.5,
      );
      expect(tester.takeException(), isNull);
      // Scroll through the whole screen checking for overflow.
      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Last 6 months'), findsOneWidget);
    });

    testWidgets('shop card + detail chip fit 360px, $name, 1.5x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      // Current month paid (real today), so the chips read Paid.
      final shop = _shop(paid: [monthKey(DateTime.now())]);
      final repo = _RecordingShopsRepository(seed: [shop]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [shopsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: ListView(
                children: [
                  ShopCard(
                    shop: shop,
                    onTap: () {},
                    onEdit: () {},
                    onToggleActive: () {},
                    onDelete: () {},
                  ),
                  ShopCard(
                    shop: _shop(id: 's2', dueDay: null, paid: const []),
                    onTap: () {},
                    onEdit: () {},
                    onToggleActive: () {},
                    onDelete: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      // Paid chip on the first card only; nothing for the not-set shop.
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Not set'), findsNothing);
      expect(find.text('Unpaid'), findsNothing);
    });
  }

  testWidgets('detail subscription card opens the subscription screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final shop = _shop(
      paid: [monthKey(DateTime(now.year, now.month - 1)), monthKey(now)],
    );
    final repo = _RecordingShopsRepository(seed: [shop]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shopsRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ShopDetailScreen(shopId: 's1'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await scrollTo(tester, find.text('Subscription'));
    expect(find.text('Due day 5 every month'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Subscription'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SubscriptionScreen), findsOneWidget);
    expect(find.text('Due day'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
