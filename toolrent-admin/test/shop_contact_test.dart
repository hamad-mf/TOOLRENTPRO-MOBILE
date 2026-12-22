import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/features/shops/domain/shop.dart';
import 'package:toolrent_admin/features/shops/domain/shop_contact.dart';

void main() {
  group('shop phone validation', () {
    test('mobile is required', () {
      expect(validateShopPhone(''), 'Mobile number is required');
      expect(validateShopPhone(null), 'Mobile number is required');
      expect(validateShopPhone('   '), 'Mobile number is required');
    });

    test('accepts Indian formats like customers', () {
      expect(validateShopPhone('98765 43210'), isNull);
      expect(validateShopPhone('+91 98765 43210'), isNull);
      expect(validateShopPhone('919876543210'), isNull);
      expect(validateShopPhone('09876543210'), isNull);
    });

    test('rejects invalid numbers', () {
      expect(validateShopPhone('12345'), isNotNull);
      expect(validateShopPhone('5876543210'), isNotNull); // starts 5
      expect(validateShopPhone('98765432101'), isNotNull);
    });

    test('normalizes and formats', () {
      expect(normalizeIndianPhone('+91 98765 43210'), '9876543210');
      expect(formatIndianPhone('9876543210'), '+91 98765 43210');
      expect(formatIndianPhone(''), '');
    });
  });

  group('shop email validation', () {
    test('optional, validated when present', () {
      expect(validateShopEmail(''), isNull);
      expect(validateShopEmail(null), isNull);
      expect(validateShopEmail('shop@example.com'), isNull);
      expect(validateShopEmail('not-an-email'), isNotNull);
      expect(validateShopEmail('a@b'), isNotNull);
    });
  });

  group('shop contact model', () {
    Shop shop({String phone = '', String email = ''}) => Shop(
      id: 's1',
      name: 'Test Shop',
      slug: 'test-shop',
      systemName: 'Test Shop',
      phone: phone,
      phoneNormalized: normalizeIndianPhone(phone) ?? '',
      email: email,
      maxUsers: 5,
      maxTools: 50,
      active: true,
      features: const [],
      currentUsersCount: 1,
      currentToolsCount: 0,
      createdAt: DateTime(2026, 12, 22),
      updatedAt: DateTime(2026, 12, 22),
    );

    test('toMap/fromMap round-trip contact fields', () {
      final original = shop(phone: '98765 43210', email: 'a@b.com');
      final restored = Shop.fromMap('s1', original.toMap());
      expect(restored.phone, '98765 43210');
      expect(restored.phoneNormalized, '9876543210');
      expect(restored.email, 'a@b.com');
      expect(restored.hasPhone, isTrue);
    });

    test('old shop docs without contact fields load as no mobile', () {
      final restored = Shop.fromMap('s1', {
        'name': 'Old Shop',
        'slug': 'old-shop',
        'systemName': 'Old Shop',
      });
      expect(restored.phone, '');
      expect(restored.email, '');
      expect(restored.hasPhone, isFalse);
    });

    test('copyWith keeps contact unless replaced', () {
      final original = shop(phone: '9876543210', email: 'a@b.com');
      expect(original.copyWith(active: false).phone, '9876543210');
      expect(original.copyWith(phone: '8123456789').phone, '8123456789');
    });
  });
}
