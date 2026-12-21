# Shops & Users UI (Super Admin)

The Shops and Users tabs are no longer placeholders.

## Shops
- List with search (name/slug) and filter chips: All, Active,
  Suspended, Basic / Standard / Premium plan.
- Create/edit form: name, slug (auto-generated from the name,
  validated for format and uniqueness), optional system name,
  plan selector, max users / max tools, feature switches
  (Categories, Tools Inventory, Customers, Rentals & Returns,
  Reports, PDF Invoicing, QR Codes), active/suspended status.
- Detail screen: status/plan badges, usage bars (users, tools),
  details, enabled features.
- Actions: inspect, edit, suspend/activate, delete — with
  confirmation dialogs.

## Users
- List with search (name/email) and filter chips by role
  (Super Admin, Shop Admin, Manager, Counter Staff, Floor Staff)
  and status (Active/Inactive).
- Create/edit form: full name, email (validated + unique),
  password + confirm (required on create, optional on edit),
  role dropdown, shop picker (disabled/Global for Super Admin,
  required for shop roles), active status.
- Guards: the last active Super Admin cannot be deactivated,
  deleted or demoted; a shop's max-users limit is checked before
  assigning an active user.
- Detail screen: role/shop/status badges, last login, rentals
  processed, dates.
- Actions: inspect, edit, activate/deactivate, delete — with
  confirmation dialogs.

## Data layer (mock, Firebase-ready)
- Models mirror the planned Firestore documents
  (`shops/{shopId}`, `users/{uid}` in SUPER_ADMIN_APP_PLAN.md),
  including `toMap`/`fromMap`.
- Screens talk to Riverpod notifiers backed by repository
  interfaces (`ShopsRepository`, `UsersRepository`). The current
  implementations are in-memory mocks with demo data, so CRUD
  works for the app session but nothing is persisted yet.
- To go live later, implement those interfaces with
  Firestore/Firebase Auth and swap the providers — no screen
  changes needed.
