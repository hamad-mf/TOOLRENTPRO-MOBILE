# ToolRent Pro Super Admin App - Detailed Development Plan

## App Overview

**App Name:** ToolRent Pro Admin  
**Package ID:** com.toolrent.admin  
**Target Users:** Platform Super Administrators  
**Primary Purpose:** Manage the entire ToolRent Pro platform, shops, users, and global settings

---

## Table of Contents
1. [Architecture Setup](#1-architecture-setup)
2. [UI Component Library](#2-ui-component-library)
3. [Authentication Module](#3-authentication-module)
4. [Platform Dashboard](#4-platform-dashboard)
5. [Shop Management](#5-shop-management)
6. [User Management](#6-user-management)
7. [Platform Settings](#7-platform-settings)
8. [Testing & Polish](#8-testing--polish)

---

## 1. Architecture Setup

### Week 1: Project Foundation

#### 1.1 Firebase Project Setup

**Tasks:**
- Create Firebase project: `toolrent-dev`, `toolrent-staging`, `toolrent-prod`
- Enable Firebase Authentication (email/password only)
- Create Cloud Firestore database (us-central1 or appropriate region)
- Set up Cloud Storage bucket
- Configure App Check with reCAPTCHA Enterprise
- Create initial Security Rules (deny all by default)

**Firestore Collections Structure:**
```
users/
  {uid}/
    - role: "super-admin" | "shop-admin" | "manager" | "counter-staff" | "floor-staff"
    - shopId: string | null (null for super-admin)
    - active: boolean
    - email: string
    - displayName: string
    - lastLogin: timestamp
    - createdAt: timestamp
    - updatedAt: timestamp
    - processedRentalsCount: number

shops/
  {shopId}/
    - name: string
    - slug: string (unique, indexed)
    - systemName: string
    - plan: "Basic" | "Standard" | "Premium"
    - maxUsers: number
    - maxTools: number
    - active: boolean
    - features: string[] | null
    - branding:
        - primaryColor: string (#RRGGBB)
        - secondaryColor: string (#RRGGBB)
        - logoUrl: string | null
        - faviconUrl: string | null
        - customCss: string | null
    - currentUsersCount: number
    - currentToolsCount: number
    - createdAt: timestamp
    - updatedAt: timestamp

shopSlugs/
  {normalizedSlug}/
    - shopId: string (ensures unique slugs)

platformStats/
  current/
    - totalShops: number
    - activeShops: number
    - totalUsers: number
    - activeSuperAdmins: number
    - planDistribution: map<string, number>
    - lastUpdated: timestamp
  
  months/
    {YYYY-MM}/
      - newShopsCount: number
      - newShopsIds: string[]

settings/
  global/
    - platformName: string
    - supportEmail: string
    - defaultPlan: string
    - maintenanceMode: boolean
    - updatedAt: timestamp
```

**Cloud Functions Setup:**
```typescript
// functions/src/index.ts structure
import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';

admin.initializeApp();

// Auth & Session
export const validateSession = functions.https.onCall(...)
export const refreshPermissions = functions.https.onCall(...)

// Shop Management
export const createShop = functions.https.onCall(...)
export const updateShop = functions.https.onCall(...)
export const deleteShop = functions.https.onCall(...)
export const getShopInspection = functions.https.onCall(...)

// User Management
export const createPlatformUser = functions.https.onCall(...)
export const updatePlatformUser = functions.https.onCall(...)
export const deletePlatformUser = functions.https.onCall(...)

// Platform Stats
export const getPlatformStats = functions.https.onCall(...)
export const updatePlatformSettings = functions.https.onCall(...)
```

#### 1.2 Flutter Project Creation

**Commands:**
```bash
cd e:\WORKS\POWER-TOOLS-RENTER-MOBILE
flutter create --org com.toolrent --project-name toolrent_admin toolrent-admin
cd toolrent-admin
```

**pubspec.yaml Dependencies:**
```yaml
name: toolrent_admin
description: ToolRent Pro Super Admin Application
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: '>=3.2.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  
  # State Management
  flutter_riverpod: ^2.5.1
  riverpod_annotation: ^2.3.5
  
  # Navigation
  go_router: ^13.2.0
  
  # Firebase
  firebase_core: ^2.27.0
  firebase_auth: ^4.17.8
  cloud_firestore: ^4.15.8
  cloud_functions: ^4.6.8
  firebase_storage: ^11.6.9
  firebase_app_check: ^0.2.1+16
  
  # UI & Theme
  flutter_svg: ^2.0.10
  cached_network_image: ^3.3.1
  shimmer: ^3.0.0
  
  # Utilities
  intl: ^0.19.0
  shared_preferences: ^2.2.2
  flutter_secure_storage: ^9.0.0
  image_picker: ^1.0.7
  file_picker: ^6.1.1
  
  # Charts
  fl_chart: ^0.66.2
  
  # Logging & Error Handling
  logger: ^2.0.2+1
  dartz: ^0.10.1

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^3.0.1
  riverpod_generator: ^2.3.11
  build_runner: ^2.4.8
  mockito: ^5.4.4
```

#### 1.3 Project Structure Setup

**Create folder structure:**
```bash
# Core folders
mkdir -p lib/core/constants
mkdir -p lib/core/theme
mkdir -p lib/core/utils
mkdir -p lib/core/errors

# Features
mkdir -p lib/features/auth/data/models
mkdir -p lib/features/auth/data/repositories
mkdir -p lib/features/auth/data/datasources
mkdir -p lib/features/auth/presentation/providers
mkdir -p lib/features/auth/presentation/screens
mkdir -p lib/features/auth/presentation/widgets

mkdir -p lib/features/dashboard/data
mkdir -p lib/features/dashboard/presentation

mkdir -p lib/features/shops/data
mkdir -p lib/features/shops/presentation

mkdir -p lib/features/users/data
mkdir -p lib/features/users/presentation

mkdir -p lib/features/settings/data
mkdir -p lib/features/settings/presentation

# Shared
mkdir -p lib/shared/widgets/buttons
mkdir -p lib/shared/widgets/cards
mkdir -p lib/shared/widgets/inputs
mkdir -p lib/shared/widgets/loading
mkdir -p lib/shared/widgets/feedback
mkdir -p lib/shared/providers

# Routing
mkdir -p lib/routing

# Tests
mkdir -p test/unit
mkdir -p test/widget
mkdir -p test/integration
```

---

## 2. UI Component Library

### Week 2: Core UI Components

#### 2.1 Theme System

**File: `lib/core/theme/app_colors.dart`**
```dart
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();
  
  // Light Theme Colors
  static const Color lightPrimary = Color(0xFF0D6EFD);
  static const Color lightSecondary = Color(0xFF6C757D);
  static const Color lightBackground = Color(0xFFF6F7F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFF1F3F5);
  static const Color lightTextPrimary = Color(0xFF1F2329);
  static const Color lightTextSecondary = Color(0xFF6B7280);
  static const Color lightTextDisabled = Color(0xFF9AA1AB);
  static const Color lightBorder = Color(0xFFE9ECEF);
  
  // Dark Theme Colors
  static const Color darkPrimary = Color(0xFF3B82F6);
  static const Color darkSecondary = Color(0xFF6C757D);
  static const Color darkBackground = Color(0xFF0F1115);
  static const Color darkSurface = Color(0xFF171A21);
  static const Color darkSurfaceVariant = Color(0xFF1F242D);
  static const Color darkTextPrimary = Color(0xFFE6E8EB);
  static const Color darkTextSecondary = Color(0xFF9AA1AB);
  static const Color darkTextDisabled = Color(0xFF6B7280);
  static const Color darkBorder = Color(0xFF2A2F3A);
  
  // Semantic Colors (same for both themes, adjusted brightness in theme)
  static const Color success = Color(0xFF10B981);
  static const Color successDark = Color(0xFF34D399);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color error = Color(0xFFEF4444);
  static const Color errorDark = Color(0xFFF87171);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoDark = Color(0xFF60A5FA);
}
```

**File: `lib/core/theme/app_theme.dart`**
```dart
import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTheme {
  AppTheme._();
  
  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    
    colorScheme: ColorScheme.light(
      primary: AppColors.lightPrimary,
      secondary: AppColors.lightSecondary,
      surface: AppColors.lightSurface,
      background: AppColors.lightBackground,
      error: AppColors.error,
      onPrimary: Colors.white,
      onSecondary: Colors.white,
      onSurface: AppColors.lightTextPrimary,
      onBackground: AppColors.lightTextPrimary,
      onError: Colors.white,
    ),
    
    scaffoldBackgroundColor: AppColors.lightBackground,
    
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.lightSurface,
      foregroundColor: AppColors.lightTextPrimary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.lightTextPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    
    cardTheme: CardTheme(
      color: AppColors.lightSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.lightBorder, width: 1),
      ),
    ),
    
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.lightPrimary,
        foregroundColor: Colors.white,
        minimumSize: const Size(100, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        elevation: 0,
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.lightPrimary,
        minimumSize: const Size(100, 48),
        side: const BorderSide(color: AppColors.lightPrimary, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.lightSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.lightBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.lightBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.lightPrimary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: AppColors.lightSurface,
      selectedItemColor: AppColors.lightPrimary,
      unselectedItemColor: AppColors.lightTextSecondary,
      type: BottomNavigationBarType.fixed,
      elevation: 8,
    ),
  );
  
  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    
    colorScheme: ColorScheme.dark(
      primary: AppColors.darkPrimary,
      secondary: AppColors.darkSecondary,
      surface: AppColors.darkSurface,
      background: AppColors.darkBackground,
      error: AppColors.errorDark,
      onPrimary: Colors.white,
      onSecondary: Colors.white,
      onSurface: AppColors.darkTextPrimary,
      onBackground: AppColors.darkTextPrimary,
      onError: Colors.white,
    ),
    
    scaffoldBackgroundColor: AppColors.darkBackground,
    
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.darkSurface,
      foregroundColor: AppColors.darkTextPrimary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.darkTextPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    
    cardTheme: CardTheme(
      color: AppColors.darkSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.darkBorder, width: 1),
      ),
    ),
    
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.darkPrimary,
        foregroundColor: Colors.white,
        minimumSize: const Size(100, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        elevation: 0,
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.darkPrimary,
        minimumSize: const Size(100, 48),
        side: const BorderSide(color: AppColors.darkPrimary, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.darkSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.darkBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.darkBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.darkPrimary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.errorDark),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: AppColors.darkSurface,
      selectedItemColor: AppColors.darkPrimary,
      unselectedItemColor: AppColors.darkTextSecondary,
      type: BottomNavigationBarType.fixed,
      elevation: 8,
    ),
  );
}
```

#### 2.2 Reusable Widgets

**File: `lib/shared/widgets/buttons/primary_button.dart`**
```dart
import 'package:flutter/material.dart';

class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final double? width;
  
  const PrimaryButton({
    Key? key,
    required this.label,
    this.onPressed,
    this.isLoading = false,
    this.icon,
    this.width,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        child: isLoading
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            )
          : icon != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                  Text(label),
                ],
              )
            : Text(label),
      ),
    );
  }
}
```

**File: `lib/shared/widgets/cards/metric_card.dart`**
```dart
import 'package:flutter/material.dart';

class MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color iconColor;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool isLoading;
  
  const MetricCard({
    Key? key,
    required this.title,
    required this.value,
    required this.icon,
    required this.iconColor,
    this.subtitle,
    this.onTap,
    this.isLoading = false,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Card(
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: iconColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, color: iconColor, size: 24),
                  ),
                  const Spacer(),
                  if (onTap != null)
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 16,
                      color: theme.colorScheme.onSurface.withOpacity(0.5),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 4),
              if (isLoading)
                const SizedBox(
                  height: 32,
                  width: 32,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Text(
                  value,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
```

**File: `lib/shared/widgets/loading/skeleton_loader.dart`**
```dart
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

class SkeletonLoader extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;
  
  const SkeletonLoader({
    Key? key,
    required this.width,
    required this.height,
    this.borderRadius = 8,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey[800]! : Colors.grey[300]!,
      highlightColor: isDark ? Colors.grey[700]! : Colors.grey[100]!,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

class SkeletonListTile extends StatelessWidget {
  const SkeletonListTile({Key? key}) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const SkeletonLoader(width: 48, height: 48, borderRadius: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonLoader(
                  width: double.infinity,
                  height: 16,
                  borderRadius: 4,
                ),
                const SizedBox(height: 8),
                SkeletonLoader(
                  width: MediaQuery.of(context).size.width * 0.5,
                  height: 14,
                  borderRadius: 4,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
```

**File: `lib/shared/widgets/feedback/empty_state.dart`**
```dart
import 'package:flutter/material.dart';

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  
  const EmptyState({
    Key? key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 80,
              color: theme.colorScheme.onSurface.withOpacity(0.3),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.7),
              ),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
```

**File: `lib/shared/widgets/feedback/error_view.dart`**
```dart
import 'package:flutter/material.dart';

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  
  const ErrorView({
    Key? key,
    required this.message,
    this.onRetry,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 80,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 24),
            Text(
              'Something went wrong',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.7),
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try Again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
```

---

## 3. Authentication Module

### Week 2-3: Complete Auth Flow

#### 3.1 Data Models

**File: `lib/features/auth/data/models/user_model.dart`**
```dart
import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String uid;
  final String email;
  final String displayName;
  final String role;
  final String? shopId;
  final bool active;
  final DateTime? lastLogin;
  final DateTime createdAt;
  final DateTime updatedAt;
  
  const UserModel({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    this.shopId,
    required this.active,
    this.lastLogin,
    required this.createdAt,
    required this.updatedAt,
  });
  
  factory UserModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return UserModel(
      uid: doc.id,
      email: data['email'] as String,
      displayName: data['displayName'] as String,
      role: data['role'] as String,
      shopId: data['shopId'] as String?,
      active: data['active'] as bool? ?? true,
      lastLogin: (data['lastLogin'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }
  
  Map<String, dynamic> toFirestore() {
    return {
      'email': email,
      'displayName': displayName,
      'role': role,
      'shopId': shopId,
      'active': active,
      'lastLogin': lastLogin != null ? Timestamp.fromDate(lastLogin!) : null,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
  
  bool get isSuperAdmin => role == 'super-admin';
  bool get isShopRole => shopId != null;
}
```

#### 3.2 UI Screens

**File: `lib/features/auth/presentation/screens/login_screen.dart`**
```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);
  
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _isLoading = false;
  
  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
  
  Future<void> _handleSignIn() async {
    if (!_formKey.currentState!.validate()) return;
    
    setState(() => _isLoading = true);
    
    try {
      // TODO: Call auth provider
      // await ref.read(authProvider.notifier).signIn(
      //   email: _emailController.text.trim(),
      //   password: _passwordController.text,
      //   rememberMe: _rememberMe,
      // );
      
      await Future.delayed(const Duration(seconds: 1)); // Simulate
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign in successful')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Logo/Icon
                    Icon(
                      Icons.admin_panel_settings,
                      size: 80,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 24),
                    
                    // Title
                    Text(
                      'ToolRent Pro Admin',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Platform Administration',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.7),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 48),
                    
                    // Email Field
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        hintText: 'admin@toolrent.com',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Email is required';
                        }
                        if (!value.contains('@')) {
                          return 'Enter a valid email';
                        }
                        return null;
                      },
                      enabled: !_isLoading,
                    ),
                    const SizedBox(height: 16),
                    
                    // Password Field
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      autofillHints: const [AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        hintText: '••••••••',
                        prefixIcon: const Icon(Icons.lock_outlined),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Password is required';
                        }
                        if (value.length < 8) {
                          return 'Password must be at least 8 characters';
                        }
                        return null;
                      },
                      enabled: !_isLoading,
                    ),
                    const SizedBox(height: 8),
                    
                    // Remember Me & Forgot Password
                    Row(
                      children: [
                        Checkbox(
                          value: _rememberMe,
                          onChanged: _isLoading
                              ? null
                              : (value) {
                                  setState(() {
                                    _rememberMe = value ?? false;
                                  });
                                },
                        ),
                        const Text('Keep me signed in for 30 days'),
                        const Spacer(),
                        TextButton(
                          onPressed: _isLoading
                              ? null
                              : () {
                                  // Navigate to forgot password
                                },
                          child: const Text('Forgot?'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    
                    // Sign In Button
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleSignIn,
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Text('Sign In'),
                      ),
                    ),
                    const SizedBox(height: 24),
                    
                    // Support Contact
                    Text(
                      'Need access? Contact support@toolrent.com',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.6),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

**Additional Auth Screens to Create:**
- `forgot_password_screen.dart` - Password reset request
- `reset_password_screen.dart` - New password entry with token
- `account_inactive_screen.dart` - Shown when account is disabled
- `wrong_app_screen.dart` - Shown when shop user tries Admin app

---

## 4. Platform Dashboard

### Week 3-4: Dashboard with Live Data

#### 4.1 Dashboard Screen Layout

**File: `lib/features/dashboard/presentation/screens/dashboard_screen.dart`**

**UI Structure:**
```
AppBar
  - Title: "Platform Dashboard"
  - Actions: [Theme Toggle, Account Menu]

Body (ScrollView)
  ├─ Summary Metrics (2x2 Grid)
  │   ├─ Total Tenants (with "Manage" link)
  │   ├─ Active Tenants (with green check icon)
  │   ├─ Total Users (with "View All" link)
  │   └─ Active Super Admins
  │
  ├─ Tenant Growth Chart Card
  │   ├─ Title: "Shop Growth (Last 12 Months)"
  │   ├─ Line Chart (fl_chart)
  │   └─ X-axis: Months, Y-axis: New Shops
  │
  ├─ Plan Distribution Chart Card
  │   ├─ Title: "Plan Distribution"
  │   ├─ Pie Chart with legend
  │   └─ Shows Basic/Standard/Premium counts
  │
  └─ System Status Card
      ├─ Title: "System Status"
      ├─ Maintenance Mode indicator
      ├─ Last refresh time
      └─ Support contact

BottomNavigationBar
  - Dashboard (selected)
  - Shops
  - Users
  - Settings
```

**Loading States:**
- Show skeleton loaders for each metric card
- Show shimmer for chart areas
- Refresh indicator on pull-to-refresh

**Empty States:**
- "No shops yet - Create your first shop" (if totalShops = 0)
- Chart shows "No data available" message

**Error States:**
- Show error icon with retry button
- Preserve last loaded data if available

---

## 5. Shop Management

### Week 4-5: Complete Shop CRUD

#### 5.1 Shops List Screen

**UI Structure:**
```
AppBar
  - Title: "Shops"
  - Actions: [Search Icon, Add Shop Button]

Body
  ├─ Search Bar (expandable from icon)
  │   ├─ TextField with debounce (300ms)
  │   └─ Clear button
  │
  ├─ Filter Chips Row (horizontal scroll)
  │   ├─ All (default)
  │   ├─ Active
  │   ├─ Inactive
  │   ├─ Basic Plan
  │   ├─ Standard Plan
  │   └─ Premium Plan
  │
  └─ Shops List (ListView with pagination)
      └─ Shop Card (each):
          ├─ Shop Icon/Logo
          ├─ Shop Name (bold)
          ├─ Slug (monospace, gray)
          ├─ Plan Badge
          ├─ Status Badge (green/red)
          └─ Actions Menu (•••):
              ├─ Inspect
              ├─ Edit
              ├─ Deactivate/Activate
              └─ Delete (if eligible)

FloatingActionButton
  - Icon: Add
  - Label: "Create Shop"
  - Action: Navigate to Create Shop

PullToRefresh
  - Refreshes the list

EmptyState (when no shops)
  - Icon: Store
  - Title: "No shops yet"
  - Message: "Create your first shop to get started"
  - Button: "Create Shop"

EmptyState (when search/filter has no results)
  - Icon: Search Off
  - Title: "No matching shops"
  - Message: Shows active filters
  - Button: "Clear Filters"
```

**Shop Card Widget:**
```dart
class ShopCard extends StatelessWidget {
  final Shop shop;
  final VoidCallback onTap;
  final VoidCallback onInspect;
  final VoidCallback onEdit;
  final VoidCallback onToggleStatus;
  final VoidCallback? onDelete;
  
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Shop Logo or Icon
                  CircleAvatar(
                    radius: 24,
                    backgroundImage: shop.logoUrl != null
                        ? NetworkImage(shop.logoUrl!)
                        : null,
                    child: shop.logoUrl == null
                        ? Icon(Icons.store)
                        : null,
                  ),
                  SizedBox(width: 12),
                  
                  // Shop Details
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shop.name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          shop.slug,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  // Status & Plan Badges
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: shop.active
                              ? Colors.green.withOpacity(0.1)
                              : Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          shop.active ? 'Active' : 'Inactive',
                          style: TextStyle(
                            color: shop.active
                                ? Colors.green[700]
                                : Colors.red[700],
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(height: 4),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          shop.plan,
                          style: TextStyle(
                            color: Colors.blue[700],
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  
                  // Actions Menu
                  PopupMenuButton(
                    icon: Icon(Icons.more_vert),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'inspect',
                        child: ListTile(
                          leading: Icon(Icons.visibility),
                          title: Text('Inspect'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit),
                          title: Text('Edit'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: 'toggle',
                        child: ListTile(
                          leading: Icon(
                            shop.active
                                ? Icons.block
                                : Icons.check_circle,
                          ),
                          title: Text(
                            shop.active ? 'Deactivate' : 'Activate',
                          ),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      if (onDelete != null)
                        PopupMenuItem(
                          value: 'delete',
                          child: ListTile(
                            leading: Icon(
                              Icons.delete,
                              color: Colors.red,
                            ),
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
                        case 'inspect':
                          onInspect();
                          break;
                        case 'edit':
                          onEdit();
                          break;
                        case 'toggle':
                          onToggleStatus();
                          break;
                        case 'delete':
                          onDelete?.call();
                          break;
                      }
                    },
                  ),
                ],
              ),
              
              // Shop Stats (shown on expansion or always)
              SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.people, size: 16, color: Colors.grey),
                  SizedBox(width: 4),
                  Text(
                    '${shop.currentUsersCount}/${shop.maxUsers} users',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  SizedBox(width: 16),
                  Icon(Icons.build, size: 16, color: Colors.grey),
                  SizedBox(width: 4),
                  Text(
                    '${shop.currentToolsCount}/${shop.maxTools} tools',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

#### 5.2 Create/Edit Shop Form

**Form Sections (use TabBar or Stepper):**

1. **Identity Section**
   - Shop Name (required, TextField)
   - Shop Identifier/Slug (required, TextField with format hint)
   - System Name (optional, TextField with platform fallback)

2. **Branding Section**
   - Primary Color (ColorPicker + hex input)
   - Secondary Color (ColorPicker + hex input)
   - Logo Upload (Image picker with preview)
   - Favicon Upload (File picker with preview)
   - Custom CSS (Code editor, with web-only disclaimer)

3. **Plan & Limits Section**
   - Plan Selection (SegmentedButton: Basic/Standard/Premium)
   - Maximum Users (Number input, min 1)
   - Maximum Tools (Number input, min 1)
   - Current usage display (on edit only)

4. **Features Section**
   - Categories (Switch)
   - Tools Inventory (Switch)
   - Customers (Switch)
   - Rentals & Returns (Switch, with dependency note)
   - Reports (Switch)
   - PDF Invoicing (Switch, requires Rentals)
   - QR Codes (Switch, requires Tools)

5. **Status Section**
   - Active/Inactive (SegmentedButton)
   - Warning about impact when changing to Inactive

**Bottom Action Bar:**
- Cancel (OutlinedButton)
- Save/Create Shop (ElevatedButton with loading state)
- After create success: "Create Owner" prompt

**Validation:**
- Real-time slug uniqueness check (debounced)
- Color hex validation (#RRGGBB)
- File size checks (logo 2MB, favicon 1MB)
- Dependency warnings (QR without Tools, etc.)

---

## 6. User Management

### Week 5-6: Complete User CRUD

#### 6.1 Users List Screen

**Similar structure to Shops List:**

```
AppBar
  - Title: "Users"
  - Actions: [Search, Add User]

Body
  ├─ Search Bar
  ├─ Filter Chips:
  │   ├─ All
  │   ├─ Super Admin
  │   ├─ Shop Admin
  │   ├─ Manager
  │   ├─ Counter Staff
  │   ├─ Floor Staff
  │   ├─ Active
  │   ├─ Inactive
  │   └─ Specific Shop (picker)
  │
  └─ User List
      └─ User Card:
          ├─ Avatar (first letter)
          ├─ Name + Email
          ├─ Role Badge
          ├─ Shop Badge (or "Global")
          ├─ Status Badge
          ├─ Last Login time
          └─ Actions Menu (Edit/Delete)
```

#### 6.2 Create/Edit User Form

**Form Fields:**
1. Full Name (required)
2. Email (required, unique)
3. Password (required on create, optional on edit)
4. Confirm Password (must match)
5. System Role (dropdown):
   - Super Admin → automatically sets "Global"
   - Shop Admin → requires shop selection
   - Manager → requires shop
   - Counter Staff → requires shop
   - Floor Staff → requires shop
6. Assign to Shop (Shop picker, disabled for Super Admin)
7. Active/Inactive status

**Special Validations:**
- Prevent self-disable
- Prevent self-demotion
- Prevent removal of last active Super Admin
- Check destination shop capacity before assignment
- Block reassignment if user has rental history

---

## 7. Platform Settings

### Week 6: Global Settings Management

**Settings Screen:**

```
AppBar
  - Title: "Platform Settings"
  - Actions: [Save button]

Body (Form)
  ├─ Platform Name
  │   └─ TextField (required, max 255)
  │
  ├─ Support Email
  │   └─ TextField (required, email validation)
  │
  ├─ Default Plan for New Shops
  │   └─ SegmentedButton (Basic/Standard/Premium)
  │
  └─ Maintenance Mode
      ├─ Switch
      └─ Help text: "Displays warning, doesn't block access"

BottomActionBar
  - Save Changes (with loading)
```

**Save Behavior:**
- Shows loading indicator
- Success snackbar
- Reload affected providers
- Maintenance notice appears immediately in both apps

---

## 8. Testing & Polish

### Week 7-8: Quality Assurance

#### 8.1 Testing Checklist

**Unit Tests:**
- [ ] Auth repository sign in/out
- [ ] Form validators (email, password, slug)
- [ ] User model serialization
- [ ] Shop model serialization
- [ ] Platform stats calculations
- [ ] Theme provider state changes

**Widget Tests:**
- [ ] Login form validation
- [ ] Shop card rendering
- [ ] User card rendering
- [ ] Empty states display
- [ ] Error states display
- [ ] Loading states display
- [ ] Theme switching

**Integration Tests:**
- [ ] Complete login flow
- [ ] Create shop flow
- [ ] Edit shop flow
- [ ] Create user flow
- [ ] Permission checks
- [ ] Navigation between screens

#### 8.2 Polish Checklist

**UI Polish:**
- [ ] All touch targets ≥ 48x48 dp
- [ ] Proper focus order in forms
- [ ] Keyboard navigation works
- [ ] Pull-to-refresh on all lists
- [ ] Smooth animations (300ms curves)
- [ ] Proper error messages
- [ ] Success feedback on all actions
- [ ] Loading indicators on all async ops

**Performance:**
- [ ] App launch < 2 seconds
- [ ] List scrolling at 60fps
- [ ] Image caching working
- [ ] Pagination implemented
- [ ] Search debounced (300ms)

**Accessibility:**
- [ ] All buttons have semantic labels
- [ ] All images have descriptions
- [ ] Color contrast passes WCAG AA
- [ ] Text scales to 200%
- [ ] Screen reader tested

**Security:**
- [ ] App Check enabled
- [ ] No hardcoded secrets
- [ ] Token stored securely
- [ ] HTTPS only
- [ ] Permission checks everywhere

---

## Firebase Backend Implementation

### Cloud Functions (TypeScript)

**File: `functions/src/index.ts`**

```typescript
import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';

admin.initializeApp();
const db = admin.firestore();
const auth = admin.auth();

// ============================================================================
// AUTHENTICATION & SESSION
// ============================================================================

export const validateSession = functions.https.onCall(async (data, context) => {
  // Verify authenticated
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'User must be authenticated'
    );
  }
  
  const uid = context.auth.uid;
  
  // Get user profile
  const userDoc = await db.collection('users').doc(uid).get();
  if (!userDoc.exists) {
    throw new functions.https.HttpsError(
      'not-found',
      'User profile not found'
    );
  }
  
  const userData = userDoc.data()!;
  
  // Check active status
  if (!userData.active) {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Account is inactive'
    );
  }
  
  // Check app compatibility
  const appId = context.app?.appId;
  const isSuperAdmin = userData.role === 'super-admin';
  const isAdminApp = appId?.includes('admin');
  
  if (isSuperAdmin && !isAdminApp) {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Super Admin must use Admin app'
    );
  }
  
  if (!isSuperAdmin && isAdminApp) {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Shop users must use Shop app'
    );
  }
  
  // For shop users, verify shop exists and is active
  if (userData.shopId) {
    const shopDoc = await db.collection('shops').doc(userData.shopId).get();
    if (!shopDoc.exists || !shopDoc.data()!.active) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Shop is inactive or not found'
      );
    }
  }
  
  // Update last login
  await db.collection('users').doc(uid).update({
    lastLogin: admin.firestore.FieldValue.serverTimestamp(),
  });
  
  return {
    uid,
    email: userData.email,
    displayName: userData.displayName,
    role: userData.role,
    shopId: userData.shopId || null,
    active: userData.active,
  };
});

// ============================================================================
// PLATFORM STATS
// ============================================================================

export const getPlatformStats = functions.https.onCall(async (data, context) => {
  // Verify super admin
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'Authentication required'
    );
  }
  
  const userDoc = await db.collection('users').doc(context.auth.uid).get();
  if (!userDoc.exists || userDoc.data()!.role !== 'super-admin') {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Super Admin access required'
    );
  }
  
  // Get current stats
  const statsDoc = await db.collection('platformStats').doc('current').get();
  
  if (!statsDoc.exists) {
    // Calculate from scratch
    const shopsSnap = await db.collection('shops').get();
    const usersSnap = await db.collection('users').get();
    
    const totalShops = shopsSnap.size;
    const activeShops = shopsSnap.docs.filter(
      (doc) => doc.data().active
    ).length;
    const totalUsers = usersSnap.size;
    const activeSuperAdmins = usersSnap.docs.filter(
      (doc) => doc.data().role === 'super-admin' && doc.data().active
    ).length;
    
    const planDistribution: Record<string, number> = {};
    shopsSnap.docs.forEach((doc) => {
      const plan = doc.data().plan;
      planDistribution[plan] = (planDistribution[plan] || 0) + 1;
    });
    
    return {
      totalShops,
      activeShops,
      totalUsers,
      activeSuperAdmins,
      planDistribution,
    };
  }
  
  return statsDoc.data();
});

// ============================================================================
// SHOP MANAGEMENT
// ============================================================================

export const createShop = functions.https.onCall(async (data, context) => {
  // Verify super admin
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'Authentication required'
    );
  }
  
  const userDoc = await db.collection('users').doc(context.auth.uid).get();
  if (!userDoc.exists || userDoc.data()!.role !== 'super-admin') {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Super Admin access required'
    );
  }
  
  // Validate required fields
  const { name, slug, plan, maxUsers, maxTools, features, branding, active } = data;
  
  if (!name || !slug || !plan || !maxUsers || !maxTools) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'Missing required fields'
    );
  }
  
  // Check slug uniqueness
  const slugDoc = await db.collection('shopSlugs').doc(slug.toLowerCase()).get();
  if (slugDoc.exists) {
    throw new functions.https.HttpsError(
      'already-exists',
      'Shop identifier already in use'
    );
  }
  
  // Create shop in transaction
  const shopRef = db.collection('shops').doc();
  const slugRef = db.collection('shopSlugs').doc(slug.toLowerCase());
  
  await db.runTransaction(async (transaction) => {
    transaction.set(shopRef, {
      name,
      slug,
      systemName: data.systemName || name,
      plan,
      maxUsers,
      maxTools,
      active: active !== false,
      features: features || null,
      branding: branding || {},
      currentUsersCount: 0,
      currentToolsCount: 0,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    
    transaction.set(slugRef, {
      shopId: shopRef.id,
    });
    
    // Update platform stats
    const statsRef = db.collection('platformStats').doc('current');
    transaction.set(
      statsRef,
      {
        totalShops: admin.firestore.FieldValue.increment(1),
        [`planDistribution.${plan}`]: admin.firestore.FieldValue.increment(1),
        lastUpdated: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
    
    // Update monthly stats
    const now = new Date();
    const monthKey = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
    const monthRef = db.collection('platformStats').doc('months').collection('data').doc(monthKey);
    transaction.set(
      monthRef,
      {
        newShopsCount: admin.firestore.FieldValue.increment(1),
        newShopsIds: admin.firestore.FieldValue.arrayUnion(shopRef.id),
      },
      { merge: true }
    );
  });
  
  return {
    shopId: shopRef.id,
    message: 'Shop created successfully',
  };
});

// Additional functions: updateShop, deleteShop, createUser, etc.
```

---

## Delivery Checklist

### Week 8 Completion Criteria

- [ ] Super Admin app installs and launches
- [ ] Firebase connection working (Dev + Staging)
- [ ] Authentication flow complete
- [ ] Platform dashboard displays live data
- [ ] Shop CRUD operations working
- [ ] User CRUD operations working
- [ ] Platform settings editable
- [ ] All screens have loading states
- [ ] All screens have error states
- [ ] All screens have empty states
- [ ] Theme switching works
- [ ] All QA-01 through QA-13 tests pass
- [ ] Code coverage > 80%
- [ ] Zero lint warnings
- [ ] Performance targets met
- [ ] Security audit passed

---

## Next Phase

Upon completion of Super Admin app, proceed to **Shop App development** as detailed in `SHOP_APP_PLAN.md`.

---

**Document Version:** 1.0  
**Last Updated:** December 21, 2026  
**Status:** Ready for Implementation
