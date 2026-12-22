import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/core/utils/currency.dart';
import 'package:toolrent_shop/features/auth/data/auth_repository.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/gate_logic.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';

AppUser user({
  String role = 'shop-admin',
  String? shopId = 'shop1',
  bool active = true,
}) => AppUser(
  id: 'u1',
  displayName: 'Test Owner',
  email: 'owner@shop.com',
  roleValue: role,
  shopId: shopId,
  active: active,
);

Shop shop({bool active = true, List<ShopFeature> features = const []}) => Shop(
  id: 'shop1',
  name: 'Test Shop',
  slug: 'test-shop',
  systemName: '',
  maxUsers: 5,
  maxTools: 50,
  active: active,
  features: features,
  currentUsersCount: 1,
  currentToolsCount: 0,
);

void main() {
  group('profileDenialReason', () {
    test('admits active shop roles', () {
      for (final role in [
        'shop-admin',
        'manager',
        'counter-staff',
        'floor-staff',
      ]) {
        expect(profileDenialReason(user(role: role)), isNull, reason: role);
      }
    });
    test('denies missing profile', () {
      expect(profileDenialReason(null), contains('no shop profile'));
    });
    test('denies inactive', () {
      expect(profileDenialReason(user(active: false)), contains('deactivated'));
    });
    test('denies super admin with admin-app hint', () {
      expect(
        profileDenialReason(user(role: 'super-admin', shopId: null)),
        contains('Admin app'),
      );
    });
    test('denies unknown role', () {
      expect(profileDenialReason(user(role: 'boss')), contains('unknown role'));
    });
    test('denies unassigned', () {
      expect(profileDenialReason(user(shopId: null)), contains('not assigned'));
      expect(profileDenialReason(user(shopId: '')), contains('not assigned'));
    });
  });

  group('shopDenialReason', () {
    test('admits active shop', () {
      expect(shopDenialReason(shop(), supportEmail: 's@x.com'), isNull);
    });
    test('denies suspended with support email', () {
      final reason = shopDenialReason(
        shop(active: false),
        supportEmail: 'help@toolrent.com',
      );
      expect(reason, contains('suspended'));
      expect(reason, contains('help@toolrent.com'));
    });
    test('denies missing shop', () {
      expect(
        shopDenialReason(null, supportEmail: 's@x.com'),
        contains('suspended'),
      );
    });
  });

  group('visibleTabs', () {
    const all = ShopFeature.values;
    test('owner with all features sees all tabs', () {
      expect(
        visibleTabs(role: UserRole.shopAdmin, features: all),
        ShopTab.values,
      );
    });
    test('floor staff never sees customers/rentals', () {
      final tabs = visibleTabs(role: UserRole.floorStaff, features: all);
      expect(tabs, [ShopTab.dashboard, ShopTab.tools, ShopTab.more]);
    });
    test('feature switches hide tabs', () {
      final tabs = visibleTabs(
        role: UserRole.manager,
        features: const [ShopFeature.customers],
      );
      expect(tabs, [ShopTab.dashboard, ShopTab.customers, ShopTab.more]);
    });
    test('no features still has dashboard + more', () {
      expect(visibleTabs(role: UserRole.counterStaff, features: const []), [
        ShopTab.dashboard,
        ShopTab.more,
      ]);
    });
  });

  group('more-screen permissions', () {
    test('only owner manages staff', () {
      expect(canManageStaff(UserRole.shopAdmin), isTrue);
      expect(canManageStaff(UserRole.manager), isFalse);
      expect(canManageStaff(UserRole.floorStaff), isFalse);
    });
    test('reports need role + feature', () {
      expect(
        canViewReports(UserRole.manager, const [ShopFeature.reports]),
        isTrue,
      );
      expect(canViewReports(UserRole.manager, const []), isFalse);
      expect(
        canViewReports(UserRole.counterStaff, const [ShopFeature.reports]),
        isFalse,
      );
    });
  });

  group('formatRupees', () {
    test('indian grouping', () {
      expect(formatRupees(0), '₹0');
      expect(formatRupees(500), '₹500');
      expect(formatRupees(1500), '₹1,500');
      expect(formatRupees(100000), '₹1,00,000');
      expect(formatRupees(12345678), '₹1,23,45,678');
    });
    test('paise and negative', () {
      expect(formatRupees(99.5), '₹99.50');
      expect(formatRupees(-250), '-₹250');
    });
  });

  group('mapAuthErrorCode', () {
    test('known codes', () {
      expect(mapAuthErrorCode('invalid-credential'), contains('Incorrect'));
      expect(mapAuthErrorCode('network-request-failed'), contains('Network'));
      expect(mapAuthErrorCode('user-disabled'), contains('disabled'));
    });
  });

  group('feature labels round-trip with admin app', () {
    test('labels match Firestore values', () {
      expect(ShopFeature.toolsInventory.label, 'Tools Inventory');
      expect(ShopFeature.rentals.label, 'Rentals & Returns');
      expect(ShopFeature.fromLabel('QR Codes'), ShopFeature.qrCodes);
      expect(ShopFeature.fromLabel('nope'), isNull);
    });
  });
}
