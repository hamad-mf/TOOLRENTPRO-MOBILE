# Firebase setup — ToolRent Super Admin

Project: **toolrent-pro** · Android app: `com.toolrent.toolrent_admin`

The app is an internal tool used only by the platform owner. User
management (create / delete / disable / reset password / roles) uses
a limited service-account key imported into the app and kept in the
device's secure storage — never in the APK or this repo.

## One-time console steps

Marking: ✅ = reported done 21 Dec 2026, ⬜ = still to do / verify.

- ✅ Create the Firebase project `toolrent-pro`
- ✅ Run `flutterfire configure` (generated `lib/firebase_options.dart`,
  `android/app/google-services.json`, `firebase.json` — committed)
- ⬜ **Authentication → Sign-in method → enable Email/Password**
- ⬜ **Firestore Database → Create database → production mode →
  location `asia-south1` (Mumbai)** (location cannot be changed later)
- ⬜ **Authentication → Users → Add user**: your own email + password.
  This is your super-admin login.
- ⬜ **Create your profile document** (the app never auto-creates it):
  Firestore → Start collection `users` → Document ID = the **User UID**
  shown for your account in Authentication → Users, with fields:

  | Field | Type | Value |
  |---|---|---|
  | `displayName` | string | your name |
  | `email` | string | your login email |
  | `role` | string | `super-admin` |
  | `shopId` | null | *(add field, type null)* |
  | `active` | boolean | `true` |
  | `lastLogin` | null | *(type null)* |
  | `processedRentalsCount` | number | `0` |
  | `createdAt` | timestamp | now |
  | `updatedAt` | timestamp | now |

- ⬜ **Deploy the security rules** (until this is done, production
  mode denies everything and the app shows access-denied / empty
  lists). Either:
  - CLI, from this folder: `firebase deploy --only firestore:rules`
    (needs `firebase login` once), or
  - Console: Firestore → Rules → paste the contents of
    `firestore.rules` → Publish.
- ⬜ **Limited service account + key** (Google Cloud Console):
  IAM & Admin → Service Accounts → select project `toolrent-pro` →
  Create service account `toolrent-admin-app` → role
  **Firebase Authentication Admin** (only this role) → Keys →
  Add key → Create new key → JSON → download.
  Keep the file somewhere safe on your PC. **Never commit it, never
  put it in the project folder, never send it to anyone.** The
  `.gitignore` patterns are a safety net, not a substitute.

## First run

1. `flutter pub get`, then run the app.
2. Sign in with your super-admin email/password. Dashboard shows
   zeros on a fresh project — that is correct.
3. Settings → **Import Key** → pick the service-account JSON.
   The card should show the service account email + `toolrent-pro`.
4. Shops → create your first shop (features + limits per shop).
5. Users → Add User → create the shop admin. This creates the Auth
   account, sets role/shop custom claims, and writes `users/{uid}`.
6. Verify in the Firebase console: Authentication → Users, and
   Firestore → `shops` / `users` collections.

## If something goes wrong

- **Access Denied after login** — the `users/{uid}` document is
  missing, `active` is not `true`, `role` is not exactly
  `super-admin`, or the rules are not deployed yet. The screen says
  which.
- **"Import the service-account key in Settings first"** — user
  create/delete/disable/reset needs the imported key.
- **Key rejected / invalid_grant** — the key was revoked or belongs
  to another project. Remove it in Settings and import a fresh one.
- **Lost phone** — Google Cloud Console → Service Accounts →
  `toolrent-admin-app` → Keys → delete the key, then create and
  import a new one. The old key stops working immediately.
- **Auth user created but profile failed** — the error message shows
  the uid. Either create `users/{uid}` manually (fields as above,
  with that user's role/shopId) or delete that uid in
  Authentication and retry.

## Data model

- `shops/{shopId}` — name, slug, systemName, maxUsers, maxTools,
  active, features[] (labels), currentUsersCount (maintained by the
  admin app on user create/delete/move), currentToolsCount (Shop app
  maintains it later), createdAt, updatedAt.
- `users/{uid}` — displayName, email, role, shopId (null for super
  admin), active, lastLogin, processedRentalsCount, createdAt,
  updatedAt. Custom claims mirror `role` + `shopId`.
- `settings/platform` — platformName, supportEmail, maintenanceMode,
  updatedAt.
- Later (Shop app): `shops/{shopId}/tools`, `.../customers`,
  `.../rentals` subcollections; rules already isolate them per shop.
