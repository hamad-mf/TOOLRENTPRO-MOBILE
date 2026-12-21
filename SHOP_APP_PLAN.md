# ToolRent Pro Shop App - Detailed Development Plan

## App Overview

**App Name:** ToolRent Pro Shop  
**Package ID:** com.toolrent.shop  
**Target Users:** Shop Owners, Managers, Counter Staff, Floor Staff  
**Primary Purpose:** Daily shop operations - manage inventory, customers, and rentals

---

## Table of Contents
1. [Architecture Setup](#1-architecture-setup)
2. [UI Component Library](#2-ui-component-library)
3. [Authentication & Role System](#3-authentication--role-system)
4. [Dashboard (All Roles)](#4-dashboard-all-roles)
5. [Staff Management (Owner Only)](#5-staff-management-owner-only)
6. [Category Management](#6-category-management)
7. [Tools Inventory](#7-tools-inventory)
8. [Customer Management](#8-customer-management)
9. [Rental Operations](#9-rental-operations)
10. [Reports & Analytics](#10-reports--analytics)
11. [My Shop Settings](#11-my-shop-settings)
12. [Testing & Polish](#12-testing--polish)

---

## 1. Architecture Setup

### Week 9: Project Foundation

#### 1.1 Flutter Project Creation

**Commands:**
```bash
cd e:\WORKS\POWER-TOOLS-RENTER-MOBILE
flutter create --org com.toolrent --project-name toolrent_shop toolrent-shop
cd toolrent-shop
```

**Copy shared architecture from Super Admin app:**
- Firebase configuration (use same project, different app registration)
- Theme system (identical color schemes)
- Reusable widgets (buttons, cards, loaders)
- Core utilities (validators, formatters, extensions)

**pubspec.yaml** (same as Admin app, plus):
```yaml
dependencies:
  # Additional packages for Shop app
  qr_flutter: ^4.1.0           # QR code generation
  mobile_scanner: ^3.5.5       # QR scanning (future)
  pdf: ^3.10.7                 # PDF invoice generation
  printing: ^5.11.1            # Print/share PDFs
  image: ^4.1.3                # Image compression
```

#### 1.2 Firebase App Registration

**Register Shop app in same Firebase project:**
- Android package: `com.toolrent.shop`
- iOS bundle: `com.toolrent.shop`
- Download `google-services.json` / `GoogleService-Info.plist`
- Configure separate OAuth redirect for password reset

**Update Security Rules:**
```javascript
// Firestore Rules
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    
    // Helper functions
    function isAuthenticated() {
      return request.auth != null;
    }
    
    function getUserData() {
      return get(/databases/$(database)/documents/users/$(request.auth.uid)).data;
    }
    
    function isActive() {
      return getUserData().active == true;
    }
    
    function isSuperAdmin() {
      return isAuthenticated() && getUserData().role == 'super-admin';
    }
    
    function belongsToShop(shopId) {
      return isAuthenticated() && getUserData().shopId == shopId;
    }
    
    function hasRole(roles) {
      return isAuthenticated() && getUserData().role in roles;
    }
    
    function shopIsActive(shopId) {
      return get(/databases/$(database)/documents/shops/$(shopId)).data.active == true;
    }
    
    // User profiles - read own only
    match /users/{userId} {
      allow read: if isAuthenticated() && request.auth.uid == userId;
      allow write: if false; // Only through Cloud Functions
    }
    
    // Shops - no direct access
    match /shops/{shopId} {
      allow read: if isSuperAdmin() || belongsToShop(shopId);
      allow write: if false; // Only through Cloud Functions
      
      // Shop subcollections
      match /tools/{toolId} {
        allow read: if belongsToShop(shopId) && isActive() && shopIsActive(shopId);
        allow write: if false; // Only through Cloud Functions
      }
      
      match /customers/{customerId} {
        allow read: if belongsToShop(shopId) && isActive() && shopIsActive(shopId);
        allow write: if false;
      }
      
      match /rentals/{rentalId} {
        allow read: if belongsToShop(shopId) && isActive() && shopIsActive(shopId);
        allow write: if false;
      }
      
      match /categories/{categoryId} {
        allow read: if belongsToShop(shopId) && isActive() && shopIsActive(shopId);
        allow write: if false;
      }
      
      match /stats/{doc} {
        allow read: if belongsToShop(shopId) && isActive() && shopIsActive(shopId);
        allow write: if false;
      }
    }
    
    // Platform stats - super admin only
    match /platformStats/{document=**} {
      allow read: if isSuperAdmin();
      allow write: if false;
    }
    
    // Global settings - read public subset
    match /settings/global {
      allow read: if true; // Public configuration
      allow write: if false;
    }
    
    // Default deny
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

#### 1.3 Data Models

**File: `lib/features/shops/data/models/shop_model.dart`**
```dart
import 'package:cloud_firestore/cloud_firestore.dart';

class ShopModel {
  final String id;
  final String name;
  final String slug;
  final String systemName;
  final String plan;
  final int maxUsers;
  final int maxTools;
  final bool active;
  final List<String>? features; // null = all enabled
  final ShopBranding branding;
  final int currentUsersCount;
  final int currentToolsCount;
  final DateTime createdAt;
  final DateTime updatedAt;
  
  const ShopModel({
    required this.id,
    required this.name,
    required this.slug,
    required this.systemName,
    required this.plan,
    required this.maxUsers,
    required this.maxTools,
    required this.active,
    this.features,
    required this.branding,
    required this.currentUsersCount,
    required this.currentToolsCount,
    required this.createdAt,
    required this.updatedAt,
  });
  
  // Feature checks
  bool hasFeature(String feature) {
    if (features == null) return true; // null = all enabled
    return features!.contains(feature);
  }
  
  bool get hasCategories => hasFeature('categories');
  bool get hasTools => hasFeature('tools');
  bool get hasCustomers => hasFeature('customers');
  bool get hasRentals => hasFeature('rentals');
  bool get hasReports => hasFeature('reports');
  bool get hasInvoicing => hasFeature('invoicing');
  bool get hasQrCodes => hasFeature('qrcode');
  
  factory ShopModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ShopModel(
      id: doc.id,
      name: data['name'] as String,
      slug: data['slug'] as String,
      systemName: data['systemName'] as String? ?? data['name'] as String,
      plan: data['plan'] as String,
      maxUsers: data['maxUsers'] as int,
      maxTools: data['maxTools'] as int,
      active: data['active'] as bool? ?? true,
      features: (data['features'] as List<dynamic>?)?.cast<String>(),
      branding: ShopBranding.fromMap(data['branding'] as Map<String, dynamic>? ?? {}),
      currentUsersCount: data['currentUsersCount'] as int? ?? 0,
      currentToolsCount: data['currentToolsCount'] as int? ?? 0,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }
}

class ShopBranding {
  final String primaryColor;
  final String secondaryColor;
  final String? logoUrl;
  final String? faviconUrl;
  
  const ShopBranding({
    this.primaryColor = '#0D6EFD',
    this.secondaryColor = '#6C757D',
    this.logoUrl,
    this.faviconUrl,
  });
  
  factory ShopBranding.fromMap(Map<String, dynamic> map) {
    return ShopBranding(
      primaryColor: map['primaryColor'] as String? ?? '#0D6EFD',
      secondaryColor: map['secondaryColor'] as String? ?? '#6C757D',
      logoUrl: map['logoUrl'] as String?,
      faviconUrl: map['faviconUrl'] as String?,
    );
  }
}
```

**Additional Models to Create:**
- `tool_model.dart` - Tool inventory items
- `customer_model.dart` - Customer profiles
- `rental_model.dart` - Rental transactions
- `category_model.dart` - Inventory categories
- `staff_member_model.dart` - Shop staff
- `invoice_model.dart` - Invoice data
- `report_model.dart` - Analytics data

---

## 2. UI Component Library

### Week 9: Shop-Specific Components

**Copy all shared components from Super Admin app, plus add:**

#### 2.1 Role-Based Navigation

**File: `lib/shared/widgets/navigation/role_based_bottom_nav.dart`**
```dart
import 'package:flutter/material.dart';

class RoleBasedBottomNav extends StatelessWidget {
  final String userRole;
  final int currentIndex;
  final Function(int) onTap;
  final bool hasToolsModule;
  final bool hasRentalsModule;
  final bool hasCustomersModule;
  final bool hasReportsModule;
  
  const RoleBasedBottomNav({
    Key? key,
    required this.userRole,
    required this.currentIndex,
    required this.onTap,
    required this.hasToolsModule,
    required this.hasRentalsModule,
    required this.hasCustomersModule,
    required this.hasReportsModule,
  }) : super(key: key);
  
  List<BottomNavigationBarItem> _getItemsForRole() {
    switch (userRole) {
      case 'shop-admin': // Owner
        return [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          if (hasToolsModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.build_outlined),
              activeIcon: Icon(Icons.build),
              label: 'Tools',
            ),
          if (hasRentalsModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.assignment_outlined),
              activeIcon: Icon(Icons.assignment),
              label: 'Rentals',
            ),
          if (hasCustomersModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.people_outlined),
              activeIcon: Icon(Icons.people),
              label: 'Customers',
            ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.more_horiz),
            activeIcon: Icon(Icons.menu),
            label: 'More',
          ),
        ];
        
      case 'manager':
        return [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          if (hasToolsModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.build_outlined),
              activeIcon: Icon(Icons.build),
              label: 'Tools',
            ),
          if (hasRentalsModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.assignment_outlined),
              activeIcon: Icon(Icons.assignment),
              label: 'Rentals',
            ),
          if (hasCustomersModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.people_outlined),
              activeIcon: Icon(Icons.people),
              label: 'Customers',
            ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.more_horiz),
            activeIcon: Icon(Icons.menu),
            label: 'More',
          ),
        ];
        
      case 'counter-staff':
        return [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          if (hasToolsModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.build_outlined),
              activeIcon: Icon(Icons.build),
              label: 'Tools',
            ),
          if (hasRentalsModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.assignment_outlined),
              activeIcon: Icon(Icons.assignment),
              label: 'Rentals',
            ),
          if (hasCustomersModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.people_outlined),
              activeIcon: Icon(Icons.people),
              label: 'Customers',
            ),
        ];
        
      case 'floor-staff':
        return [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          if (hasToolsModule)
            const BottomNavigationBarItem(
              icon: Icon(Icons.inventory_2_outlined),
              activeIcon: Icon(Icons.inventory_2),
              label: 'Equipment',
            ),
        ];
        
      default:
        return [];
    }
  }
  
  @override
  Widget build(BuildContext context) {
    final items = _getItemsForRole();
    
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    
    return BottomNavigationBar(
      currentIndex: currentIndex.clamp(0, items.length - 1),
      onTap: onTap,
      items: items,
      type: BottomNavigationBarType.fixed,
    );
  }
}
```

#### 2.2 Status Badges

**File: `lib/shared/widgets/badges/status_badge.dart`**
```dart
import 'package:flutter/material.dart';

enum StatusType {
  available,    // Green
  reserved,     // Blue
  rented,       // Amber
  maintenance,  // Gray
  pending,      // Blue
  active,       // Primary
  overdue,      // Red
  returned,     // Green
  inactive,     // Gray
}

class StatusBadge extends StatelessWidget {
  final StatusType status;
  final String? customLabel;
  final bool compact;
  
  const StatusBadge({
    Key? key,
    required this.status,
    this.customLabel,
    this.compact = false,
  }) : super(key: key);
  
  String get _label {
    if (customLabel != null) return customLabel!;
    
    switch (status) {
      case StatusType.available:
        return 'Available';
      case StatusType.reserved:
        return 'Reserved';
      case StatusType.rented:
        return 'Rented Out';
      case StatusType.maintenance:
        return 'Maintenance';
      case StatusType.pending:
        return 'Booked';
      case StatusType.active:
        return 'In Use';
      case StatusType.overdue:
        return 'Overdue';
      case StatusType.returned:
        return 'Returned';
      case StatusType.inactive:
        return 'Inactive';
    }
  }
  
  Color get _backgroundColor {
    switch (status) {
      case StatusType.available:
      case StatusType.returned:
        return Colors.green.withOpacity(0.1);
      case StatusType.reserved:
      case StatusType.pending:
        return Colors.blue.withOpacity(0.1);
      case StatusType.rented:
      case StatusType.active:
        return Colors.amber.withOpacity(0.1);
      case StatusType.overdue:
        return Colors.red.withOpacity(0.1);
      case StatusType.maintenance:
      case StatusType.inactive:
        return Colors.grey.withOpacity(0.1);
    }
  }
  
  Color get _textColor {
    switch (status) {
      case StatusType.available:
      case StatusType.returned:
        return Colors.green[700]!;
      case StatusType.reserved:
      case StatusType.pending:
        return Colors.blue[700]!;
      case StatusType.rented:
      case StatusType.active:
        return Colors.amber[700]!;
      case StatusType.overdue:
        return Colors.red[700]!;
      case StatusType.maintenance:
      case StatusType.inactive:
        return Colors.grey[700]!;
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: _backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _label,
        style: TextStyle(
          color: _textColor,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
```

#### 2.3 Money Display

**File: `lib/shared/widgets/text/money_text.dart`**
```dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class MoneyText extends StatelessWidget {
  final int amountInCents;
  final TextStyle? style;
  final bool showCurrency;
  final bool emphasize;
  
  const MoneyText({
    Key? key,
    required this.amountInCents,
    this.style,
    this.showCurrency = true,
    this.emphasize = false,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    final formatter = NumberFormat.currency(
      symbol: showCurrency ? '\$' : '',
      decimalDigits: 2,
    );
    
    final amount = amountInCents / 100.0;
    final formattedAmount = formatter.format(amount);
    
    final theme = Theme.of(context);
    final defaultStyle = emphasize
        ? theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)
        : theme.textTheme.bodyLarge;
    
    return Text(
      formattedAmount,
      style: style ?? defaultStyle,
    );
  }
}
```

---

## 3. Authentication & Role System

### Week 9: Auth Flow with Role Validation

**Same authentication screens as Admin app, but with:**

#### 3.1 Session Validation for Shop Users

**File: `lib/features/auth/presentation/providers/auth_provider.dart`**
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

final authStateProvider = StreamProvider<User?>((ref) {
  return FirebaseAuth.instance.authStateChanges();
});

final currentUserSessionProvider = FutureProvider<UserSession?>((ref) async {
  final authState = ref.watch(authStateProvider);
  
  return authState.when(
    data: (user) async {
      if (user == null) return null;
      
      try {
        // Call Cloud Function to validate session
        final callable = FirebaseFunctions.instance.httpsCallable('validateSession');
        final result = await callable.call();
        
        final data = result.data as Map<String, dynamic>;
        
        return UserSession(
          uid: data['uid'] as String,
          email: data['email'] as String,
          displayName: data['displayName'] as String,
          role: data['role'] as String,
          shopId: data['shopId'] as String?,
          active: data['active'] as bool,
        );
      } catch (e) {
        // If validation fails, sign out
        await FirebaseAuth.instance.signOut();
        return null;
      }
    },
    loading: () => null,
    error: (_, __) => null,
  );
});

final currentShopProvider = FutureProvider<ShopModel?>((ref) async {
  final session = await ref.watch(currentUserSessionProvider.future);
  if (session == null || session.shopId == null) return null;
  
  // Fetch shop details
  final shopDoc = await FirebaseFirestore.instance
      .collection('shops')
      .doc(session.shopId)
      .get();
  
  if (!shopDoc.exists) return null;
  
  return ShopModel.fromFirestore(shopDoc);
});

class UserSession {
  final String uid;
  final String email;
  final String displayName;
  final String role;
  final String? shopId;
  final bool active;
  
  const UserSession({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    this.shopId,
    required this.active,
  });
  
  bool get isSuperAdmin => role == 'super-admin';
  bool get isOwner => role == 'shop-admin';
  bool get isManager => role == 'manager';
  bool get isCounterStaff => role == 'counter-staff';
  bool get isFloorStaff => role == 'floor-staff';
  
  bool get canManageStaff => isOwner;
  bool get canManageCategories => isOwner || isManager;
  bool get canEditTools => isOwner || isManager;
  bool get canUpdateCondition => isOwner || isManager || isFloorStaff;
  bool get canManageCustomers => isOwner || isManager || isCounterStaff;
  bool get canProcessRentals => isOwner || isManager || isCounterStaff;
  bool get canApproveDiscounts => isOwner || isManager;
  bool get canViewReports => isOwner || isManager;
}
```

#### 3.2 Wrong App Screen

**File: `lib/features/auth/presentation/screens/wrong_app_screen.dart`**
```dart
import 'package:flutter/material.dart';

class WrongAppScreen extends StatelessWidget {
  final String userRole;
  
  const WrongAppScreen({
    Key? key,
    required this.userRole,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSuperAdmin = userRole == 'super-admin';
    
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 80,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 24),
                Text(
                  'Wrong Application',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  isSuperAdmin
                      ? 'Super Admin accounts must use the ToolRent Pro Admin app.'
                      : 'This account is configured for shop operations. Please use the ToolRent Pro Shop app.',
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                ElevatedButton.icon(
                  onPressed: () async {
                    await FirebaseAuth.instance.signOut();
                    // Navigate to login
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign Out'),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () {
                    // Show help dialog with app store links
                  },
                  child: Text(
                    'Download ${isSuperAdmin ? 'Admin' : 'Shop'} App',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
```

---

## 4. Dashboard (All Roles)

### Week 10: Role-Based Dashboards

#### 4.1 Shop Dashboard Screen

**File: `lib/features/dashboard/presentation/screens/shop_dashboard_screen.dart`**

**UI Structure (varies by role):**

```
AppBar
  - Shop Logo (or icon)
  - Shop Name
  - Actions: [Theme Toggle, Account Menu]

Body (ScrollView) - Owner/Manager/Counter Staff
  ├─ Summary Cards (2x2 Grid)
  │   ├─ Total Tools
  │   ├─ Available Tools
  │   ├─ Rented Out Tools
  │   └─ Categories (or tap count)
  │
  ├─ Inventory Distribution Chart
  │   ├─ Doughnut Chart
  │   └─ Legend: Available/Reserved/Rented/Maintenance
  │
  └─ Recent Rentals Card (Latest 5)
      ├─ Title with "View All" link
      ├─ Rental List Items
      └─ Empty state or no-access message

Body (ScrollView) - Floor Staff
  ├─ Tools Summary (1x2 Grid)
  │   ├─ Total Tools
  │   └─ In Maintenance
  │
  └─ Quick Actions
      ├─ Scan Tool QR (if enabled)
      └─ View Equipment List

BottomNavigationBar (role-based)
```

**Dashboard Widgets:**

```dart
class DashboardMetricsGrid extends StatelessWidget {
  final DashboardData data;
  final bool hasToolsModule;
  final bool hasRentalsModule;
  final VoidCallback onToolsTap;
  final VoidCallback onAvailableTap;
  final VoidCallback onRentedTap;
  final VoidCallback onCategoriesTap;
  
  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: [
        MetricCard(
          title: 'Total Tools',
          value: data.totalTools.toString(),
          icon: Icons.build,
          iconColor: Colors.blue,
          onTap: hasToolsModule ? onToolsTap : null,
        ),
        MetricCard(
          title: 'Available',
          value: data.availableTools.toString(),
          icon: Icons.check_circle,
          iconColor: Colors.green,
          subtitle: 'Ready to rent',
          onTap: hasToolsModule ? onAvailableTap : null,
        ),
        MetricCard(
          title: 'Rented Out',
          value: data.rentedTools.toString(),
          icon: Icons.outbound,
          iconColor: Colors.amber,
          subtitle: 'Currently on hire',
          onTap: hasRentalsModule ? onRentedTap : null,
        ),
        MetricCard(
          title: 'Categories',
          value: data.categoriesCount.toString(),
          icon: Icons.category,
          iconColor: Colors.purple,
          subtitle: 'Inventory groups',
          onTap: data.canManageCategories ? onCategoriesTap : null,
        ),
      ],
    );
  }
}

class InventoryDistributionChart extends StatelessWidget {
  final Map<String, int> distribution;
  
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Inventory Status',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 200,
              child: PieChart(
                PieChartData(
                  sections: _buildSections(),
                  centerSpaceRadius: 50,
                  sectionsSpace: 2,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _LegendItem(
                  color: Colors.green,
                  label: 'Available',
                  count: distribution['available'] ?? 0,
                ),
                _LegendItem(
                  color: Colors.blue,
                  label: 'Reserved',
                  count: distribution['reserved'] ?? 0,
                ),
                _LegendItem(
                  color: Colors.amber,
                  label: 'Rented',
                  count: distribution['rented'] ?? 0,
                ),
                _LegendItem(
                  color: Colors.grey,
                  label: 'Maintenance',
                  count: distribution['maintenance'] ?? 0,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  List<PieChartSectionData> _buildSections() {
    // Convert distribution to chart sections
    // Handle empty state
  }
}

class RecentRentalsList extends StatelessWidget {
  final List<Rental> rentals;
  final bool hasAccess;
  final VoidCallback onViewAll;
  final Function(Rental) onRentalTap;
  
  @override
  Widget build(BuildContext context) {
    if (!hasAccess) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(
                Icons.shield_outlined,
                size: 48,
                color: Colors.grey,
              ),
              const SizedBox(height: 8),
              Text(
                'Rentals Module Required',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
      );
    }
    
    if (rentals.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(
                Icons.assignment_outlined,
                size: 48,
                color: Colors.grey,
              ),
              const SizedBox(height: 8),
              Text('No recent rentals'),
            ],
          ),
        ),
      );
    }
    
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Rentals',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  child: const Text('View All'),
                ),
              ],
            ),
          ),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rentals.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final rental = rentals[index];
              return ListTile(
                onTap: () => onRentalTap(rental),
                leading: CircleAvatar(
                  child: Icon(_getRentalIcon(rental.status)),
                ),
                title: Text(rental.toolName),
                subtitle: Text(rental.customerName),
                trailing: StatusBadge(
                  status: _mapRentalStatus(rental.status),
                  compact: true,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
```

---

## 5. Staff Management (Owner Only)

### Week 10: Staff CRUD

#### 5.1 Staff Directory Screen

**UI Structure:**
```
AppBar
  - Title: "Staff Directory"
  - Actions: [Add Staff Button]

Body
  └─ Staff List
      └─ Staff Card (each):
          ├─ Avatar (first letter, role color)
          ├─ Name
          ├─ Email
          ├─ Role Badge
          ├─ Status Badge (Active/Inactive)
          ├─ Joined date
          └─ Actions Menu:
              ├─ Edit
              └─ Delete (if eligible)

FloatingActionButton
  - Icon: Add
  - Label: "Add Staff Member"

EmptyState
  - Icon: People
  - Title: "No staff members"
  - Message: Explains the three staff roles
  - Button: "Add Staff Member"
```

#### 5.2 Add/Edit Staff Form

**Form Fields:**
```
Full Name *
  └─ TextField, max 255

Email Address *
  └─ TextField, email validation, unique check

Password * (create) / New Password (edit)
  └─ TextField, min 8 chars, with reveal button

Confirm Password *
  └─ TextField, must match

Staff Role *
  └─ SegmentedButton or Dropdown:
      - Manager
      - Counter Staff
      - Floor Staff

Status
  └─ SegmentedButton:
      - Active (default)
      - Inactive

---
Role Permissions Preview (read-only):
  Shows what this role can access
---

Bottom Actions:
  - Cancel
  - Save Changes / Add Staff Member
```

**Validation:**
- Email uniqueness (platform-wide)
- Password complexity
- Prevent creating users beyond shop limit
- Show capacity: "5 of 10 users" with warning near limit

---

## 6. Category Management

### Week 10-11: Categories

#### 6.1 Categories List

**UI Structure:**
```
AppBar
  - Title: "Categories"
  - Actions: [Add Category (if permitted)]

Body
  └─ Categories List
      └─ Category Card:
          ├─ Category Icon/Color
          ├─ Name
          ├─ Slug badge (gray, monospace)
          ├─ Tool count badge
          └─ Actions:
              ├─ Edit (Owner/Manager)
              └─ Delete (if 0 tools)

EmptyState (no categories)
  - Icon: Category
  - Title: "No categories yet"
  - Message: "Create categories to organize your tools"
  - Button: "Add Category" (if permitted)
  
EmptyState (no permission)
  - Icon: Lock
  - Message: "Category management requires Owner or Manager role"
```

#### 6.2 Add/Edit Category Form

**Simple form:**
```
Category Name *
  └─ TextField, max 255
  └─ Hint: "e.g., Power Drills, Ladders, Generators"

Auto-generated Slug (read-only preview)
  └─ Shows URL-friendly version

Bottom Actions:
  - Cancel
  - Save Category
```

**Delete Confirmation:**
```
Dialog:
  - Title: "Delete Category?"
  - Message: "Are you sure you want to delete '{name}'?"
  - If tools exist: "Cannot delete - 5 tools use this category"
  - Actions: Cancel / Delete (red, disabled if has tools)
```

---

## 7. Tools Inventory

### Week 11-12: Complete Tool Management

#### 7.1 Tools List Screen

**UI Structure:**
```
AppBar
  - Title: "Tools Inventory" or "Equipment List"
  - Actions: [Search, Add Tool (if permitted)]

Body
  ├─ Filter Tabs (horizontal scroll):
  │   ├─ All
  │   ├─ Available
  │   ├─ Reserved
  │   ├─ Rented
  │   └─ Maintenance
  │
  ├─ Search Bar (expandable)
  │   └─ Search by name, serial, brand, model, category
  │
  └─ Tools List
      └─ Tool Card:
          ├─ Tool Photo (or placeholder icon)
          ├─ Tool Name (bold)
          ├─ Serial Number or "N/A"
          ├─ Category Badge
          ├─ Brand + Model (gray text)
          ├─ Daily Rate ($XX.XX/day)
          ├─ Status Badge
          └─ Actions Menu (role-based):
              ├─ View Details (all)
              ├─ Edit (Owner/Manager)
              ├─ View QR Tag (if enabled, Owner/Manager)
              ├─ Update Condition (Owner/Manager/Floor)
              ├─ Toggle Maintenance (Owner/Manager/Floor, if free)
              └─ Delete (if eligible)

FloatingActionButton (Owner/Manager)
  - Icon: Add
  - Label: "Add Tool"

PullToRefresh
  - Refreshes the list
```

**Tool Card Widget:**
```dart
class ToolCard extends StatelessWidget {
  final Tool tool;
  final bool canEdit;
  final bool canUpdateCondition;
  final bool canViewQR;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onQR;
  final VoidCallback? onCondition;
  final VoidCallback? onMaintenance;
  final VoidCallback? onDelete;
  
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tool Image
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(8),
                  image: tool.imageUrl != null
                      ? DecorationImage(
                          image: NetworkImage(tool.imageUrl!),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: tool.imageUrl == null
                    ? Icon(Icons.build, size: 40, color: Colors.grey)
                    : null,
              ),
              const SizedBox(width: 16),
              
              // Tool Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'SN: ${tool.serialNumber ?? 'N/A'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.purple.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            tool.categoryName,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.purple[700],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        StatusBadge(
                          status: _mapToolStatus(tool.status),
                          compact: true,
                        ),
                      ],
                    ),
                    if (tool.brand != null || tool.model != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${tool.brand ?? ''} ${tool.model ?? ''}'.trim(),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    MoneyText(
                      amountInCents: tool.dailyRateCents,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'per day',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              
              // Actions Menu
              PopupMenuButton(
                icon: const Icon(Icons.more_vert),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'view',
                    child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('View Details'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  if (canEdit)
                    const PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        leading: Icon(Icons.edit),
                        title: Text('Edit Tool'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (canViewQR)
                    const PopupMenuItem(
                      value: 'qr',
                      child: ListTile(
                        leading: Icon(Icons.qr_code),
                        title: Text('View QR Tag'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (canUpdateCondition)
                    const PopupMenuItem(
                      value: 'condition',
                      child: ListTile(
                        leading: Icon(Icons.edit_note),
                        title: Text('Update Condition'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (canUpdateCondition && tool.canToggleMaintenance)
                    PopupMenuItem(
                      value: 'maintenance',
                      child: ListTile(
                        leading: Icon(
                          tool.status == 'Maintenance'
                              ? Icons.check_circle
                              : Icons.build_circle,
                        ),
                        title: Text(
                          tool.status == 'Maintenance'
                              ? 'Mark Available'
                              : 'Send to Maintenance',
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (canEdit && tool.canDelete)
                    const PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        leading: Icon(Icons.delete, color: Colors.red),
                        title: Text(
                          'Delete',
                          style: TextStyle(color: Colors.red),
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                ],
                onSelected: (value) {
                  switch (value) {
                    case 'view':
                      onTap();
                      break;
                    case 'edit':
                      onEdit?.call();
                      break;
                    case 'qr':
                      onQR?.call();
                      break;
                    case 'condition':
                      onCondition?.call();
                      break;
                    case 'maintenance':
                      onMaintenance?.call();
                      break;
                    case 'delete':
                      onDelete?.call();
                      break;
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

#### 7.2 Add/Edit Tool Form

**Multi-section form:**
```
AppBar
  - Title: "Add Tool" or "Edit Tool"
  - Actions: [Save]

Body (ScrollView)
  ├─ Tool Photo Section
  │   ├─ Current photo preview (edit only)
  │   ├─ Upload Photo button
  │   └─ Remove Photo (if exists)
  │
  ├─ Basic Information Section
  │   ├─ Tool Name * (TextField)
  │   ├─ Category * (Dropdown picker)
  │   │   └─ "+ Create Category" if permitted and none exist
  │   ├─ Brand (TextField, optional)
  │   ├─ Model Number (TextField, optional)
  │   └─ Serial Number (TextField, optional, preserves leading zeros)
  │
  ├─ Pricing Section
  │   └─ Daily Rental Rate * (Currency input, min 0.00)
  │       └─ Shows: "$XX.XX per day"
  │
  ├─ Status Section (edit only)
  │   └─ Status (read-only if Reserved/Rented, toggleable if free)
  │       ├─ Available (default on create)
  │       ├─ Maintenance
  │       ├─ Reserved (shown if booked, not selectable)
  │       └─ Rented (shown if on hire, not selectable)
  │
  ├─ Description Section
  │   └─ Description (Multi-line TextField, optional)
  │       └─ Hint: "Include accessories, features, usage notes"
  │
  └─ Condition Notes Section
      └─ Condition Notes (Multi-line, optional, max 2000 chars)
          └─ Hint: "Document wear, damage, or special conditions"

Bottom Actions:
  - Cancel
  - Save Tool / Update Tool
```

**Validation & Business Rules:**
- Check shop tool capacity before creation
- Cannot change status if Reserved or Rented
- Warn if changing rate (affects future rentals only)
- Image: max 2MB, compress if larger
- Cannot delete if has rental history (show message)

#### 7.3 Tool Detail Screen

**UI Structure:**
```
AppBar
  - Title: Tool name
  - Actions: [Edit (if permitted)]

Body (ScrollView)
  ├─ Hero Image Section
  │   └─ Full-width tool photo or placeholder
  │
  ├─ Identity Card
  │   ├─ Category Badge
  │   ├─ Tool Name (large, bold)
  │   ├─ Brand + Model
  │   ├─ Serial Number (monospace)
  │   └─ Status Badge (prominent)
  │
  ├─ Pricing Card
  │   ├─ Daily Rate (large, emphasized)
  │   └─ "per day" caption
  │
  ├─ Description Card (if exists)
  │   ├─ Title: "Description"
  │   └─ Description text
  │
  ├─ Condition Card
  │   ├─ Title: "Condition Notes"
  │   ├─ Latest notes or "No condition notes"
  │   ├─ Last updated: timestamp + user name
  │   └─ "Update Condition" button (if permitted)
  │
  └─ Actions Card (role-based)
      ├─ View QR Tag (Owner/Manager with QR enabled)
      ├─ Update Condition (Owner/Manager/Floor)
      ├─ Send to Maintenance / Mark Available (if free)
      └─ Delete Tool (if no history and permitted)

BottomActionBar (if actions available)
  - Primary action based on role and state
```

#### 7.4 Update Condition Sheet

**Bottom sheet:**
```
Title: "Update Condition"

Tool: [Tool name + serial]

Condition Notes
  └─ Multi-line TextField (pre-filled with current)
  └─ Character count: X / 2000

Status (if tool is free)
  └─ Radio buttons:
      - Keep as Available
      - Send to Maintenance

Bottom Actions:
  - Cancel
  - Save Changes (with loading)
```

**Stamping behavior:**
- Records current user + timestamp
- Shows in detail as "Last updated by [Name] on [Date at Time]"

#### 7.5 QR Tag Screen

**Full-screen QR display:**
```
AppBar
  - Title: "Tool Tag"
  - Actions: [Print]

Body (Center)
  ├─ Tool Name (above QR)
  ├─ QR Code (200x200)
  │   └─ Encodes: "ToolRentPro:ToolID:{id}"
  ├─ Brand + Serial (below QR)
  └─ Fallback: "N/A" if missing

BottomActionBar
  - Share
  - Print Tag
```

**Print behavior:**
- Opens native print dialog
- Shows print preview
- High contrast (black QR on white)
- A6 or label size optimized

---

## 8. Customer Management

### Week 12-13: Complete Customer CRUD

#### 8.1 Customers List

**UI Structure:**
```
AppBar
  - Title: "Customers"
  - Actions: [Search, Add Customer]

Body
  ├─ Search Bar
  │   └─ Search by name, phone, email
  │
  ├─ Filter Chips:
  │   ├─ All
  │   ├─ Active
  │   └─ Inactive
  │
  └─ Customer List
      └─ Customer Card:
          ├─ Avatar (first letter)
          ├─ Name
          ├─ Phone (with icon) or "No phone"
          ├─ Email (with icon) or "No email"
          ├─ ID Type badge (if present)
          ├─ Status Badge
          └─ Actions:
              ├─ View Profile
              ├─ Edit
              └─ Delete (if eligible)

EmptyState
  - Icon: People
  - Title: "No customers yet"
  - Message: "Register your first customer"
  - Button: "Register Customer"
```

#### 8.2 Customer Profile/Edit Screen

**Combined view/edit screen:**
```
AppBar
  - Title: Customer name or "New Customer"
  - Actions: [Save (edit mode), Edit (view mode)]

Body (ScrollView)
  ├─ Contact Information Section
  │   ├─ Full Name * (TextField)
  │   ├─ Email (TextField, email keyboard, optional)
  │   ├─ Phone (TextField, phone keyboard, optional)
  │   └─ Physical Address (Multi-line, optional)
  │
  ├─ Identification Section
  │   ├─ ID Type (Dropdown, optional)
  │   │   ├─ None
  │   │   ├─ Driver License
  │   │   ├─ National ID
  │   │   └─ Passport
  │   └─ ID Number (TextField, optional, masked in list)
  │
  ├─ Internal Notes Section
  │   └─ Notes (Multi-line, optional)
  │       └─ Hint: "Special requirements, preferences, history"
  │       └─ Warning: "Not shown on invoices"
  │
  ├─ Account Status Section
  │   └─ Status (SegmentedButton)
  │       ├─ Active (default)
  │       └─ Inactive (hides from new rentals)
  │
  └─ Rental History Card (view mode only)
      ├─ Title: "Recent Rentals (Last 10)"
      ├─ Rental List Items:
      │   ├─ Tool name
      │   ├─ Status badge
      │   ├─ Created date
      │   └─ Tap to view (if Rentals enabled)
      ├─ "No rental history" message
      └─ Access message if Rentals disabled

Bottom Actions:
  - Cancel / Back
  - Save / Register Customer
```

**Validation & Rules:**
- Name is required
- Email format validation (not unique)
- Phone format flexible (preserve prefix)
- Cannot delete if has rental history
- Inactive customers excluded from checkout pickers
- ID number masked in directory, full in profile

#### 8.3 Delete Confirmation

```
Dialog:
  - Title: "Delete Customer?"
  - Customer: [Name + phone/email]
  - If has rentals:
      "Cannot delete - customer has rental history.
       Deactivate instead to hide from new transactions."
  - If no rentals:
      "Permanently delete this customer profile?
       This action cannot be undone."
  - Actions:
      - Cancel
      - Deactivate (if has history)
      - Delete (red, if no history)
```

---

## 9. Rental Operations

### Week 13-14: Complete Rental Workflow

#### 9.1 Rentals List Screen

**UI Structure:**
```
AppBar
  - Title: "Rentals & Returns"
  - Actions: [Search, New Checkout]

Body
  ├─ Search Bar
  │   └─ Search by record #, tool, customer
  │
  ├─ Filter Chips:
  │   ├─ All
  │   ├─ Booked (Pending)
  │   ├─ In Use (Active)
  │   ├─ Overdue
  │   └─ Returned
  │
  └─ Rentals List
      └─ Rental Card:
          ├─ Record Number (#000042)
          ├─ Tool Name + Brand
          ├─ Customer Name + Phone
          ├─ Checkout Date (or "Pending")
          ├─ Due Date (highlighted if overdue)
          ├─ Status Badge (prominent if overdue)
          └─ Primary Action Button:
              - "Check Out" (Pending)
              - "Return Tool" (Active/Overdue)
              - "View Invoice" (Returned, if enabled)

FloatingActionButton
  - Icon: Add
  - Label: "New Checkout"

EmptyState
  - Icon: Assignment
  - Title: "No rentals"
  - Message: "Start a new checkout"
  - Button: "New Checkout"
```

**Rental Card Widget:**
```dart
class RentalCard extends StatelessWidget {
  final Rental rental;
  final bool canProcess;
  final bool canViewInvoice;
  final VoidCallback onTap;
  final VoidCallback? onAction; // Check out, Return, or View Invoice
  
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Rental #${rental.displayNumber}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  StatusBadge(
                    status: _mapStatus(rental.status, rental.isOverdue),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              
              // Tool Info
              Row(
                children: [
                  const Icon(Icons.build, size: 20, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rental.toolName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        if (rental.toolBrand != null)
                          Text(
                            rental.toolBrand!,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              
              // Customer Info
              Row(
                children: [
                  const Icon(Icons.person, size: 20, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(rental.customerName),
                        if (rental.customerPhone != null)
                          Text(
                            rental.customerPhone!,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              
              // Dates Row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Checkout',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
                        ),
                        Text(
                          rental.checkoutDate ?? 'Pending',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Due',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
                        ),
                        Text(
                          rental.dueDate ?? 'N/A',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: rental.isOverdue ? Colors.red : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              // Action Button
              if (onAction != null) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: onAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _getActionColor(rental.status),
                    ),
                    child: Text(_getActionLabel(rental.status, canViewInvoice)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
  
  String _getActionLabel(String status, bool canViewInvoice) {
    switch (status) {
      case 'Pending':
        return 'Check Out Booking';
      case 'Active':
      case 'Overdue':
        return 'Return Tool';
      case 'Returned':
        return canViewInvoice ? 'View Invoice' : 'Returned';
      default:
        return 'View Details';
    }
  }
}
```

#### 9.2 New Checkout/Booking Form

**Two-action form:**
```
AppBar
  - Title: "New Checkout"
  - Actions: [Close]

Body (ScrollView)
  ├─ Customer Selection
  │   ├─ Label: "Customer *"
  │   ├─ Selected Customer Card (or empty)
  │   │   ├─ Name
  │   │   ├─ Phone
  │   │   └─ Change button
  │   └─ "+ Register New Customer" (if permitted)
  │
  ├─ Tool Selection
  │   ├─ Label: "Tool *"
  │   ├─ Selected Tool Card (or empty)
  │   │   ├─ Photo
  │   │   ├─ Name + Serial
  │   │   ├─ Daily Rate (prominent)
  │   │   └─ Change button
  │   └─ Shows availability status
  │
  ├─ Return Due Date
  │   ├─ Label: "Return Due Date *"
  │   ├─ Date Picker (min: tomorrow)
  │   └─ Shows: "5 days from now"
  │
  ├─ Financial Details
  │   ├─ Security Deposit (Currency input, default $0.00)
  │   │   └─ Help: "Refundable, held separately"
  │   └─ Discount (Currency input, default $0.00)
  │       ├─ Enabled only for Owner/Manager
  │       └─ Disabled message for Counter Staff
  │
  ├─ Rental Notes
  │   └─ Multi-line TextField (optional)
  │       └─ Hint: "Condition, accessories, special terms"
  │
  └─ Staff Guidance Card
      ├─ Icon: Info
      └─ Checklist:
          - Verify customer identification
          - Explain safe operation
          - Inspect and document condition
          - Record included accessories

Bottom Actions (Two buttons, equal width):
  - Reserve Booking (Outlined)
      └─ Help: "Reserve without starting billing"
  - Process Checkout (Filled primary)
      └─ Help: "Issue tool now and start billing"
```

**Customer Picker Sheet:**
```
Bottom Sheet
  - Title: "Select Customer"
  - Search bar
  - Filter: Active only / All
  - Customer List (name + phone + email)
  - "+ Register New Customer" button
```

**Tool Picker Sheet:**
```
Bottom Sheet
  - Title: "Select Tool"
  - Search bar
  - Filter: Category dropdown
  - Available Tools List (photo + name + serial + rate)
  - Shows "Available Now" badge
  - Hides Reserved/Rented/Maintenance tools
  - "+ Add New Tool" button (if permitted)
```

**Validation:**
- Customer must be active
- Tool must be available (re-check at submit)
- Due date must be tomorrow or later
- Deposit/discount must be non-negative
- Discount requires Owner/Manager role

#### 9.3 Rental Detail Screen

**UI Structure:**
```
AppBar
  - Title: "Rental #000042"
  - Actions: [Share (if returned)]

Body (ScrollView)
  ├─ Status Header Card
  │   ├─ Large Status Badge
  │   ├─ Due Date (if applicable)
  │   └─ Overdue Warning (if applicable)
  │
  ├─ Customer Card
  │   ├─ Title: "Customer"
  │   ├─ Avatar + Name
  │   ├─ Phone (tappable)
  │   └─ Email (tappable)
  │
  ├─ Tool Card
  │   ├─ Title: "Tool"
  │   ├─ Photo
  │   ├─ Name
  │   ├─ Brand + Model
  │   └─ Serial Number
  │
  ├─ Dates Card
  │   ├─ Title: "Rental Period"
  │   ├─ Checkout: Date + Time (or "Pending")
  │   ├─ Due: Date + Time (or "N/A")
  │   └─ Returned: Date + Time (or "Pending")
  │
  ├─ Financial Card
  │   ├─ Title: "Charges"
  │   ├─ Daily Rate: $XX.XX
  │   ├─ Security Deposit: $XX.XX (if > 0)
  │   ├─ Discount: -$XX.XX (if > 0)
  │   ├─ Late Fee: +$XX.XX (if returned late)
  │   ├─ Divider
  │   └─ Total Amount: $XX.XX (emphasized)
  │       └─ Shows "Calculated on return" if not finalized
  │
  ├─ Notes Card (if present)
  │   ├─ Title: "Rental Notes"
  │   └─ Notes text
  │
  └─ Processing Info Card
      ├─ Title: "Processing Details"
      ├─ Created By: Staff name
      ├─ Created On: Date + Time
      └─ Record ID: #000042

Bottom Action Bar
  - Check Out Booking (if Pending)
  - Return Tool (if Active/Overdue)
  - Download Invoice (if Returned + invoicing enabled)
  - Back
```

#### 9.4 Check Out Booking Confirmation

**Dialog:**
```
Title: "Check Out Booking"

Tool: [Tool name]
Customer: [Customer name]
Due: [Original due date or adjusted]

If due date passed:
  Warning: "Due date has passed. 
           Will reset to end of tomorrow."

Message: "Issue this tool now and start the rental period?"

Actions:
  - Cancel
  - Confirm Checkout (primary)
```

#### 9.5 Return Tool Form

**Bottom Sheet:**
```
Title: "Return Tool"

Tool: [Tool name + serial]
Customer: [Customer name]

Rental Period Summary:
  - Checked Out: [Date + Time]
  - Due: [Date + Time]
  - Returning: [Now]
  - Billed Days: X days

Charge Calculation:
  - Base Charge: $XX.XX (X days × $Y.YY/day)
  - Late Fee: $XX.XX (if applicable, X late days × 50%)
  - Discount: -$XX.XX
  - Total Amount Due: $XX.XX (emphasized)

Deposit Held: $XX.XX (shown separately)

Warning Message:
  "This will finalize the rental and calculate the charge.
   The tool will return to Available status."

Bottom Actions:
  - Cancel
  - Confirm Return (primary, with loading)
```

**After return success:**
```
Success Dialog/Sheet:
  - Icon: Check circle (green)
  - Title: "Tool Returned"
  - Final Charge: $XX.XX (large)
  - Deposit Held: $XX.XX
  - Actions:
      - View Invoice (if enabled)
      - Done
```

#### 9.6 Invoice PDF Generation

**Trigger:** "View Invoice" or "Download Invoice" button (Returned rentals only)

**Invoice Layout (PDF):**
```
┌─────────────────────────────────────────┐
│ [Shop Logo]  SHOP NAME                  │
│              Rental Invoice / Receipt   │
├─────────────────────────────────────────┤
│ Customer:          Invoice #: 000042    │
│ [Name]             Date: Dec 21, 2026   │
│ [Phone]            Staff: [Name]        │
│ [Email]                                 │
├─────────────────────────────────────────┤
│ RENTAL DETAILS                          │
│                                         │
│ Tool: [Name]                           │
│ Brand: [Brand]  Model: [Model]         │
│ Serial: [SN]                           │
│                                         │
│ Checkout: Dec 15, 2026 10:30 AM       │
│ Returned: Dec 21, 2026  2:15 PM       │
│ Billed Days: 7                         │
├─────────────────────────────────────────┤
│ CHARGES                                │
│                                         │
│ Daily Rate ($25.00 × 7 days)   $175.00│
│ Late Fee (1 day late)          $ 12.50│
│ Discount Applied              -$ 10.00│
│                                         │
│ TOTAL AMOUNT DUE              $177.50 │
│                                         │
│ Security Deposit Held          $ 50.00│
├─────────────────────────────────────────┤
│ Thank you for your business!           │
│ Computer-generated, no signature req.  │
└─────────────────────────────────────────┘
```

**Mobile Implementation:**
- Generate PDF on device using `pdf` package
- Use shop branding (colors, logo)
- Preview before sharing
- Options: Share, Print, Save to Files

---

## 10. Reports & Analytics

### Week 14-15: Business Reports

**Accessible to:** Owner + Manager with Reports module

#### 10.1 Reports Screen

**UI Structure:**
```
AppBar
  - Title: "Analytics & Reports"
  - Actions: [Refresh]

Body (ScrollView)
  ├─ Revenue Card
  │   ├─ Title: "Total Revenue"
  │   ├─ All-Time Amount (large, emphasized)
  │   ├─ Returned Rentals Count
  │   └─ Help: "From returned rentals only"
  │
  ├─ Totals Row (2 cards)
  │   ├─ Total Rentals (all statuses)
  │   └─ Returned Rentals
  │
  ├─ Utilization Card
  │   ├─ Title: "Utilization Rate"
  │   ├─ Percentage (large)
  │   ├─ Fraction: "X of Y tools in use"
  │   └─ Help: "Reserved + Rented / Total Tools"
  │
  ├─ Top Rented Equipment Card
  │   ├─ Title: "Top 5 Rented Equipment"
  │   └─ List:
  │       ├─ Tool name
  │       ├─ Rental count badge
  │       └─ Category (small)
  │
  ├─ Currently Overdue Card
  │   ├─ Title: "Currently Overdue (Up to 5)"
  │   └─ List:
  │       ├─ Tool name
  │       ├─ Customer name
  │       ├─ Due date (red, highlighted)
  │       ├─ Overdue badge
  │       └─ Tap to view (if Rentals enabled)
  │   └─ Empty: "No overdue rentals"
  │
  └─ Revenue Trend Card
      ├─ Title: "Revenue (Last 30 Days)"
      ├─ Line Chart
      │   ├─ X-axis: Dates
      │   ├─ Y-axis: Revenue ($)
      │   └─ Tappable points
      ├─ Accessible data list (expandable)
      └─ Empty: "No revenue in period"

PullToRefresh
  - Refreshes all reports
```

**Report Widgets:**

```dart
class RevenueCard extends StatelessWidget {
  final int totalRevenueCents;
  final int returnedCount;
  
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.attach_money, color: Colors.green),
                const SizedBox(width: 8),
                Text(
                  'Total Revenue',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            MoneyText(
              amountInCents: totalRevenueCents,
              emphasize: true,
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.green[700],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$returnedCount returned rentals',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.info_outline, size: 16, color: Colors.blue[700]),
                  const SizedBox(width: 4),
                  Text(
                    'Excludes deposits',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue[700],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class UtilizationCard extends StatelessWidget {
  final double utilizationPercent;
  final int inUse;
  final int total;
  
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Utilization Rate',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${utilizationPercent.toStringAsFixed(1)}%',
                  style: Theme.of(context).textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '$inUse of $total tools',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.grey[600],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Reserved + Rented / Total Tools',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RevenueTrendChart extends StatelessWidget {
  final List<DailyRevenue> data; // Last 30 days
  
  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.show_chart, size: 48, color: Colors.grey),
              const SizedBox(height: 8),
              Text('No revenue in last 30 days'),
            ],
          ),
        ),
      );
    }
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Revenue Trend (Last 30 Days)',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(show: true),
                  titlesData: FlTitlesData(
                    // Configure date labels
                  ),
                  borderData: FlBorderData(show: true),
                  lineBarsData: [
                    LineChartBarData(
                      spots: _buildSpots(),
                      isCurved: true,
                      color: Theme.of(context).colorScheme.primary,
                      barWidth: 3,
                      dotData: FlDotData(show: true),
                      belowBarData: BarAreaData(
                        show: true,
                        color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            ExpansionTile(
              title: const Text('View Data Table'),
              children: [
                DataTable(
                  columns: const [
                    DataColumn(label: Text('Date')),
                    DataColumn(label: Text('Revenue')),
                    DataColumn(label: Text('Returns')),
                  ],
                  rows: data.map((day) {
                    return DataRow(cells: [
                      DataCell(Text(day.dateFormatted)),
                      DataCell(MoneyText(amountInCents: day.revenueCents)),
                      DataCell(Text(day.returnedCount.toString())),
                    ]);
                  }).toList(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
```

---

## 11. My Shop Settings

### Week 15: Read-Only Shop Settings

**Accessible to:** Owner only

**UI Structure:**
```
AppBar
  - Title: "My Shop Settings"

Body (ScrollView)
  ├─ Shop Brand & Identity Card
  │   ├─ Section Title: "Shop Brand & Identity"
  │   ├─ Shop Logo (or placeholder)
  │   ├─ Display Name (read-only text)
  │   ├─ System Name (read-only text)
  │   ├─ Shop Identifier (read-only monospace)
  │   ├─ Primary Color (swatch + hex)
  │   ├─ Secondary Color (swatch + hex)
  │   └─ Help: "Contact platform administration to update branding"
  │
  ├─ Plan & Limits Card
  │   ├─ Section Title: "Plan & Limits"
  │   ├─ Plan Badge (Basic/Standard/Premium)
  │   ├─ Users: "5 of 10" (progress bar)
  │   ├─ Tools: "23 of 50" (progress bar)
  │   └─ Help: "Contact support to increase limits"
  │
  └─ Enabled Features Card
      ├─ Section Title: "Enabled Features"
      └─ Feature Chips (checked style):
          ├─ ✓ Categories
          ├─ ✓ Tools Inventory
          ├─ ✓ Customers
          ├─ ✓ Rentals & Returns
          ├─ ✓ Reports
          ├─ ✓ PDF Invoicing (requires Rentals)
          └─ ✓ QR Codes (requires Tools)

BottomActionBar
  - Contact Support (tappable email)
  - Back
```

**No edit functionality:**
- All fields are read-only
- Shows effective features (handles legacy null correctly)
- Displays current usage vs limits with visual indicators
- Support contact uses configured platform email

---

## 12. Testing & Polish

### Week 16: Quality Assurance

#### 12.1 Testing Checklist

**Permission Tests (QA-14 through QA-30):**
- [ ] Owner can manage staff, categories, tools, customers, rentals, reports
- [ ] Manager cannot manage staff or settings
- [ ] Manager can manage categories, edit tools, process rentals
- [ ] Counter Staff cannot approve discounts or delete tools
- [ ] Floor Staff can only update condition, cannot see rentals
- [ ] All roles respect module flags

**Rental Workflow Tests:**
- [ ] Reserve booking (tool becomes Reserved)
- [ ] Check out booking (tool becomes Rented, starts billing)
- [ ] Direct checkout (tool becomes Rented immediately)
- [ ] Return on time (correct charge calculation)
- [ ] Return late (late fee calculated correctly)
- [ ] Overdue flagging (auto-update + UI display)
- [ ] Concurrent rental prevention (one tool, two devices)
- [ ] Cannot return Pending
- [ ] Cannot pick up Returned

**Billing Tests (all examples from RENT-02):**
- [ ] 1-hour rental rounds to 1 day
- [ ] 24-hour rental = 2 days (second started)
- [ ] Late fee = 50% per started late day
- [ ] Discount applied correctly
- [ ] Deposit shown separately
- [ ] Total never negative
- [ ] Invoice matches detail screen

**UI/UX Tests:**
- [ ] All loading states work
- [ ] All error states show retry
- [ ] All empty states have helpful CTAs
- [ ] Pull-to-refresh works on all lists
- [ ] Search debounces properly
- [ ] Filters persist on back navigation
- [ ] Theme switching immediate
- [ ] Dark mode readable

**Performance Tests:**
- [ ] Dashboard loads < 1 second
- [ ] Tool list scrolls smoothly
- [ ] Image loading with cache
- [ ] Search responsive (< 300ms)
- [ ] PDF generation < 2 seconds

#### 12.2 Polish Tasks

**Animations:**
- [ ] Screen transitions (300ms)
- [ ] Card expansions smooth
- [ ] Bottom sheet slides
- [ ] Loading spinners

**Accessibility:**
- [ ] All buttons labeled
- [ ] All images described
- [ ] Color contrast passes WCAG AA
- [ ] Text scales to 200%
- [ ] Screen reader tested

**Error Messages:**
- [ ] User-friendly language
- [ ] Specific guidance
- [ ] Retry actions available
- [ ] No technical jargon

**Success Feedback:**
- [ ] Snackbars for all actions
- [ ] Confirmation dialogs clear
- [ ] Progress indicators visible
- [ ] Success states satisfying

---

## Delivery Checklist

### Week 16 Completion Criteria

- [ ] Shop app installs and launches
- [ ] Role-based authentication working
- [ ] All 4 role dashboards functional
- [ ] Staff management (Owner only)
- [ ] Category management working
- [ ] Tools CRUD complete
- [ ] QR tag generation working
- [ ] Customer CRUD complete
- [ ] Complete rental workflow (book/checkout/return)
- [ ] Billing calculation correct
- [ ] Invoice PDF generation working
- [ ] Reports displaying correctly
- [ ] All QA-14 through QA-30 tests pass
- [ ] Code coverage > 80%
- [ ] Zero lint warnings
- [ ] Performance targets met
- [ ] Security audit passed

---

## Integration with Super Admin App

### Cross-App Flows

**Shop Creation → Owner Setup:**
1. Super Admin creates shop in Admin app
2. Admin app shows "Create Owner" prompt
3. Owner provisioned with shop assignment
4. Owner signs into Shop app
5. Owner sees their shop dashboard immediately

**Permission Changes:**
1. Super Admin changes shop features
2. Shop app detects change on next refresh/resume
3. Navigation adapts (tabs appear/disappear)
4. Affected screens show access messages

**Account Status Changes:**
1. Super Admin deactivates user
2. Next Shop app request fails validation
3. User shown "Account inactive" message
4. Sign-out enforced

---

## Next Phase

Upon completion of Shop App, proceed to **Phase 3: Integration & Production Readiness** as detailed in `MASTER_DEVELOPMENT_PLAN.md`.

---

**Document Version:** 1.0  
**Last Updated:** December 21, 2026  
**Status:** Ready for Implementation
