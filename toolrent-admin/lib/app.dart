import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/auth/presentation/screens/access_denied_screen.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/dashboard/presentation/screens/main_shell.dart';
import 'shared/providers/theme_provider.dart';

/// Root application widget with theme and the auth route guard.
class ToolRentAdminApp extends ConsumerWidget {
  const ToolRentAdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeNotifierProvider);

    return MaterialApp(
      title: 'ToolRent Pro Admin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const AuthGate(),
    );
  }
}

/// Route guard: signed out -> login; signed in but profile missing /
/// inactive / not super admin -> access denied; active super admin ->
/// the admin shell.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    return authState.when(
      loading: () => const _SplashScreen(),
      error: (error, _) => AccessDeniedScreen(
        reason: 'Could not check your sign-in session: $error',
      ),
      data: (user) {
        if (user == null) return const LoginScreen();

        final profileState = ref.watch(currentProfileProvider);
        return profileState.when(
          loading: () => const _SplashScreen(),
          error: (error, _) => AccessDeniedScreen(
            reason:
                'Could not load your profile. If Firestore rules '
                'were just deployed, wait a minute and sign in again. '
                '($error)',
          ),
          data: (profile) {
            if (profile == null) {
              return const AccessDeniedScreen(
                reason:
                    'This account has no admin profile yet. Create '
                    'the users document for this account in the '
                    'Firestore console (see FIREBASE_SETUP.md), then '
                    'sign in again.',
              );
            }
            if (!profile.active) {
              return const AccessDeniedScreen(
                reason: 'This account has been deactivated.',
              );
            }
            if (!profile.isSuperAdmin) {
              return const AccessDeniedScreen(
                reason:
                    'This app is for platform super admins only. '
                    'Shop accounts sign in to the Shop app.',
              );
            }
            return const MainShell();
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
