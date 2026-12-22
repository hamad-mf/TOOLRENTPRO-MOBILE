# ToolRent Shop App

Shop-owner/staff app for ToolRent Pro. Package `com.toolrent.shop`,
Android only for now. Same Firebase project as the Admin app
(`toolrent-pro`), same design/theme, Riverpod + Material 3.

## Phase 2 (staff management)

- More → Staff (shop owner only): live staff list from Firestore
  (owner first, search, role + Active/Disabled badges, usage
  `currentUsersCount / maxUsers` header; Add disabled when full)
- Add staff (Manager / Counter Staff / Floor Staff only), edit
  name + role, disable/enable, delete, send password reset —
  all writes go through the ToolRent server
  (`https://toolrent-server.onrender.com`, see
  `lib/features/staff/data/staff_server_client.dart`) with the
  owner's Firebase ID token; staff set their own password from
  the emailed link
- Self-protection: owner cannot change own role, disable or
  delete self (server enforces the same)

### ⚠️ One-time: publish updated Firestore rules

The staff list needs the owner to read their shop's user profiles.
That rule change is in `toolrent-admin/firestore.rules` in this PR.
After merging, publish it once — either:

- Firebase console → Firestore Database → Rules → paste the full
  contents of `toolrent-admin/firestore.rules` → Publish, or
- from repo root: `firebase deploy --only firestore:rules --project toolrent-pro`
  (run inside `toolrent-admin/` if the CLI cannot find the rules file)

Without this, the Staff screen shows "Could not load staff".

### Phase 2 test checklist (Hamad)

```
git pull
cd toolrent-shop
flutter pub get
flutter run
```

1. Publish the rules (above) if not done yet.
2. Login with the test shop admin → More → Staff. You should see
   yourself with a "You" badge and the usage count.
3. Add Staff with your own `+test` email (e.g.
   `yourname+staff@gmail.com`), role Counter Staff. Check the
   set-password email arrives; usage count goes up by 1.
4. Edit that staff member's role to Manager; disable, then enable.
5. Send password reset; check the email arrives.
6. Delete the test staff; usage count goes back down.

## Phase 1

- Email/password login, forgot password, logout, persistent session
- Auth gate: denies missing profile, deactivated account, super
  admin (use Admin app), unknown role, unassigned account, and
  suspended/missing shop — each with a clear reason + sign out
- Maintenance-mode banner from `settings/platform` (never blocks)
- Dashboard: live counters (tools available/rented/maintenance,
  customers, active rentals) via Firestore count aggregation;
  new shops show honest zeros; floor staff get a tools-only view
- Bottom navigation driven by per-shop feature switches + role
- Tools/Customers/Rentals/Reports/My Shop are labelled
  placeholders until their phases (3 tools, 4 rentals,
  5 reports/PDF); Staff landed in Phase 2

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
- `lib/features/staff/` — staff list/form + ToolRent server client
- Feature labels in Firestore (`Tools Inventory`, `Rentals &
  Returns`, …) must stay in sync with toolrent-admin ShopFeature.
- Currency is ₹ (`lib/core/utils/currency.dart`).
