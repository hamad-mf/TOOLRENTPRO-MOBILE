import 'app_user.dart';
import 'shop.dart';

/// Pure auth-gate decisions, unit-tested without Firebase.
/// Each returns a denial reason, or null when access is allowed.

/// Checks that only need the user profile.
String? profileDenialReason(AppUser? profile) {
  if (profile == null) {
    return 'This account has no shop profile yet. Ask your shop '
        'owner or the platform owner to create your account, then '
        'sign in again.';
  }
  if (!profile.active) {
    return 'This account has been deactivated. Contact your shop owner.';
  }
  final role = profile.role;
  if (role == null) {
    return 'This account has an unknown role '
        '("${profile.roleValue}"). Contact support.';
  }
  if (role == UserRole.superAdmin) {
    return 'This is a super admin account. Please use the '
        'ToolRent Admin app instead.';
  }
  if (profile.shopId == null || profile.shopId!.isEmpty) {
    return 'This account is not assigned to any shop yet. '
        'Contact your shop owner.';
  }
  return null;
}

/// Checks that need the shop document. Note: Firestore rules only
/// let shop members read their shop while it is active, so a
/// suspended shop usually arrives here as a load error / null —
/// [shopUnavailableReason] covers that case.
String? shopDenialReason(Shop? shop, {required String supportEmail}) {
  if (shop == null) return shopUnavailableReason(supportEmail);
  if (!shop.active) {
    return 'Your shop has been suspended. '
        'Contact support: $supportEmail';
  }
  return null;
}

String shopUnavailableReason(String supportEmail) =>
    'Your shop could not be loaded. It may have been suspended. '
    'Contact support: $supportEmail';

/// Bottom-navigation tabs for a role + feature set.
enum ShopTab { dashboard, tools, customers, rentals, more }

List<ShopTab> visibleTabs({
  required UserRole role,
  required List<ShopFeature> features,
}) {
  bool has(ShopFeature f) => features.contains(f);
  final floor = role == UserRole.floorStaff;
  return [
    ShopTab.dashboard,
    if (has(ShopFeature.toolsInventory)) ShopTab.tools,
    if (has(ShopFeature.customers) && !floor) ShopTab.customers,
    if (has(ShopFeature.rentals) && !floor) ShopTab.rentals,
    ShopTab.more,
  ];
}

/// Whether the More screen shows the Staff entry (Phase 2).
bool canManageStaff(UserRole role) => role == UserRole.shopAdmin;

/// Whether the More screen shows Reports (Phase 5).
bool canViewReports(UserRole role, List<ShopFeature> features) =>
    (role == UserRole.shopAdmin || role == UserRole.manager) &&
    features.contains(ShopFeature.reports);

/// Where the auth gate sends a signed-in user.
enum GateDestination {
  splash,
  denied,
  maintenance,
  paymentBlocked,
  forceUpdate,
  shell,
}

/// Maintenance + subscription-payment + force-update decision
/// for a signed-in user.
///
/// Precedence: denied > maintenance > paymentBlocked >
/// forceUpdate > shell. Profile/shop problems stay
/// access-denied (a deactivated or suspended account gets its
/// real reason, not a maintenance/payment screen or update
/// popup). Maintenance beats payment-blocked and force-update:
/// while the platform is down for maintenance the maintenance
/// screen (with support contact) is the right block, and
/// neither paying nor updating would help until it ends.
/// Payment-blocked beats force-update: a shop blocked for an
/// unpaid subscription gets the payment screen (also with
/// support contact) rather than an update popup over a shell
/// it cannot use; once the admin marks the month paid, the
/// live shop stream re-runs this gate and the update popup (if
/// still required) appears then. A valid, paid-up shop user on
/// an outdated install gets the non-closable update popup over
/// the shell. While the settings stream has not produced its
/// first value we wait on the splash instead of flashing the
/// home screen (maintenance might still win); a settings error
/// fails OPEN (settingsKnown true with maintenanceMode false
/// and no update required) so a Firestore hiccup can never lock
/// every shop out — note the payment block does not depend on
/// settings, so it still applies on a settings error. Same
/// fail-open for a malformed stored version or an unreadable
/// installed version (see version_logic.dart), and for a
/// missing/invalid subscription due day (see
/// subscription_logic.dart).
///
/// The check runs only after sign-in: Firestore rules let only
/// active users read `settings/platform`, so the login screen
/// itself is never blocked — the popup appears right after a
/// successful login, and live if the stored version is raised
/// while the user is inside the app.
GateDestination signedInGateDestination({
  required String? profileDenial,
  required String? shopDenial,
  required bool settingsKnown,
  required bool maintenanceMode,
  bool paymentBlocked = false,
  bool updateRequired = false,
  bool updateCheckPending = false,
}) {
  if (profileDenial != null || shopDenial != null) {
    return GateDestination.denied;
  }
  if (!settingsKnown) return GateDestination.splash;
  if (maintenanceMode) return GateDestination.maintenance;
  if (paymentBlocked) return GateDestination.paymentBlocked;
  // Stored version could block but the installed version is
  // still being read: brief splash instead of flashing home
  // and then popping the dialog over it.
  if (updateCheckPending) return GateDestination.splash;
  if (updateRequired) return GateDestination.forceUpdate;
  return GateDestination.shell;
}
