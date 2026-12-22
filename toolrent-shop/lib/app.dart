import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/domain/gate_logic.dart';
import 'features/auth/domain/session.dart';
import 'features/auth/domain/version_logic.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/auth/presentation/screens/access_denied_screen.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/auth/presentation/screens/maintenance_screen.dart';
import 'features/auth/presentation/screens/payment_due_screen.dart';
import 'features/auth/presentation/widgets/force_update_dialog.dart';
import 'features/dashboard/presentation/screens/main_shell.dart';
import 'shared/providers/theme_provider.dart';

class ToolRentShopApp extends ConsumerWidget {
  const ToolRentShopApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeNotifierProvider);
    return MaterialApp(
      title: 'ToolRent',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const AuthGate(),
    );
  }
}

/// Route guard: signed out -> login; signed in -> [SignedInGate].
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    return authState.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => const _SplashScreen(),
      error: (error, _) => AccessDeniedScreen(
        reason: 'Could not check your sign-in session: $error',
      ),
      data: (user) {
        if (user == null) return const LoginScreen();
        return const SignedInGate();
      },
    );
  }
}

/// Gate for a signed-in user: profile/shop problems -> access
/// denied with reason; maintenance mode ON -> full maintenance
/// screen (hard block, live via the settings stream, so it
/// appears/disappears without restart); subscription payment
/// past its grace window -> full payment-due screen (hard
/// block, live via the shop stream, so marking the month paid
/// in the Admin app returns the user home without restart, and
/// signing in while blocked lands on that screen); installed
/// version older than the Admin-set stored version ->
/// non-closable update popup over the shell (also live);
/// otherwise -> shell. Precedence (denied > maintenance >
/// paymentBlocked > forceUpdate > shell) and fail-open rules:
/// see signedInGateDestination.
class SignedInGate extends ConsumerStatefulWidget {
  const SignedInGate({super.key});

  @override
  ConsumerState<SignedInGate> createState() => _SignedInGateState();
}

class _SignedInGateState extends ConsumerState<SignedInGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-evaluate the subscription banner/block against the
    // (possibly new) day when the app comes back to the
    // foreground — e.g. backgrounded overnight into the
    // blocked day. Invalidating todayProvider rebuilds this
    // gate and the dashboard banner.
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(todayProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(platformSettingsProvider);
    // Fail open: a settings error must never lock shops out.
    final settings = settingsState.value ?? PlatformSettings.defaults;
    final settingsKnown = settingsState.hasValue || settingsState.hasError;

    // Force-update check. Only a valid stored version can
    // block; while the installed version is still being read
    // we hold the splash instead of flashing home first.
    // A read error resolves to '' and fails open.
    final installedState = ref.watch(installedAppVersionProvider);
    final installedVersion = installedState.value ?? '';
    final storedVersion = settings.shopAppVersion.trim();
    final updateCheckPending =
        settingsKnown &&
        isValidAppVersion(storedVersion) &&
        installedState.isLoading;
    final updateRequired = isUpdateRequired(
      installedVersion: installedVersion,
      storedVersion: storedVersion,
    );

    final today = ref.watch(todayProvider);
    final profileState = ref.watch(currentProfileProvider);
    return profileState.when(
      // A profile/shop stream refresh must not replace the
      // shell (and any pushed screen) with the splash.
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => const _SplashScreen(),
      error: (error, _) =>
          AccessDeniedScreen(reason: 'Could not load your profile. ($error)'),
      data: (profile) {
        final denial = profileDenialReason(profile);
        if (denial != null) return AccessDeniedScreen(reason: denial);

        final shopState = ref.watch(currentShopProvider);
        return shopState.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          loading: () => const _SplashScreen(),
          // Rules hide a suspended shop from its members, so a
          // load error here usually means suspension.
          error: (_, _) => AccessDeniedScreen(
            reason: shopUnavailableReason(settings.supportEmail),
          ),
          data: (shop) {
            final subscription = subscriptionStatusFor(shop, today);
            final destination = signedInGateDestination(
              profileDenial: null,
              shopDenial: shopDenialReason(
                shop,
                supportEmail: settings.supportEmail,
              ),
              settingsKnown: settingsKnown,
              maintenanceMode: settings.maintenanceMode,
              paymentBlocked: subscription.isBlocked,
              updateRequired: updateRequired,
              updateCheckPending: updateCheckPending,
            );
            switch (destination) {
              case GateDestination.denied:
                return AccessDeniedScreen(
                  reason: shopDenialReason(
                    shop,
                    supportEmail: settings.supportEmail,
                  )!,
                );
              case GateDestination.splash:
                return const _SplashScreen();
              case GateDestination.maintenance:
                return const MaintenanceScreen();
              case GateDestination.paymentBlocked:
                return PaymentDueScreen(
                  status: subscription,
                  email: profile!.email,
                );
              case GateDestination.forceUpdate:
              case GateDestination.shell:
                // Shell stays mounted under the update popup so
                // raising/lowering the stored version live pops
                // or dismisses it without losing navigation.
                return ForceUpdateOverlay(
                  updateRequired: destination == GateDestination.forceUpdate,
                  info: ForceUpdateInfo(
                    currentVersion: installedVersion,
                    newVersion: storedVersion,
                    updateUrl: settings.shopAppUpdateUrl,
                  ),
                  child: MainShell(
                    session: ShopSession(
                      user: profile!,
                      shop: shop!,
                      settings: settings,
                    ),
                  ),
                );
            }
          },
        );
      },
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
