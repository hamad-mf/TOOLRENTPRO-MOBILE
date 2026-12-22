# ToolRent Shop App

Shop-owner/staff app for ToolRent Pro. Package `com.toolrent.shop`,
Android only for now. Same Firebase project as the Admin app
(`toolrent-pro`), same design/theme, Riverpod + Material 3.

## Phase 4a (customers)

- **Customers** (Customers tab, feature `Customers`; floor staff
  never see it): live list with avatar initials, phone, email,
  Active/Inactive badge and masked ID chip; search by
  name/phone/email, All/Active/Inactive filters, count header.
- **Add/edit** (owner/manager/counter staff): name*, phone*
  (Indian mobile, `+91`/spaces accepted, stored normalized),
  email (optional, validated), address, ID type
  (Aadhaar/PAN/Driving Licence/Voter ID/Passport/Other/None) +
  ID number, internal notes, active toggle. A phone already
  registered in the shop is blocked with the existing
  customer's name.
- **Detail**: Call / WhatsApp / copy-phone actions, masked ID
  (last 4 only; full number only in the edit form), member
  since, notes, total rentals + outstanding, and rental
  history from a live `rentals where customerId ==` query —
  honestly empty until Phase 4b writes rentals.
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
   pick Aadhaar + a number, Save. List shows the customer with
   ID masked (`•••• 9012` style), count header updates.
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
- Rentals/Reports/My Shop are labelled placeholders until
  their phases (4b rentals, 5 reports/PDF); Staff landed in
  Phase 2, Tools in Phase 3a, Customers in Phase 4a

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
- Feature labels in Firestore (`Tools Inventory`, `Rentals &
  Returns`, …) must stay in sync with toolrent-admin ShopFeature.
- Currency is ₹ (`lib/core/utils/currency.dart`).
