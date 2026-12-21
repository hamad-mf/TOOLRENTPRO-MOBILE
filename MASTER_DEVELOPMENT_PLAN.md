# ToolRent Pro - Master Development Plan

## Overview

This master plan coordinates the development of two separate Flutter applications for the ToolRent Pro platform. Both apps share a Firebase backend but serve different user roles and have distinct workflows.

**Development Philosophy:** UI-First approach with proper state management, loading states, and professional theming before implementing business logic.

---

## Project Structure

```
POWER-TOOLS-RENTER-MOBILE/
├── MOBILE_REQUIREMENTS.md           # Complete requirements specification
├── MASTER_DEVELOPMENT_PLAN.md       # This file - orchestrates both apps
├── SUPER_ADMIN_APP_PLAN.md         # Detailed Super Admin app plan
├── SHOP_APP_PLAN.md                # Detailed Shop app plan
├── toolrent-admin/                 # Super Admin Flutter project
│   ├── lib/
│   ├── test/
│   └── pubspec.yaml
└── toolrent-shop/                  # Shop Flutter project
    ├── lib/
    ├── test/
    └── pubspec.yaml
```

---

## Development Flow

### Phase 1: Foundation & Super Admin App (Weeks 1-8)
**Goal:** Complete Super Admin app with Firebase backend foundation

1. **Firebase Project Setup** (Week 1)
   - Create Firebase project (Dev + Prod)
   - Configure Firebase Authentication
   - Set up Cloud Firestore database
   - Configure Cloud Storage
   - Deploy initial Cloud Functions
   - Set up App Check

2. **Super Admin App - UI Shell** (Weeks 2-3)
   - Project creation and architecture
   - Theme system implementation
   - Navigation framework
   - Reusable UI components
   - All screen layouts (empty states)

3. **Super Admin App - Backend Integration** (Weeks 4-6)
   - Authentication flows
   - Platform dashboard with live data
   - Shop management (CRUD)
   - User management
   - Settings management

4. **Super Admin App - Polish & Testing** (Week 7-8)
   - Error handling and edge cases
   - Loading states and feedback
   - Offline behavior
   - Security testing
   - User acceptance testing

---

### Phase 2: Shop App Development (Weeks 9-16)
**Goal:** Complete Shop app with role-based access

1. **Shop App - UI Shell** (Weeks 9-10)
   - Project creation with shared architecture
   - Theme system (matching Admin)
   - Role-based navigation
   - Reusable components
   - All screen layouts

2. **Shop App - Core Features** (Weeks 11-13)
   - Authentication & role switching
   - Dashboard by role
   - Staff management (Owner only)
   - Category management
   - Tools inventory (CRUD + maintenance)

3. **Shop App - Rental Features** (Weeks 14-15)
   - Customer management
   - Rental workflow (book/checkout/return)
   - Billing calculation
   - Invoice generation
   - Reports and analytics

4. **Shop App - Polish & Testing** (Week 16)
   - Error handling
   - Permission enforcement
   - Cross-role testing
   - Integration testing with Admin app

---

### Phase 3: Integration & Production Readiness (Weeks 17-20)

1. **Backend Hardening** (Week 17)
   - Security rules audit
   - Cloud Functions optimization
   - Cost monitoring setup
   - Backup procedures
   - Performance testing

2. **Cross-App Integration** (Week 18)
   - Shop creation → Owner setup flow
   - Real-time data consistency
   - Quota enforcement
   - Feature flag synchronization
   - Multi-shop testing

3. **Migration & Data Import** (Week 19)
   - Laravel data export
   - Firebase data import
   - Legacy ID mapping
   - Invoice/tag compatibility
   - Reconciliation reports

4. **Production Launch** (Week 20)
   - Final security audit
   - Load testing
   - App store preparation
   - Documentation finalization
   - Staged rollout plan

---

## Technology Stack

### Frontend (Both Apps)
- **Framework:** Flutter 3.x (Dart 3.x)
- **State Management:** Riverpod 2.x
- **Navigation:** GoRouter 13.x
- **UI Components:** Material Design 3
- **Local Storage:** Shared Preferences, Secure Storage
- **Image Handling:** Cached Network Image, Image Picker
- **PDF Generation:** pdf + printing packages
- **QR Codes:** qr_flutter, mobile_scanner

### Backend (Shared)
- **Authentication:** Firebase Authentication (email/password)
- **Database:** Cloud Firestore (Standard edition)
- **Functions:** Cloud Functions for Firebase (Node.js/TypeScript)
- **Storage:** Cloud Storage for Firebase
- **Security:** App Check with reCAPTCHA Enterprise
- **Monitoring:** Firebase Crashlytics, Performance Monitoring

### Development Tools
- **Version Control:** Git
- **CI/CD:** Firebase App Distribution, GitHub Actions
- **Testing:** Flutter test framework, Integration tests
- **Code Quality:** flutter_lints, dart analyzer

---

## Theme System Specifications

### Color Palettes

#### Light Theme
```dart
Primary Colors:
- Primary Blue: #0D6EFD (Bright blue for primary actions)
- Secondary Gray: #6C757D (Neutral gray for secondary elements)
- Background: #F6F7F9 (Light gray background)
- Surface: #FFFFFF (White cards/surfaces)
- Surface Variant: #F1F3F5 (Inset panels)

Text Colors:
- Primary Text: #1F2329 (Near black)
- Secondary Text: #6B7280 (Medium gray)
- Disabled Text: #9AA1AB (Light gray)

Semantic Colors:
- Success: #10B981 (Green)
- Warning: #F59E0B (Amber)
- Error: #EF4444 (Red)
- Info: #3B82F6 (Blue)
```

#### Dark Theme
```dart
Primary Colors:
- Primary Blue: #3B82F6 (Softer blue for dark mode)
- Secondary Gray: #6C757D (Same neutral gray)
- Background: #0F1115 (Very dark background)
- Surface: #171A21 (Dark cards/surfaces)
- Surface Variant: #1F242D (Darker inset panels)

Text Colors:
- Primary Text: #E6E8EB (Off-white)
- Secondary Text: #9AA1AB (Medium gray)
- Disabled Text: #6B7280 (Darker gray)

Semantic Colors:
- Success: #34D399 (Lighter green)
- Warning: #FBBF24 (Lighter amber)
- Error: #F87171 (Lighter red)
- Info: #60A5FA (Lighter blue)
```

### Typography Scale
```dart
Display Large: 57sp, Bold
Display Medium: 45sp, Bold
Display Small: 36sp, Bold
Headline Large: 32sp, SemiBold
Headline Medium: 28sp, SemiBold
Headline Small: 24sp, SemiBold
Title Large: 22sp, Medium
Title Medium: 16sp, Medium
Title Small: 14sp, Medium
Body Large: 16sp, Regular
Body Medium: 14sp, Regular
Body Small: 12sp, Regular
Label Large: 14sp, Medium
Label Medium: 12sp, Medium
Label Small: 11sp, Medium
```

### Component Styling
- **Buttons:** 8px border radius, 48px minimum height
- **Cards:** 12px border radius, subtle shadow
- **Text Fields:** 8px border radius, outlined style
- **Chips/Badges:** 16px border radius, compact padding
- **Bottom Navigation:** 56px height, labeled icons
- **App Bar:** 64px height, elevation 0 or 1

---

## State Management Architecture

### Riverpod Provider Structure

```dart
// Authentication State
authStateProvider          → Stream<User?>
currentUserProvider        → AsyncValue<UserProfile>
authRepositoryProvider     → AuthRepository

// Theme State  
themeNotifierProvider      → ThemeMode (light/dark/system)

// Super Admin Providers
platformStatsProvider      → AsyncValue<PlatformStats>
shopsListProvider          → AsyncValue<List<Shop>>
shopDetailProvider(id)     → AsyncValue<ShopDetail>
usersListProvider          → AsyncValue<List<User>>

// Shop App Providers  
shopDashboardProvider      → AsyncValue<ShopDashboard>
toolsListProvider          → AsyncValue<List<Tool>>
customersListProvider      → AsyncValue<List<Customer>>
rentalsListProvider        → AsyncValue<List<Rental>>
reportsProvider            → AsyncValue<Reports>

// UI State Providers
navigationIndexProvider    → int (current tab)
searchQueryProvider        → String
filterStateProvider        → FilterState
loadingStateProvider(key)  → bool
```

### Loading States Pattern

**Three-State Loading:**
```dart
sealed class LoadingState<T> {
  const LoadingState();
}

class LoadingInitial<T> extends LoadingState<T> {}
class LoadingInProgress<T> extends LoadingState<T> {}
class LoadingSuccess<T> extends LoadingState<T> {
  final T data;
  const LoadingSuccess(this.data);
}
class LoadingError<T> extends LoadingState<T> {
  final String message;
  final VoidCallback? retry;
  const LoadingError(this.message, {this.retry});
}
```

**UI Implementation:**
```dart
// Always show:
// - Skeleton screens for initial loads
// - Shimmer effects for list items
// - Progress indicators for actions
// - Error states with retry buttons
// - Empty states with helpful CTAs
```

---

## Firebase Architecture

### Authentication Strategy
```
1. Email/password provider only (no SMS to avoid costs)
2. Email verification optional (admin-provisioned accounts)
3. Custom claims for role + shopId (cached, revalidated server-side)
4. 30-day max session with remember-me
5. Revocation checks on protected operations
```

### Firestore Collections

```
users/{uid}
  - role: string
  - shopId: string | null
  - active: bool
  - email: string
  - displayName: string
  - lastLogin: timestamp
  - createdAt: timestamp

shops/{shopId}
  - name: string
  - slug: string (unique)
  - plan: string
  - maxUsers: int
  - maxTools: int
  - features: string[]
  - active: bool
  - branding: map
  
shops/{shopId}/tools/{toolId}
  - name, category, rate, status
  - openRentalId: string | null
  - images: string[]
  
shops/{shopId}/rentals/{rentalId}
  - customerId, toolId, processorId
  - status: Pending | Active | Overdue | Returned
  - checkout, due, returned: timestamps
  - pricing: map (rate, deposit, discount, lateFee, total)
  
shops/{shopId}/stats/current
  - toolCounts: map
  - rentalCounts: map
  - revenue: int (cents)
```

### Cloud Functions (Callable)

```typescript
// Authentication & Session
- validateSession(uid) → UserSession
- refreshPermissions(uid) → Permissions

// Super Admin Operations
- createShop(shopData) → Shop
- updateShop(shopId, updates) → Shop
- deleteShop(shopId) → void
- createUser(userData) → User
- updateUser(uid, updates) → User
- deleteUser(uid) → void
- getPlatformStats() → PlatformStats
- inspectShop(shopId) → ShopInspection

// Shop Operations
- createTool(shopId, toolData) → Tool
- updateTool(toolId, updates) → Tool
- deleteTool(toolId) → void
- createRental(rentalData) → Rental
- pickupBooking(rentalId) → Rental
- returnRental(rentalId, returnData) → RentalWithInvoice
- generateInvoice(rentalId) → InvoiceData
- getShopReports(shopId, dateRange) → Reports
```

---

## Code Organization

### Project Structure (Both Apps)

```
lib/
├── main.dart                          # App entry point
├── app.dart                           # Root widget with theme/routing
│
├── core/
│   ├── constants/
│   │   ├── app_constants.dart        # App-wide constants
│   │   ├── firebase_constants.dart   # Collection/field names
│   │   └── route_constants.dart      # Route paths
│   ├── theme/
│   │   ├── app_theme.dart            # Theme definitions
│   │   ├── colors.dart               # Color palette
│   │   └── text_styles.dart          # Typography
│   ├── utils/
│   │   ├── validators.dart           # Form validators
│   │   ├── formatters.dart           # Date/money formatters
│   │   └── extensions.dart           # Dart extensions
│   └── errors/
│       ├── exceptions.dart           # Custom exceptions
│       └── failure.dart              # Error handling
│
├── features/
│   ├── auth/
│   │   ├── data/
│   │   │   ├── models/              # User, Credentials models
│   │   │   ├── repositories/        # AuthRepository
│   │   │   └── datasources/         # Firebase Auth datasource
│   │   ├── domain/
│   │   │   ├── entities/            # User entity
│   │   │   └── usecases/            # SignIn, SignOut usecases
│   │   └── presentation/
│   │       ├── providers/           # Auth providers
│   │       ├── screens/             # Login, ForgotPassword screens
│   │       └── widgets/             # Auth-specific widgets
│   │
│   ├── dashboard/
│   ├── shops/
│   ├── users/
│   ├── tools/
│   ├── rentals/
│   └── [other features...]
│
├── shared/
│   ├── widgets/
│   │   ├── buttons/
│   │   │   ├── primary_button.dart
│   │   │   ├── secondary_button.dart
│   │   │   └── icon_button.dart
│   │   ├── cards/
│   │   │   ├── metric_card.dart
│   │   │   ├── list_card.dart
│   │   │   └── empty_state_card.dart
│   │   ├── inputs/
│   │   │   ├── text_field.dart
│   │   │   ├── dropdown.dart
│   │   │   └── date_picker.dart
│   │   ├── loading/
│   │   │   ├── skeleton_loader.dart
│   │   │   ├── shimmer_effect.dart
│   │   │   └── progress_indicator.dart
│   │   └── feedback/
│   │       ├── snackbar.dart
│   │       ├── dialog.dart
│   │       └── error_view.dart
│   └── providers/
│       ├── theme_provider.dart
│       └── navigation_provider.dart
│
└── routing/
    ├── app_router.dart               # GoRouter configuration
    └── route_guards.dart             # Auth/permission guards
```

---

## Quality Assurance Standards

### Code Quality
- ✅ Flutter analyze with zero warnings
- ✅ 90%+ code coverage on business logic
- ✅ All widgets have keys for testing
- ✅ Proper error handling in all async operations
- ✅ Logging for debugging (remove in production)

### UI/UX Standards
- ✅ All buttons have minimum 48x48 touch targets
- ✅ All images have loading placeholders
- ✅ All forms have validation feedback
- ✅ All actions have loading states
- ✅ All errors have retry actions
- ✅ All empty states have helpful CTAs
- ✅ All lists have pull-to-refresh
- ✅ All navigation has proper back stack

### Performance Standards
- ✅ App launch < 2 seconds
- ✅ Screen transitions < 300ms
- ✅ List scrolling at 60fps
- ✅ Image loading with caching
- ✅ Pagination for lists > 20 items
- ✅ Debounced search (300ms)

### Security Standards
- ✅ App Check enabled in production
- ✅ No hardcoded credentials
- ✅ Secure storage for tokens
- ✅ HTTPS only for all requests
- ✅ Permission checks on all operations
- ✅ Input sanitization on all forms

---

## Testing Strategy

### Unit Tests (60% of tests)
- Providers and state management
- Repositories and data sources
- Use cases and business logic
- Utilities and validators
- Models and entities

### Widget Tests (30% of tests)
- Individual widgets
- Form validation
- Loading states
- Error states
- Theme switching

### Integration Tests (10% of tests)
- Complete user flows
- Cross-screen navigation
- Firebase operations
- Authentication flows
- Permission enforcement

---

## Risk Mitigation

### Technical Risks

| Risk | Impact | Mitigation |
|------|--------|------------|
| Firebase costs exceed budget | High | Implement cost monitoring, pagination, caching |
| Data migration failures | High | Rehearse on copies, atomic operations, rollback plan |
| Concurrent rental conflicts | Medium | Firestore transactions, optimistic locking |
| App rejection by stores | Medium | Follow guidelines, pre-review checklists |
| Poor offline experience | Low | Clear connectivity states, local caching |

### Business Risks

| Risk | Impact | Mitigation |
|------|--------|------------|
| Unclear requirements | High | Weekly stakeholder reviews, decision log |
| Feature creep | Medium | Strict MVP scope, deferred feature list |
| User adoption resistance | Medium | Training materials, gradual rollout |
| Legacy data inconsistencies | Medium | Validation reports, manual review process |

---

## Deployment Strategy

### Development Environment
- Firebase project: `toolrent-dev`
- App IDs: `com.toolrent.admin.dev`, `com.toolrent.shop.dev`
- TestFlight (iOS) / Internal Testing (Android)
- Weekly builds for stakeholder review

### Staging Environment
- Firebase project: `toolrent-staging`
- App IDs: `com.toolrent.admin.staging`, `com.toolrent.shop.staging`
- Beta Testing groups
- Pre-production data

### Production Environment
- Firebase project: `toolrent-prod`
- App IDs: `com.toolrent.admin`, `com.toolrent.shop`
- Phased rollout (10% → 50% → 100%)
- Monitoring and alerts

---

## Success Metrics

### Phase 1 (Super Admin App)
- ✅ All Super Admin screens functional
- ✅ Shop CRUD operations working
- ✅ User management complete
- ✅ Zero critical bugs in testing
- ✅ <100ms Firebase operation latency

### Phase 2 (Shop App)
- ✅ All 4 roles properly isolated
- ✅ Complete rental workflow
- ✅ Invoice generation working
- ✅ Reports displaying correctly
- ✅ All QA tests passing

### Phase 3 (Production)
- ✅ Successful data migration
- ✅ 99.9% uptime in first month
- ✅ <$50 monthly Firebase costs
- ✅ Zero data loss incidents
- ✅ Positive user feedback

---

## Communication Plan

### Weekly Cadence
- **Monday:** Sprint planning, blocker review
- **Wednesday:** Mid-sprint check-in, demo ready features
- **Friday:** Sprint review, next week preview

### Documentation
- Maintain decision log for all Section 9 decisions
- Update Firebase cost dashboard weekly
- Document all API changes
- Keep UI component library updated

### Stakeholder Updates
- Bi-weekly progress reports
- Monthly demos with all stakeholders
- Immediate escalation of blockers
- Final sign-off before production

---

## Next Steps

1. **Review and approve this master plan**
2. **Make decisions on Section 9 open items** (currency, timezone, retention)
3. **Set up Firebase projects** (dev, staging, prod)
4. **Begin Super Admin App Phase 1** → See `SUPER_ADMIN_APP_PLAN.md`
5. **Weekly progress tracking** against this timeline

---

## Related Documents

- **Requirements:** `MOBILE_REQUIREMENTS.md` - Complete functional specification
- **Super Admin Plan:** `SUPER_ADMIN_APP_PLAN.md` - Detailed Phase 1 implementation
- **Shop App Plan:** `SHOP_APP_PLAN.md` - Detailed Phase 2 implementation

---

**Document Version:** 1.0  
**Last Updated:** December 21, 2026  
**Status:** Ready for Review
