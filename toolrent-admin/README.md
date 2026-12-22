# ToolRent Pro Admin

> **Shop contact (2026-12-22):** creating/editing a shop now
> requires a **mobile number** (Indian format, `+91`/spaces OK)
> and takes an optional **email**, stored as `phone` /
> `phoneNormalized` / `email` on `shops/{id}`. Both appear on
> the shop's customer invoices and in the Shop app's My Shop
> screen. Shops created before this field existed show a
> **No mobile** warning badge in the list/detail, and the edit
> form will not save until a mobile is added. Tap a contact row
> on the shop detail screen to copy it.

Super Admin application for the ToolRent Pro platform. This Flutter app enables platform administrators to manage shops, users, and global settings.

## Project Status

✅ **Phase 1 - Week 1: Foundation Complete**
- Flutter project created and configured
- Project structure established
- Theme system implemented (Blue + Black/White with Light/Dark modes)
- State management setup (Riverpod)
- All dependencies installed

## Architecture

This app follows a clean architecture pattern with feature-based organization:

```
lib/
├── core/              # Core app functionality
│   ├── constants/     # App-wide constants
│   ├── theme/         # Theme system (✅ Complete)
│   ├── utils/         # Utilities and helpers
│   └── errors/        # Error handling
├── features/          # Feature modules
│   ├── auth/          # Authentication
│   ├── dashboard/     # Platform dashboard
│   ├── shops/         # Shop management
│   ├── users/         # User management
│   └── settings/      # Global settings
├── shared/            # Shared widgets and providers
│   ├── widgets/       # Reusable UI components
│   └── providers/     # Shared providers (✅ Theme provider complete)
└── routing/           # Navigation configuration
```

## Theme System

### Color Palette

**Light Theme:**
- Primary: `#0D6EFD` (Bright Blue)
- Background: `#F6F7F9` (Light Gray)
- Surface: `#FFFFFF` (White)
- Text Primary: `#1F2329` (Near Black)

**Dark Theme:**
- Primary: `#3B82F6` (Softer Blue)
- Background: `#0F1115` (Very Dark)
- Surface: `#171A21` (Dark Surface)
- Text Primary: `#E6E8EB` (Off-White)

### Theme Switching

The app supports three theme modes:
- **Light**: Always use light theme
- **Dark**: Always use dark theme
- **System**: Follow device theme preference

Theme preference is persisted locally and survives app restarts.

## Dependencies

### State Management
- `flutter_riverpod`: ^2.5.1
- `riverpod_annotation`: ^2.3.5
- `riverpod_generator`: ^2.3.11

### Navigation
- `go_router`: ^13.2.0

### Firebase (To be configured)
- `firebase_core`: ^2.27.0
- `firebase_auth`: ^4.17.8
- `cloud_firestore`: ^4.15.8
- `cloud_functions`: ^4.6.8
- `firebase_storage`: ^11.6.9
- `firebase_app_check`: ^0.2.1+16

### UI & Charts
- `fl_chart`: ^0.66.2
- `shimmer`: ^3.0.0
- `cached_network_image`: ^3.3.1

### Utilities
- `intl`: ^0.19.0
- `shared_preferences`: ^2.2.2
- `flutter_secure_storage`: ^9.0.0
- `logger`: ^2.0.2+1

## Development Setup

### Prerequisites
- Flutter SDK 3.x
- Dart SDK 3.2+
- Android Studio / VS Code with Flutter extension
- Git

### Installation

1. Clone the repository
2. Navigate to project directory:
   ```bash
   cd toolrent-admin
   ```
3. Install dependencies:
   ```bash
   flutter pub get
   ```
4. Run the app:
   ```bash
   flutter run
   ```

### Code Analysis

```bash
flutter analyze
```

### Testing

```bash
flutter test
```

## Next Steps

According to `SUPER_ADMIN_APP_PLAN.md`:

**Week 1 (Remaining):**
- [ ] Firebase project setup
- [ ] Configure Firestore collections
- [ ] Deploy initial Cloud Functions
- [ ] Set up App Check

**Week 2:**
- [ ] Complete UI component library
- [ ] Authentication module implementation
- [ ] Login screen
- [ ] Password recovery flow

**Week 3-4:**
- [ ] Platform dashboard
- [ ] Shop management (CRUD)

## Related Documentation

- **Master Plan**: `../MASTER_DEVELOPMENT_PLAN.md`
- **Super Admin Plan**: `../SUPER_ADMIN_APP_PLAN.md`
- **Requirements**: `../MOBILE_REQUIREMENTS.md`

## Configuration Files

### Package ID
- **Android**: `com.toolrent.admin`
- **iOS**: `com.toolrent.admin`
- **Organization**: `com.toolrent`

### Build Configuration

**Debug:**
- Application name: ToolRent Pro Admin (Debug)
- Package suffix: `.dev`

**Release:**
- Application name: ToolRent Pro Admin
- Package: `com.toolrent.admin`

## Code Style

This project follows the official Flutter style guide and uses `flutter_lints` for static analysis.

### Key Conventions
- Use `const` constructors where possible
- Prefer `final` over `var`
- Use meaningful variable names
- Document public APIs
- Keep widgets small and focused
- Extract reusable widgets to `shared/widgets/`

## License

Proprietary - ToolRent Pro Platform

---

**Last Updated:** December 21, 2026  
**Version:** 1.0.0+1  
**Flutter Version:** 3.x  
**Status:** Foundation Phase Complete ✅

## Maintenance mode

Settings → Maintenance Mode hard-blocks the
Shop app for all shop users. Turning it ON requires typing
`TURN ON MAINTENANCE MODE` exactly and applies immediately
(not via Save Changes); turning OFF needs a simple confirm.
Saving platform identity fields never changes the maintenance
flag.

## Shop App Update (force update)

Settings → Version Management sets the latest released Shop app
version (pubspec format, e.g. `1.0.0+1`) and the update link
(usually the Play Store link), stored as
`settings/platform.shopAppVersion` / `shopAppUpdateUrl` and
saved with that screen's own **Save** button (saving never
changes the maintenance flag or platform identity). Shop installs older than the stored
version are blocked by a non-closable update popup —
**Update** opens the link, **Exit** closes the app. Empty
version disables the check; saving a version without a link
warns first because the popup's Update button would be
disabled.

Release workflow: bump `version:` in
`toolrent-shop/pubspec.yaml`, release to the Play Store,
wait until it is live, and only then set the stored version
here. ⚠️ Setting it higher than the version available on
the Play Store locks every shop user out. Full detail and
test checklist: `toolrent-shop/README.md` → Force update.

## Settings screens

Settings is a menu; each item opens its own screen with its
own Save/actions and only ever writes its own fields:
Platform Identity, Version Management, Maintenance Mode,
Service Account Key, and Send Notifications.

## Send Notifications (push)

Settings → Send Notifications sends a custom push
notification to all active shops or selected shops. The app
posts to the ToolRent server (`POST /notifications/send`,
super-admin ID token); the server sends via Firebase Cloud
Messaging to the device tokens the Shop app registers under
`shops/{shopId}/devices`. No FCM credentials live in this
app. A shop only receives pushes after someone there has
opened the updated Shop app once and allowed notifications —
the result dialog reports target shops / devices / sent /
failed, and says so plainly when no devices are registered
yet. Server-side setup and failure checks:
`toolrent-server/README.md` → Push notifications.

## Subscription payment tracking

Shops → tap a shop → **Subscription** card. Set the monthly
**due day** (1-31, or Disabled) and Save; mark the current
month **Paid/Unpaid** with one tap, and fix any of the last
6 months in the history list. Stored on the shop document as
`subscriptionDueDay` (null = disabled) and
`subscriptionPaidMonths` (`["2026-12", ...]`). No amount is
stored or shown anywhere.

What the shop sees while a month is unpaid: reminder banner
on the Shop app home from 5 days before the due date, an
overdue banner during 3 grace days after it, and from
due + 4 (e.g. due 2nd → blocked from the 6th) a full
Payment Due screen blocks the app until you mark that month
paid — marking paid unblocks them live, no restart. A
previous month left unpaid keeps blocking. Due day 31 clamps
to the month's last day (28/29 Feb). Disabled = no banner,
no block. The shop list shows a Paid/Unpaid chip per shop.
