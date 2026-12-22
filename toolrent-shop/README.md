# ToolRent Shop App

Shop-owner/staff app for ToolRent Pro. Package `com.toolrent.shop`,
Android only for now. Same Firebase project as the Admin app
(`toolrent-pro`), same design/theme, Riverpod + Material 3.

## Phase 1 (this code)

- Email/password login, forgot password, logout, persistent session
- Auth gate: denies missing profile, deactivated account, super
  admin (use Admin app), unknown role, unassigned account, and
  suspended/missing shop — each with a clear reason + sign out
- Maintenance-mode banner from `settings/platform` (never blocks)
- Dashboard: live counters (tools available/rented/maintenance,
  customers, active rentals) via Firestore count aggregation;
  new shops show honest zeros; floor staff get a tools-only view
- Bottom navigation driven by per-shop feature switches + role
- Tools/Customers/Rentals/Staff/Reports/My Shop are labelled
  placeholders until their phases (2 staff, 3 tools, 4 rentals,
  5 reports/PDF)

## One-time setup after merging (Hamad)

From repo root:

```
git pull
cd toolrent-shop
flutterfire configure --project=toolrent-pro
```

- Select **Android only** when asked. This registers
  `com.toolrent.shop` in project `toolrent-pro`, regenerates
  `lib/firebase_options.dart` (replacing the placeholder) and
  creates `android/app/google-services.json`. It may also edit
  the Android gradle files to apply the google-services plugin —
  if it does not, uncomment the marked line in
  `android/app/build.gradle.kts`.
- If `flutterfire` is not recognised:
  `dart pub global run flutterfire_cli:flutterfire configure --project=toolrent-pro`

Then:

```
flutter pub get
flutter run
```

Login with the test shop admin created from the Admin app
(e.g. testshopadmin). You should land on the dashboard with your
test shop name, zero counters, and tabs matching the features
enabled for that shop in the Admin app.

Finally commit the generated config (check `git status` first):

```
git add lib/firebase_options.dart android/app/google-services.json android/app/build.gradle.kts android/settings.gradle.kts
git commit -m "chore: add Firebase config for toolrent shop app"
git push
```

Never commit any service-account key JSON. The shop app holds no
keys; staff management goes through the ToolRent server
(`toolrent-server/`, Phase 2).

## Architecture

- `lib/features/auth/domain/` — AppUser, Shop, ShopSession,
  pure gate/nav logic (unit-tested)
- `lib/features/auth/data/` — Firebase auth + Firestore streams
- `lib/features/dashboard/` — shell, dashboard, More, placeholders
- Feature labels in Firestore (`Tools Inventory`, `Rentals &
  Returns`, …) must stay in sync with toolrent-admin ShopFeature.
- Currency is ₹ (`lib/core/utils/currency.dart`).
