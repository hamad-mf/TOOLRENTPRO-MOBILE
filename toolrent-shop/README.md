# ToolRent Shop App

Shop-owner/staff app for ToolRent Pro. Package `com.toolrent.shop`,
Android only for now. Same Firebase project as the Admin app
(`toolrent-pro`), same design/theme, Riverpod + Material 3.

## App logo / launcher icon (2026-12-22)

Approved logo: white crossed wrench + hammer + gear on brand
blue `#0361EB` (sampled from the old logo). Shown in-app on
the login screen and My Shop header, decoded at runtime from
`assets/logo.png.b64` (base64 so the repo stays text-only,
same pattern as the PDF fonts).

Launcher icons are binary PNGs, so they are generated locally
once and committed by Hamad:

```
cd toolrent-shop
flutter pub get
dart run tool/generate_icons.dart
git add android/app/src/main/res
git commit -m "chore: generated launcher icons"
git push
```

That writes legacy `ic_launcher.png` (48-192, full-bleed),
`ic_launcher_round.png`, and adaptive
`ic_launcher_foreground.png` (108-432, tools in the safe zone)
for every density. The adaptive XML
(`mipmap-anydpi-v26/`) and `#0361EB` background
(`values/ic_launcher_background.xml`) are already in the repo,
and the manifest points at `@mipmap/ic_launcher` +
`@mipmap/ic_launcher_round`. The notification small icon is
unchanged (`@drawable/ic_launcher`). If the home-screen icon
looks stale after installing, uninstall/reinstall the app —
launchers cache icons.

## Shop contact + report PDF export (2026-12-22)

- **Shop contact**: the Admin app now requires a shop **mobile
  number** (email optional) when creating/editing a shop, stored
  as `phone` / `phoneNormalized` / `email` on `shops/{id}`.
  Shops created before this show a "No mobile" warning in the
  Admin app until edited. In this app: **My Shop** shows the
  contact (tap to call/mail), and the **invoice header** prints
  shop name + mobile + email (omitted gracefully when unset).
- **Report PDF export** (Reports screen, owner + manager):
  **Export PDF** (print/save) and **Share PDF** buttons ask for
  the range first — Today / 7 days / 30 days / This month
  (default: the period selected on screen) or a **custom date
  range** (both end days fully included). The PDF is multi-page
  landscape: shop name + mobile + email, period, summary
  (collected, billed, rentals started, returns, active, overdue,
  pending balance, utilization), top tools, and a rentals table
  (#, customer, tool, start, due/returned, status, total, paid,
  balance) with a totals row. File name
  `toolrent-report-YYYYMMDD-YYYYMMDD.pdf`. Same embedded Noto
  fonts as the invoice (shared loader in `lib/core/pdf/`).
- No Firestore rules or server change; no new packages.

### Test checklist (Hamad)

1. Merge the PR, `git pull` at the repo root.
2. Admin app (`cd toolrent-admin`, `flutter pub get`,
   `flutter run`): shops list shows **No mobile** on the test
   shop → Edit → add mobile (required) + email (optional) →
   Save. Try saving with an empty/invalid mobile — blocked.
3. Shop app (`cd toolrent-shop`, `flutter pub get`,
   `flutter run`): My Shop shows the mobile/email; open rental
   #000001 → Share Invoice → header shows shop mobile + email.
4. More → Reports → **Share PDF** → pick **Custom range** around
   the test rental → check summary (Collected/Billed ₹750),
   rentals table and totals row in the PDF. Try **Export PDF**
   with the 30 days preset too.

## Phase 5 (reports + PDF invoice + My Shop, deposit removed)

- **Deposit removed (Hamad, 2026-12-22)**: checkout/detail/return
  no longer have a deposit field — only **Advance**, adjusted in
  the final bill. The app stops writing `deposit`; old rental
  documents keep the field and it is ignored.
- **Reports** (More → Reports; feature `Reports`; owner + manager
  only): period selector Today / 7 days / 30 days / This month.
  Collected (payments by payment date), Billed (returned rentals'
  total), rentals started, returns, active now, overdue now,
  pending balance total, utilization % (rented/total tools),
  30-day collected bar chart, top 5 tools + customers, overdue
  list and pending balances (tap → rental detail). Computed
  client-side from the live rentals/tools streams; no new data.
- **PDF invoice** (feature `PDF Invoicing`; OFF hides the buttons):
  rental detail → **Share Invoice** (system share sheet, e.g.
  WhatsApp) or **Print / Save PDF**. Returned rentals get a
  "Rental Invoice"; active/booked get a clearly labelled
  "Rental Estimate". Shop name/system name, invoice #, customer,
  tool/serial, dates, billed days, rate/discount/other charges,
  total/paid/balance, payments list, support footer. File name
  `invoice-000001.pdf`. Amounts print with the **₹** glyph: the
  app embeds subsetted Noto Sans regular/bold + Noto Sans
  Malayalam fallback (SIL OFL 1.1) under `assets/fonts/` as
  base64 text (~260 KB, decoded at runtime) because the pdf
  package's built-in Helvetica has no Unicode support and failed
  generation on ₹/•/—/Malayalam names. Packages pinned for
  Dart 3.11: `pdf >=3.11.0 <3.13.0` (resolves 3.12.0) and
  `printing >=5.13.0 <5.15.0` (resolves 5.14.3), plus an
  `image <4.11.0` override (image 4.11 needs a newer `archive`
  than pdf 3.12 allows and fails to compile).
- **My Shop** (More → My Shop; all roles, read-only): shop
  name/slug/system name/status, users + tools usage vs limits
  with progress bars, every feature chip on/off, your account +
  role, support email (tap to mail), app version, maintenance
  banner when ON. Limits/features change only from the Admin app.
- No Firestore rules or server change.

### Phase 5 test checklist (Hamad)

1. Merge the PR, `git pull` at the repo root.
2. Admin app: **Reports** and **PDF Invoicing** features ON for
   the test shop.
3. `cd toolrent-shop`, `flutter pub get`, `flutter run`, log in
   as test shop admin.
4. More → Reports: with the Phase 4b test rental, 30 days should
   show Collected ₹750 (₹50 advance + ₹700 at return) and Billed
   ₹750; switch Today/7 days/This month and sanity-check.
5. Rentals → open the returned rental → **Share Invoice** → send
   to yourself on WhatsApp; check shop name, #000001, 3 days,
   ₹750 total, ₹0 balance. Try **Print / Save PDF** too.
6. More → My Shop: usage counts, feature chips, support email.
7. New checkout: confirm there is **no Deposit field**, only
   Advance. Counter staff: no Reports entry; floor staff: no
   Reports, no invoice buttons.

## Phase 4b (rentals & returns + customer simplification)

- **Customer simplification (Hamad, 2026-12-22)**: ID proof is
  removed completely — no ID type/number in form, list or detail,
  and the app stops writing those fields (old documents keep them,
  ignored). Customer = **name + mobile required**; email, address
  and notes are optional. The dashboard Customers card is hidden
  when the Customers feature is OFF.
- **Rentals tab** (feature `Rentals & Returns`; floor staff never
  see it): live list with Active / Overdue / Booked / Returned /
  All filters, search by customer/tool/number/phone, summary
  header (active, overdue, ₹ to collect), due + balance badges.
  Overdue is derived (active + past due), never stored.
- **Checkout**: pick an Available tool (search) and a customer
  (search active customers, or **Add Customer popup — name +
  mobile only**, duplicate-phone checked, auto-selected). The
  popup and picker work **even when the Customers feature is OFF**
  (the switch hides the Customers tab/register/history, not the
  ability to rent). Start date today/past = active rental (tool →
  Rented); future start = booking (tool → Reserved). Backdated
  starts are allowed for forgotten entries. Daily rate prefilled
  from the tool and editable, deposit, advance, discount
  (owner/manager only — counter staff don't see the field), notes,
  live estimate. Also reachable from tool detail → **Rent Out**.
- **Money rules**: billed days = calendar days between start and
  end dates, minimum 1 (same-day return = 1 day, today→tomorrow =
  1). Charge = days × rate − discount + other charges, floor ₹0,
  rounded to paise. (Deposit was removed in Phase 5 — advance
  only.) Balance = charge − paid,
  floor ₹0; collecting more than the balance is blocked.
- **Detail**: snapshots, dates, money summary, payments list,
  Call/WhatsApp customer. Actions by status/role: **Return Tool**
  (active), **Check Out Booking** (booked → active; past due date
  resets to tomorrow), **Cancel** (booking: owner/manager/counter;
  active: owner/manager only; tool → Available), **Record
  Payment** whenever a balance is open (partial allowed).
- **Return**: date/time (now default, editable), other charges
  (damage etc.), amount collected now (prefilled with the balance,
  edit down for partial), tool next status Available/Maintenance
  + condition, live bill summary before confirming.
- **Data**: `shops/{shopId}/rentals` with customer/tool snapshots,
  sequential `rentalNumber` (#000001) from a transactional counter
  at `shops/{shopId}/counters/rentals`, embedded `payments[]`.
  Checkout/return/cancel/payment are Firestore transactions (tool
  availability re-verified — no double-rent). **No rules change
  needed**: published rules already let shop members read/write
  all shop subcollections. No server change.
- Dashboard shows Recent Rentals (latest 5) + overdue badge;
  customer detail history/totals/outstanding are computed live
  from rentals.

### Phase 4b test checklist (Hamad)

```
git pull
cd toolrent-shop
flutter pub get
flutter run
```

1. Admin app: **Rentals & Returns** feature ON for the test shop
   (Customers can stay ON for the first tests). Login as test
   shop admin.
2. Rentals tab → New Rental → pick an Available tool → pick an
   existing customer → rate prefilled, add deposit + advance →
   Rent Out Tool. Rental #000001 appears under Active; the tool
   is now Rented in Tools; dashboard Recent Rentals shows it.
3. New Rental again → pick another tool → customer picker →
   **Add Customer (name + mobile)** → save: customer auto-selected
   → rent out. Try the popup again with the same mobile — blocked,
   naming the existing customer.
4. Open rental #1 → Return Tool → same-day return bills **1 day**
   in the bill summary → collect only part of the balance →
   Confirm. Status Returned, balance badge remains; tool back to
   Available. Open it again → Record Payment for the rest →
   Paid. Try recording more than the balance — blocked.
5. Overdue test: New Rental with **start date 3 days ago, due
   yesterday** → it lands in Active + Overdue filter with an
   "Overdue 1d" badge; dashboard shows the overdue badge.
6. Booking: New Rental with **start date tomorrow** → Booked,
   tool Reserved → open it → Check Out Booking → Active, tool
   Rented. Make another booking and Cancel it → tool Available.
7. Customers OFF test: Admin app → turn **Customers OFF** (keep
   Rentals ON) → shop app: no Customers tab, no dashboard
   Customers card, but checkout customer picker + add-customer
   popup still work. Turn it back ON after.
8. Roles: counter staff can checkout/return/record payment but
   sees no Discount field and cannot cancel an active rental;
   floor staff has no Rentals tab. Customer form/detail/list show
   no ID fields anywhere.

## Phase 4a (customers)

- **Customers** (Customers tab, feature `Customers`; floor staff
  never see it): live list with avatar initials, phone, email,
  Active/Inactive badge; search by
  name/phone/email, All/Active/Inactive filters, count header.
- **Add/edit** (owner/manager/counter staff): name*, phone*
  (Indian mobile, `+91`/spaces accepted, stored normalized),
  email (optional, validated), address, internal notes, active
  toggle. (ID proof fields shipped in 4a were removed in 4b.) A phone already
  registered in the shop is blocked with the existing
  customer's name.
- **Detail**: Call / WhatsApp / copy-phone actions, member
  since, notes, total rentals + outstanding, and live rental
  history (real since Phase 4b).
- **Delete** (owner/manager only, counter staff deactivate
  instead): blocked when rental history exists, with a
  deactivate suggestion. Deactivate/activate is one tap.
- Data: `shops/{shopId}/customers` with `phoneNormalized` for
  duplicate checks. No rules change needed (subcollection
  member access already published) and no server change.

### Phase 4a test checklist (Hamad)

```
git pull
cd toolrent-shop
flutter pub get
flutter run
```

1. Make sure the **Customers** feature is ON for your test shop
   (Admin app → shop → features). Login as test shop admin.
2. Customers tab → Add Customer: name + phone `98765 43210`,
   Save. List shows the customer, count header updates.
3. Add another customer with the same phone in `+91` format —
   blocked, message names the first customer.
4. Open the customer → Call opens the dialer, WhatsApp opens
   the chat, copy icon copies the number. Rental history says
   "No rentals yet" (Phase 4b).
5. Edit the phone, deactivate → badge flips to Inactive and
   the Inactive filter finds them; activate again.
6. Search by partial phone digits. Delete a customer with no
   rentals — gone from the list.
7. Login as floor staff: no Customers tab. As counter staff:
   can add/edit/deactivate, no Delete button.

## Phase 3a (categories + tools + tool photos)

- **Categories** (More → Categories, feature `Categories`): live list
  with icon/color, slug and per-category tool count. Owner/manager
  add/edit/delete; delete is blocked while tools use the category.
- **Tools** (Tools tab, feature `Tools Inventory`): live list with
  photo thumbnail, brand/model, serial, category, daily rate in ₹ and
  status chip; search (name/serial/brand/model/category), status +
  category filters, usage header `currentToolsCount / maxTools`
  (Add disabled when full).
- **Tool form** (owner/manager): name, daily rate ₹, brand, model,
  serial, category dropdown, condition, status, and a photo from
  gallery/camera (resized to max 1280px, quality 75).
- **Tool detail**: photo, all fields, created/updated and
  condition-updated-by/at. Quick actions by role: owner/manager
  edit+delete, counter staff change status, floor staff update
  condition.
- **Photos via ImgBB through the ToolRent server**: the app sends the
  photo to `POST /upload/image` on the server with the user's ID
  token; the server validates it and uploads to ImgBB with a key
  that lives only in Render env vars. The app never holds the ImgBB
  key. QR tag generate/scan is Phase 3b, not included here.
- `currentToolsCount` is maintained transactionally on tool
  create/delete (maxTools enforced in the same transaction).

### ⚠️ One-time setup for Phase 3a (Hamad)

1. **ImgBB key**: create a free account at imgbb.com, get an API key
   at api.imgbb.com (do not paste it in chat or commit it). Render
   dashboard → `toolrent-server` → Environment → add
   `IMGBB_API_KEY` = the key → Save (Render redeploys; if not,
   Manual Deploy → Deploy latest commit).
2. **Publish updated Firestore rules** (shop members may update only
   `currentToolsCount` + `updatedAt` on their shop doc): Firebase
   console → Firestore Database → Rules → paste the full contents of
   `toolrent-admin/firestore.rules` → Publish. Without this, adding
   or deleting a tool fails with permission denied.

### Phase 3a test checklist (Hamad)

```
git pull
cd toolrent-shop
flutter pub get
flutter run
```

1. Do the ImgBB key + rules steps above.
2. Login as test shop admin → More → Categories → add a category
   (pick icon/color). It appears with 0 tools.
3. Tools tab → Add Tool → fill name + daily rate, pick the category,
   add a photo from gallery → Save. Photo should load in the list,
   usage count goes up by 1, category shows 1 tool.
4. Open the tool → change status, update condition, edit the rate.
5. Try deleting the category while the tool uses it — blocked.
   Delete the tool — usage count goes back down.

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
- Reports/My Shop were placeholders until Phase 5 (now real);
  Staff landed in Phase 2, Tools in Phase 3a, Customers in
  Phase 4a, Rentals in Phase 4b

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
- `lib/features/inventory/` — categories, tools, photo upload
- `lib/features/customers/` — customer list/form/detail
- `lib/features/notifications/` — FCM push: pure logic, service
  (channel, foreground display, device registration), provider
- Feature labels in Firestore (`Tools Inventory`, `Rentals &
  Returns`, …) must stay in sync with toolrent-admin ShopFeature.
- Currency is ₹ (`lib/core/utils/currency.dart`).

## Maintenance mode (hard block)

When the super admin turns maintenance mode ON in the Admin app
(`settings/platform.maintenanceMode`), every signed-in shop user
immediately sees a full maintenance screen instead of the app —
already logged in or logging in during maintenance. It shows
customer-service contact (hardcoded in
`lib/core/support_contact.dart`) and a Sign Out button. Turning
it OFF in the Admin app returns users to the home screen
automatically via the live settings stream. A settings read
error fails open so shops are never locked out by a hiccup.

## Force update (Shop App Update)

The super admin sets the latest released Shop app version and
an update link in the Admin app (Settings → Shop App Update),
stored as `settings/platform.shopAppVersion` /
`shopAppUpdateUrl`. On open — and live via the settings
stream while the app is in use — a signed-in user whose
installed version (read via `package_info_plus`, shown in
My Shop) is older than the stored version gets a
non-closable **Update Required** popup over the home screen:
**Update** opens the link (usually Play Store), **Exit**
closes the app. No close icon, barrier tap and back button
do nothing.

Rules: maintenance mode beats the update popup (maintenance
screen shows first; the popup appears when maintenance ends),
access-denied reasons beat both, and the login screen is
never blocked (Firestore rules only let active users read
`settings/platform`, so the check runs right after login).
Empty/malformed stored version, an unreadable installed
version, or a settings read error all fail open — no block.
An empty/invalid update link disables the Update button and
shows the support contact instead.

### Release workflow (Hamad)

1. Bump `version:` in `toolrent-shop/pubspec.yaml`
   (e.g. `1.0.1+2`), build and release to the Play Store.
2. Wait until the new version is actually live/available on
   the Play Store for users.
3. Only then, in the Admin app Settings → Shop App Update,
   set **Latest Shop App Version** to that exact pubspec
   version and **Update Link** to the Play Store link, and
   Save Changes. Older installs are now forced to update.

⚠️ Setting the stored version higher than the version
available on the Play Store locks every shop user out —
they are blocked but cannot update. If that happens, lower
the stored version in the Admin app (or clear it) and the
popup disappears live, no restart needed.

### Test checklist (Hamad)

1. Merge the PR, `git pull` at the repo root, `flutter pub get`
   in both `toolrent-admin` and `toolrent-shop` (new package:
   `package_info_plus` 8.3 line in the Shop app only).
2. Run the Shop app, log in, check My Shop shows the real
   app version (`1.0.0+1`).
3. Admin app → Settings → Shop App Update: set version
   `9.9.9+99` and any https link → Save Changes.
4. Shop app: the Update Required popup appears (live, or on
   next open after login). Try tapping outside it and the
   back button — it must stay. Tap **Update** — the link
   opens. Reopen the app, tap **Exit** — the app closes.
5. Admin app: set the version back to `1.0.0+1` → Save.
   Shop app is usable again, popup gone without restart.

## Push notifications (FCM)

Packages: `firebase_messaging >=16.7.0 <17.0.0` (16.7.1) +
`flutter_local_notifications >=22.0.0 <23.0.0` (22.3.3), pinned
for Dart 3.11 / Flutter 3.41 like the other Firebase packages.
Android only, like the rest of the app. No extra Gradle plugin:
FCM rides on the existing Firebase setup; the only build change
is core-library desugaring in `android/app/build.gradle.kts`,
which flutter_local_notifications 22 requires in the app module
even though we don't schedule notifications.

- **Channel**: one high-importance Android channel,
  `toolrent_notifications` ("ToolRent Notifications"), created
  at startup via flutter_local_notifications. The manifest
  points FCM's `default_notification_channel_id` (and default
  icon `@drawable/ic_launcher`) at it, so background/terminated
  notification messages land there too. The channel id in
  `lib/features/notifications/domain/notification_logic.dart`
  and the manifest meta-data must stay in sync — Android drops
  messages for a nonexistent channel.
- **Display**: background/terminated messages with a
  `notification` payload are shown by the system. Foreground
  messages are shown as local notifications on the same channel
  (title/body from the notification payload, falling back to
  `data['title']`/`data['body']`; a message with neither is
  silent). Data-only background messages with title/body are
  also shown locally by the background handler. Tapping a
  notification just opens the app (no deep link yet).
- **Permission**: `POST_NOTIFICATIONS` is in the manifest and
  requested via `FirebaseMessaging.requestPermission()` after
  sign-in, when the device registers — never on the login,
  maintenance, or access-denied screens. If the user denies it
  (Android 13+), the FCM token is still saved: notifications
  won't display until permission is granted in system settings,
  but the device doc is ready the moment it is.
- **Device docs**: on entering the shell with a valid
  profile+shop, the app saves
  `shops/{shopId}/devices/{uid}_{tokenHash}` with
  `{uid, token, platform: 'android', appVersion, updatedAt}`
  (server timestamp). `tokenHash` is a short non-cryptographic
  FNV-1a+djb2 hash so re-registering the same install overwrites
  one doc instead of duplicating. Token refreshes re-save under
  the new hash and delete the old doc. Signing out (shell,
  maintenance, or access-denied) deletes the device doc first,
  best effort, so a shared phone stops receiving that user's
  pushes. Everything is best-effort: notification failures never
  block login, logout, or the UI.
- **Server side**: whoever sends pushes (Admin/server, later)
  reads `shops/{shopId}/devices` and sends to those tokens.
  Firestore rules must allow shop members to create/update/
  delete their own device doc under their shop — check the
  published rules cover `devices` before testing on a device,
  otherwise registration silently no-ops.

### Test checklist (Hamad)

1. Merge the PR, `git pull`, `cd toolrent-shop`,
   `flutter pub get`, `flutter run` on a real Android phone
   (FCM needs Play services; an emulator with Play Store image
   also works).
2. Log in as a shop user → notification permission prompt
   appears once (Android 13+). Allow it.
3. Firebase console → Firestore → `shops/{your shop}/devices`:
   one doc `{uid}_{hash}` with your token, platform android,
   app version, fresh `updatedAt`.
4. Firebase console → Messaging → send a test message to that
   token: with the app open (shows as a heads-up notification),
   backgrounded, and fully closed (shows in the tray; tap opens
   the app).
5. Sign out → the device doc is gone. Log in again → it comes
   back. Deny the permission on a fresh install → doc still
   saved, no notification shown until permission is allowed in
   phone Settings → Apps → ToolRent → Notifications.

## Subscription payment due / block

The Super Admin sets a monthly due day per shop and marks
each month paid/unpaid (`shops/{id}.subscriptionDueDay` /
`subscriptionPaidMonths`; no amount anywhere). While a month
is unpaid this app shows, on the dashboard top, a
non-dismissible banner from 5 days before the due date
("Subscription payment due on {date}…"), an overdue banner
during the 3 grace days after it naming the block date, and
from due + 4 a full Payment Due screen (contact customer
service + Sign Out, like maintenance) until the admin marks
the month paid — that flips back home live via the shop
stream. Precedence: access denied > maintenance > payment
due > force update. Disabled/malformed due day never blocks
(fail open); a previous month left unpaid keeps blocking;
due day 31 clamps to month end. Dates use the device's
local date, re-evaluated on app resume.
