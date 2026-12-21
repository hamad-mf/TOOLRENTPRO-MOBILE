# ToolRent Pro mobile requirements

**Two separately installed Flutter apps, one shared rental system.** The Super Admin app manages the platform and its shops. The Shop app serves each shop owner and their staff. Customers are people renting equipment. They have records in the Shop app and no sign-in of their own.

| App | Who signs in | Primary tasks |
| --- | --- | --- |
| ToolRent Pro Admin | Super Admin | Create and suspend shops, assign owners, set plans and features, inspect activity, manage all accounts and platform settings |
| ToolRent Pro Shop | Shop Owner, Manager, Counter Staff, Floor Staff | Manage equipment, staff and customers, reserve and issue tools, handle returns, produce invoices and review shop performance |

**How to read this document.** The current web baseline is the Laravel working tree, including local changes on top of `186f2d3`. Unqualified business rules and fields describe web behavior to preserve. **Web** identifies existing interface details and limitations. **Mobile** identifies the proposed Flutter experience, including deliberate fixes. **Decision** marks a choice that still needs product approval. A proposal here does not mean that capability already exists on the website.

[Scope and journeys](#1-scope-and-journeys) · [Permissions](#2-permissions) · [Shared screens and design](#3-shared-screens-and-design) · [Super Admin app](#4-super-admin-app) · [Shop app](#5-shop-app) · [Rental rules and billing](#6-rental-rules-and-billing) · [Data and backend](#7-data-and-backend) · [Acceptance tests](#8-acceptance-tests) · [Decisions and exclusions](#9-decisions-and-exclusions) · [Web evidence](#10-web-evidence)

## 1. Scope and journeys

The release goal is to let the platform operator set up a shop and let that shop run a complete rental day from phones. The proposed target is Android and iOS. Both apps can share Flutter components, data types, localization and tests. Give them distinct app identifiers, icons, launch screens, link handlers and navigation. A user cannot switch apps or privileges with a role picker.

The web app uses Laravel sessions, a relational database, server-rendered Blade pages and uploaded files. The browser remembers the theme locally. Both Flutter apps will share one Firebase project per environment, with Firebase Authentication, Cloud Firestore, Cloud Functions for Firebase and Cloud Storage for Firebase. Firebase is the mobile backend for identity, business records, transactions, images and scheduled work. See section 7 for the Firebase implementation and low-cost deployment requirements.

### First day at a new shop

1. **Platform operator** signs into Admin, reviews the platform dashboard, opens Shops and creates a shop. Set its identity, limits, active state and modules. The website creates the shop separately from the owner.
2. **Platform operator** opens Users, creates an active Shop Owner account and assigns it to that shop. Mobile should offer this as the next action with the new shop preselected. A failed owner setup must leave the saved shop available for retry.
3. **Owner** signs into Shop, checks the shop name, plan and available modules, then creates the staff accounts needed for the counter and floor.
4. **Owner or manager** creates a category and adds each physical tool with a rate, condition, status and optional photo. Print a tag if QR codes are enabled.
5. **Counter staff, manager or owner** registers the customer and starts a rental. Reserve now for later collection or hand over an available tool immediately.
6. **Counter staff, manager or owner** checks out a booking, reviews due dates, confirms the return, sees the final charge and opens the invoice if enabled.
7. **Floor staff, manager or owner** records condition and sends a returned tool for maintenance if necessary. The owner or manager reviews utilization, overdue items and revenue.
8. **Platform operator** can inspect this shop's summary and recent transactions in Admin. Inspection grants no operational checkout, customer editing or staff impersonation privileges.

### Vocabulary and identifiers

| Website term | Mobile label and meaning |
| --- | --- |
| Tenant | Shop. Its internal ID owns its records. Its slug is a unique identifier, never a login credential. |
| User | A person with a sign-in account. Each account has one role. |
| Shop Admin | Shop Owner. The stored role remains `shop-admin`. Multiple owners are possible under the current model. |
| Staff | Manager, Counter Staff or Floor Staff. The owner manages these accounts within their shop. |
| Customer | A rental contact. Customer email need not be unique and does not create a user. |
| Tool or equipment | One individually tracked unit, with one category and one current inventory status. No stock quantity field. |
| Booking | A rental in `Pending` that immediately reserves one unit. There is no future pickup-date field. |
| Rental | One customer, one tool and one creating user. A returned rental supplies the invoice number and final charge. |
| Revenue | Sum of final rental charges for returned items. The web app has no record of actual cash collection. |

## 2. Permissions

### Access matrix

Each **Yes** requires an active account, the correct app and, for Shop, an active assigned shop and every flag shown. A dash means no access. The matrix follows [web routes](routes/web.php) and controller checks, including permissions missing from the web role descriptions.

| Capability | Super Admin | Owner | Manager | Counter | Floor | Required shop flag |
| --- | :---: | :---: | :---: | :---: | :---: | --- |
| Platform dashboard and global settings | Yes | — | — | — | — | — |
| Create, edit, inspect, deactivate or delete shops | Yes | — | — | — | — | — |
| Set branding, plans, quotas and module access | Yes | — | — | — | — | — |
| Manage platform accounts and assign owners | Yes | — | — | — | — | — |
| Shop dashboard and inventory totals | — | Yes | Yes | Yes | Yes | None |
| Staff directory and staff account management | — | Yes | — | — | — | None |
| Read shop settings | — | Yes | — | — | — | None |
| Manage categories | — | Yes | Yes | — | — | `categories` |
| List, filter and view tools | — | Yes | Yes | Yes | Yes | `tools` |
| Add, edit and delete tools | — | Yes | Yes | — | — | `tools` |
| Write condition notes and toggle maintenance | — | Yes | Yes | — | Yes | `tools` |
| View and print QR tags | — | Yes | Yes | — | — | `tools` + `qrcode` |
| Manage customers, including deactivate and eligible delete | — | Yes | Yes | Yes | — | `customers` |
| View rentals, book, check out and return | — | Yes | Yes | Yes | — | `rentals` |
| Record a refundable deposit at creation | — | Yes | Yes | Yes | — | `rentals` |
| Enter a positive discount at creation | — | Yes | Yes | — | — | `rentals` |
| Get a returned rental's PDF | — | Yes | Yes | Yes | — | `rentals` + `invoicing` |
| Business reports | — | Yes | Yes | — | — | `reports` |

### Effective access and exceptions

- **ACL-01** Use the five stored roles `super-admin`, `shop-admin`, `manager`, `counter-staff` and `floor-staff`. A Super Admin works globally through Admin operations. Shop requests derive their shop from the signed-in account. No shop selector, URL, QR payload, cached value or request field may override it.
- **ACL-02** Check access on navigation, deep links, file retrieval and every backend operation. Recheck after sign-in, app resume and changes to roles, shop, account status or flags. Clear invalid screens and cached results. Return a safe unavailable message for an inaccessible record.
- **ACL-03** A legacy `features = null` enables all seven core flags. An explicit `[]` enables none. Otherwise use the exact allowlist. The web edit and owner settings views can show null as empty. **Mobile** must display the effective selection and preserve it on an unrelated save.
- **ACL-04** A plan name does not determine flags or limits. Each is configured separately. Explain dependencies beside the two dependent switches. A saved QR or invoice flag has no effect while its parent module is off. Warn before disabling Rentals if bookings or tools on hire still require processing.
- **ACL-05** Preserve the distinction between a module and related data shown elsewhere. The web dashboard shows inventory totals and distribution even when tools are disabled. A tool editor can choose existing categories without category-management rights. Checkout can select existing customers and tools with Rentals alone. Reports run with Reports alone. Customer edit can show a short rental history with Rentals off. Return only the fields needed for those views and gate every link to its destination.
- **ACL-06** In Shop, an owner can manage only non-admin staff. The web manager help text overstates access. Managers cannot manage staff or open shop settings. Counter Staff can read inventory but cannot change condition or approve discounts. Floor Staff cannot see rental records, customer profiles or reports.
- **ACL-07** Count all assigned users, including owners and inactive accounts, against `max_users`. Count every tool status against `max_tools`. At or above a cap, show usage, limit and who to contact. Allow authorized edits and returns. **Mobile** must enforce limits atomically on all creation and reassignment paths, including Admin, where the web user controller currently omits the check.

## 3. Shared screens and design

### Sign-in, recovery and session states

| ID | Web surface and behavior | Mobile requirement |
| --- | --- | --- |
| AUTH-01 | Public welcome page with sticky brand navigation, tools icon or logo, theme switch, Login, version badge, introductory copy, Get Started leading to login and View Features scrolling to feature cards. The product illustration has Cloud, PDF and uptime callouts. Cards cover Smart Inventory, Rapid Checkout and Secure & Scalable. Signed-in visitors have a name and initial menu with Dashboard and Logout. | Keep the public marketing page on the web. Launch directly into session validation or a branded sign-in screen that says Admin or Shop. Keep the account menu actions. Do not turn marketing claims into uptime guarantees or scheduling features. |
| AUTH-02 | Centered sign-in card, email with autofocus and autofill, masked password, Forgot Password, remember checkbox labeled “Keep me signed in for 30 days”, full-width Sign In, inline errors and a prompt to contact administration to register a shop. | Use an email keyboard, password autofill and reveal control, submission progress, visible retry and the correct audience label. Retain email on failure, clear the password. No public registration or shop creation in Shop. |
| AUTH-03 | Laravel authenticates active accounts, checks inactive shops, records `last_login_at` on accepted login and routes through `/home`. Default login throttle is five failed attempts with a one-minute decay window. | Use Firebase email/password sign-in. Validate the Firebase identity, active state, role, expected app and shop before loading protected data. Record accepted login server-side. Handle Firebase throttling and display retry guidance. A valid account in the wrong app gets a direction to the other app and Sign Out, without a dashboard preview. |
| AUTH-04 | Missing or unknown role can reach “Account not yet configured” with a shield icon, greeting, instructions and Sign Out. Protected actions reject invalid roles. | Also block a shop-role account with a missing shop. Display a help message and Sign Out. If disabled while signed in, clear the session on the next check and explain that access was withdrawn. |
| AUTH-05 | Forgot-password form accepts email, sends a reset link and displays status or errors. Reset form uses a token, email, new password and confirmation. Configured expiry is 60 minutes and resend throttle is 60 seconds. | Send Firebase password-reset email and provide a configured HTTPS action handler for the correct app. Display neutral confirmation, resend, return to sign-in, validation, expired or used link recovery and success. Apply Firebase's documented link lifetime and quotas, with an app resend delay. Set the Firebase password policy to at least eight characters and require matching confirmation. Re-evaluate access before opening any protected screen. |
| AUTH-06 | A password-confirmation screen and routes exist with a password field, forgot link and Confirm Password. No business route explicitly requires this screen. | Use Firebase reauthentication for high-impact Admin changes such as shop deletion. The server validates the recent authentication time. A cancel returns without a write. |
| AUTH-07 | Sign Out submits logout. The web remember label alone does not establish exact cookie lifetime. | Firebase Authentication persists native sessions by default. Implement app-level cold-start sign-out when Remember Me is off, and a backend-enforced maximum sign-in age of 30 days when enabled, subject to earlier revocation. Use Firebase's native credential handling. Sign Out clears account state, protected previews and the back stack. |

**Web scope.** Registration and email verification templates exist, but registration is disabled and verification routes are absent. Password mail delivery depends on deployment configuration. Test recovery with a real delivery channel before release.

### Navigation and presentation

**UI-01 · Shell.** The web workspace has a sticky top bar linking to Home, a shop logo or tools glyph, shop or platform name, theme button, name pill with first-letter avatar and Sign Out. A fixed scrollable sidebar collapses behind a menu on narrow screens. Icons, a tinted background and a thin accent bar mark the selected section. System settings are grouped separately. Pages have a bold title, divider and action area.

**Mobile layout**

| Context | Main navigation | Secondary destinations |
| --- | --- | --- |
| Admin | Dashboard, Shops, Users, Settings | Account and appearance from the app bar. Inspect or edit from a shop. |
| Shop owner | Home, Tools, Rentals, Customers, More | Categories, Reports, Staff, My Shop Settings, account and appearance |
| Manager | Home, Tools, Rentals, Customers, More | Categories, Reports, account and appearance |
| Counter Staff | Home, Tools, Rentals, Customers | Account and appearance from the app bar |
| Floor Staff | Home, Equipment List | Condition and maintenance from a tool, account and appearance from the app bar |

Hide unavailable modules, remove empty More menus and keep Home and account controls reachable even with all flags off. Use labeled bottom navigation on phones and a rail on wider displays. Keep each tab's scroll position. Back closes a sheet first, then returns to the originating screen with its filters. Confirm before discarding unsaved edits. Switching accounts resets all navigation.

**UI-02 · Branding.** Use platform name and default icon before authentication. After resolving a shop, use its display name in the header, its logo when available and its system name for branded titles with platform fallback. Apply the two brand colors to appropriate controls, links, selection indicators and charts. The web also supports a tab favicon and custom CSS. Preserve those settings for web compatibility only. Flutter uses controlled theme values. A missing image or invalid color must leave a usable screen.

**UI-03 · Appearance.** Default to Auto, following system appearance and live system changes. The web cycles Light → Dark → Auto with sun, moon and half-circle icons, saves `tr-theme` locally and applies the selection before first paint. Retain the selection per app across restarts. Apply changes immediately to open screens, text, borders, chart legends, tooltips, dialogs and form fields. Preserve the browser's light and dark visual hierarchy.

| Design element | Web reference | Mobile treatment |
| --- | --- | --- |
| Typography | Inter, system fallback, approximately 15 px body, bold page titles, compact uppercase labels, large counts | Scalable text, legible dates, tabular amounts, meaningful heading order |
| Background, cards, inset panels | Light `#f6f7f9` / `#ffffff` / `#f1f3f5`. Dark `#0f1115` / `#171a21` / `#1f242d` | Maintain surface separation, quiet borders and subtle shadows. Stack cards on smaller screens. |
| Text and borders | Light `#1f2329` / `#6b7280` / `#e9ecef`. Dark `#e6e8eb` / `#9aa1ab` / `#2a2f3a` | Check readability for secondary text, disabled fields and validation. |
| Accents | Platform fallback `#4f46e5`. New shop primary `#0d6efd` and secondary `#6c757d` | Preview colors in both themes. Choose a readable foreground or fallback if a shop chooses a very pale or dark color. |
| Controls | Rounded 8 px fields and buttons, 12 px cards, tinted metric icon tiles, filled primary, outlined secondary and red destructive actions | Keep one obvious main action, labels on destructive icons, focus and pressed states, and at least 48 logical pixels of touch area for actions. |
| Status | Green success, amber warning, blue information, red error and muted neutral pills | Pair color with words and icons. Announce changes to screen readers. Use high contrast for QR codes and print. |

**UI-04 · Directories.** Web lists combine server pages with DataTables search and column sorting on the currently loaded rows. Empty placeholder tables skip this enhancement. Mobile should search and sort across the complete authorized result set before pagination. Default to newest creation first with ID as a tie breaker. Use a search field with Clear, a sort menu with direction, active filter chips, pull to refresh and progressive loading. Reset paging on query changes. Preserve the query on Back. Replace wide tables with labeled cards or rows, a primary tap target and an accessible action menu.

**UI-05 · Form behavior.** Use persistent labels, required markers, optional hints, inline errors and a summary that focuses the first invalid field. Keep safe values, selections and unchecked switches through validation failures. Use native date, number, email, phone and file controls. Keep the submit area reachable above the keyboard. Prevent duplicate submissions and retain drafts in memory when returning from a nested picker. Do not persist passwords, identity numbers or customer notes in general preferences.

**UI-06 · Feedback.** Web shows dismissible banners, error lists, success toasts of about three seconds and error toasts of about five seconds. Warning dialogs offer Cancel and confirmation in the accent color. On mobile use one concise success message, persistent actionable errors, and named confirmations such as “Return drill” or “Delete shop”. Describe the affected record and consequence. Cancel, Back and dismiss must never commit a change.

**UI-07 · Screen states.** Each list, detail, dashboard and chart needs loading, populated, genuinely empty, no match, offline, retryable failure, missing record and access-revoked behavior as applicable. Empty states should name the first allowed action. Filtered empty results offer Clear filters. Never replace an unavailable total with zero. Display a last-refresh time on stale views. Explain a disabled action such as a blocked deletion or an unavailable module.

**UI-08 · Accessibility.** Respect reduced motion and large text. Keep content readable at 200% text scaling, with no clipped prices or hidden actions. Support screen-reader labels and predictable focus through forms, sheets and dialogs. Provide tap-accessible chart values and an equivalent text list. Replace hover-only hints with visible labels or accessible help. Check phone portrait, landscape, safe areas and wider layouts.

## 4. Super Admin app

Only `super-admin` accounts enter this app. Web navigation calls Shops “Tenants” and Users “User Management”. Keep the shop name and identifier visible during inspection and configuration to prevent changes to the wrong business.

### ADM-01 · Platform dashboard

| Component | Content, calculation and action |
| --- | --- |
| Total Tenants | Count every shop. Shop-window icon, Manage Tenants link to Shops. |
| Active Tenants | Count shops with active status. Green check and operational-shops caption. This measures enabled accounts, independent of recent usage. |
| Total Users | Count all platform and shop users, including inactive users. People icon and View Users link. |
| Tenant Growth | Filled accent line chart. Group shop creation timestamps by month and year, ascending. Each value is new shops in that month. Web omits empty months. Show exact counts on tap. |
| Plan Distribution | Pie chart with bottom legend. Count all shops grouped by their current plan, including inactive shops. Show plan names and counts. |
| System Status | Web displays an information panel with the dynamic shop count and a fixed “operational” claim for the last 24 hours. **Mobile** show the maintenance notice state and last successful refresh. Show uptime only if measured. |

**Mobile** refresh counts after shop or account changes. When there are no shops, show zeros, chart empty states and Create Shop. Tapping a shop metric should retain the intended filter on the list.

### ADM-02 · Shops directory and lifecycle

- Web returns the newest ten shops per page. Each row shows ID, name, monospaced slug, plan and a green Active or red Inactive badge. Actions are Add New Tenant, Inspect Shop Data, Edit and Delete.
- **Mobile** show search by ID, name or slug, status and plan filters, and one Create Shop action. Tapping a row opens inspection. Keep edit and destructive actions visually separate. Show inactive shops so they can be reactivated.
- Changing status to Inactive prevents staff and owner access while preserving the shop and its records. Show a warning about current rentals and login impact before saving. Reactivating a shop must respect each user's individual active status.
- Web Delete asks for permanent deletion of the shop and all its data. The schema has cascading shop relationships and a constrained rental processor reference. There is no restore screen or explicit uploaded-file cleanup.
- **Mobile** offer Deactivate first. Keep permanent deletion distinct and subject to the retention decision in section 9. Show the shop name, slug, affected counts and irreversible consequences. Require reauthentication, exact slug confirmation and a final destructive action. Block unresolved bookings and rentals. On failure show the reason and retain the record. Never report completion after a partial operation.

### ADM-03 · Create and edit a shop

Use sections for Identity, Branding, Plan and limits, Module access and Status. Web uses a single form. Mobile can use a scrollable form with a sticky Save and Cancel area. Edit loads the saved values. Keep all changes together until Save.

| Field | Web rules and defaults | Mobile control and behavior |
| --- | --- | --- |
| Shop name | Required string, up to 255 characters | Labeled text field. Display in Shop and invoices. |
| Shop identifier | Required, globally unique slug up to 255, letters, numbers, hyphens and underscores. Edit excludes this shop from the uniqueness check. | Manual entry with an example such as `acme-tools`, show collisions inline. Keep internal ID stable after rename. |
| White-label system name | Optional up to 255, prefilled from platform name | Text with fallback preview. Normalize blank values to a valid default before saving. |
| Primary and secondary colors | Optional strings up to seven characters. New shop defaults `#0d6efd` and `#6c757d`. | Color pickers, hex input and sample controls. Validate `#RRGGBB` and use defaults for blanks. |
| Shop logo | Optional image, up to 2,048 KiB | Pick image, show existing and replacement preview. No new upload keeps current logo. |
| Favicon | Optional ICO, PNG, JPG, JPEG or SVG, up to 1,024 KiB | File picker and safe preview or filename. Explain this is the website tab icon. |
| Custom CSS | Optional text up to 10,000 characters, trusted-source warning | Advanced web-only text editor. Preserve contents. Never execute uploaded code or CSS in either app. |
| Plan | Required Basic, Standard or Premium, initially the platform default | Single-select. Changing plan alone does not alter limits or features. |
| Maximum users and maximum tools | Required integers, each at least 1. New shop defaults 5 users and 50 tools. | Numeric fields with current usage on edit. Warn on a downgrade below usage. Keep existing data and prevent net additions until under the cap. |
| Enabled features | Seven independently selectable checkboxes, all initially selected. Submitting none stores an empty list. | Switches for Categories, Tools Inventory, Customers, Rentals & Returns, Reports, PDF Invoicing and QR Codes. Use section 2 for stored keys and dependencies. |
| Status | Newly created shops default Active. Edit requires Active or Inactive. | Show the initial value and explain suspension before changing it. |

**Save behavior.** Validate file size, type and fields before upload and again at the backend. Preserve previous media when no replacement is supplied. Return to the refreshed directory on success. Offer Create Owner for a newly saved shop. Duplicate slug or failed upload keeps safe form entries and allows correction. Cancel makes no changes.

### ADM-04 · Inspect a shop

This is a read-only summary for one selected shop, including inactive shops. It is available to the platform operator independently of the shop's module switches. Use the shop ID to scope every aggregate and row.

| Area | Current web output | Mobile requirement |
| --- | --- | --- |
| Header | “Inspecting” followed by shop name | Add slug and active badge. Provide Edit Configuration and Back to List. |
| Total Equipment | All tools and available subset | Keep both counts, with a tools icon. |
| Total Customers | All customers and active subset | Keep both counts. Avoid returning whole customer profiles to calculate totals. |
| Total Revenue | Sum of `total_price` from the latest 20 rental rows only, paired with Returned count in that sample | Label the sample “Revenue from latest 20 rentals” and show its returned count. Use a separate all-time Returned sum and count for “Total revenue” to reconcile with Shop reports. |
| Recent Transactions | Latest 20 by creation, tool, customer, checkout date, amount and status. Empty message if none. | Show the four actual states, pending checkout placeholder and no final amount until return. No operational action buttons. |

**Web caveat.** The template calls date formatting on a possibly null checkout time, shows null amounts as $0.00 and labels all unreturned rows Active. A pending booking must never break inspection, appear as an issued tool or look like a finalized zero charge.

### ADM-05 · System users

1. List all accounts, newest first, 15 per web page. Show name with creation date, email, role badge or No Role, and assigned shop or Global. **Mobile** also show account status and a last-login value or Never. Search by name or email and filter by role, shop, global assignment and status.
2. Offer Add New User, Edit and eligible Delete. The create and edit forms contain full name, email, password, confirmation, System Role, Assign to Shop and Active or Inactive radio buttons. Default to Active. Show the account name in the edit title.
3. Require name and valid email, each at most 255 characters. Login email is unique across the platform, excluding this account on edit. Require a confirmed password of at least eight characters on creation. Leave both password fields blank on edit to preserve the current credential. Never display the stored password.
4. Allow selection from all five roles and the shop directory. Web allows Global as a nullable assignment independently of role. **Mobile** bind Super Admin to Global and require one existing shop for any shop role. Make the assignment consequences visible before saving. Prevent self-disable, self-demotion and removal of the final active Super Admin.
5. **Mobile** allow reassignment only after checking destination capacity and history. If moving a user would detach prior rentals or condition attribution from the originating shop, block the transfer and suggest deactivation and a separately provisioned account. Never move business records with a user. Refresh permissions after any role or assignment change.
6. Hide self-delete and reject it on the backend. Disable deletion of anyone with processed rentals, including pending or returned records. Explain that deactivation retains their history. Confirm eligible permanent deletion. Successful creation, update or deletion returns to the refreshed list. Cancel preserves the previous account.

### ADM-06 · Global platform settings

| Field | Validation and initial value | Effect |
| --- | --- | --- |
| Platform name | Required text up to 255, `ToolRent Pro` | Fallback app identity and initial system name for new shops |
| Support email | Required valid email up to 255, seeded as `support@toolrent.com` | Stored contact. **Mobile** show the configured address on the support prompt. Verify the destination before launch. |
| Default plan for new shops | Required Basic, Standard or Premium, initially Basic | Prefills future shops only. Existing plans remain unchanged. |
| Maintenance mode | Boolean switch, initially off | Displays a warning on web public and authenticated layouts. Preserve notice-only behavior on both apps, including sign-in. |

Provide Save Global Changes, field feedback and a success message. Web persists key-value settings and invalidates the settings cache. **Mobile** reload changed settings after save and on app resume. Maintenance mode does not suspend accounts or stop rentals. There is no ticketing or automated subscription billing workflow.

## 5. Shop app

The Shop app uses the signed-in user's shop for every screen. All four roles share the same installation. The labels and actions adapt to the permission matrix. Common list, form and error behavior in section 3 applies throughout.

### SHOP-01 · Shop dashboard

- **Four summary cards** show Total Tools, Available, Rented Out and Categories. The first three open all tools, Available and Rented respectively. If Tools is off, display “Tools module disabled” in place of the links. Categories opens management only for an owner or manager with Categories enabled. Otherwise show the neutral “Inventory grouping” caption.
- **Inventory Status Distribution** is a doughnut chart with a bottom legend, showing Available in green, Reserved in blue, Rented Out in amber and In Maintenance in gray. The reserved count contributes to the chart without a separate web summary card. Show zero counts clearly and an empty inventory message if all are zero.
- **Recent Rentals** shows the newest five rentals by creation date, including bookings. Each row contains tool, customer and a badge for Booked, In Use, Done or Overdue. Show View all rentals for a populated list and a no-recent-rentals message when empty. Show a shield and access explanation instead of rows for Floor Staff or when Rentals is disabled.
- **Mobile** let authorized users open a recent record, tap a chart segment to filter inventory and start a new checkout from Home. Refresh affected cards after create, pickup, return or maintenance. Do not fetch unauthorized recent customer names even if the section is hidden.

### SHOP-02 · Staff management

**Owner only.** Staff Directory displays just that shop's managers, counter and floor staff. Web pages contain up to ten accounts, newest first. Each row has name, joined date, email, role badge, green Active or gray Inactive status, Edit and eligible Delete. Provide Add Staff Member and an empty state explaining the three roles.

| Input | Add staff member | Edit staff profile |
| --- | --- | --- |
| Full name and email | Both required, up to 255 each, valid globally unique login email | Same rules excluding current account |
| Password and confirmation | Both required and matching, minimum eight characters | Optional new password, matching confirmation when changed. Blank retains current credential. |
| Role | Choose Manager, Counter Staff or Floor Staff | Only these same three roles. Show current selection and permissions summary. |
| Status | Active by default | Required Active or Inactive |
| Shop | Derived from current owner | Fixed, no reassignment control |

Show capacity before creation. If at the user limit, explain that inactive accounts and owners consume slots. On Save, return to the directory and show the result. Block attempts to manage either admin role, assign a privileged role or delete oneself. Require confirmation for deletion. Any processed rental blocks deletion and offers deactivation. Deactivation stops access and retains rental attribution. Reactivation restores only the assigned role's current permissions.

### SHOP-03 · Categories

- List ten per web page with name, generated slug badge, associated tool count, Edit and Delete. Empty copy invites adding the first category. Show Add Category when authorized.
- Add and Edit have one required category name, up to 255 characters. Autofocus Add and suggest examples such as Drills, Saws or Generators. Generate a URL-friendly slug on create and rename. Keep the category ID and associated tools. The web does not enforce unique names or slugs.
- Save Category, Update Category and Cancel return to the list. Confirm deletion only when the tool count is zero. Disable and explain for a populated category, and recheck at commit. A tool added by another device must prevent deletion.
- **Mobile** when no category exists, the tool form offers Create Category if permitted. Otherwise explain that category setup is required. Retain a partially filled tool form across setup.

### SHOP-04 · Inventory directory

All shop roles with Tools can browse. Web calls the floor navigation entry Equipment List. Others see Tools Inventory. Web has All, Available, Reserved and Rented buttons, a status query retained across pages and ten newest records per page. **Mobile** expose Maintenance as a fifth filter, already supported by the web query. Include search by tool name, serial number, brand, model and category.

| Row element | Behavior |
| --- | --- |
| Identity | Tool name opens details. Show serial number or N/A, category badge, brand and model. |
| Rate | Show `$` and two decimal places per day, including a zero rate. |
| State | Available in green, Reserved in blue, Rented in amber, Maintenance in gray. Keep the status text visible. |
| Owner or manager actions | Add Tool, Edit and eligible Delete. Show QR shortcut only with QR Codes enabled. |
| Owner, manager or floor actions | Maintenance icon and action label based on current state. Disable while Reserved or Rented. |
| Empty inventory | Tools icon and an invitation to start inventory for authorized creators. Others see a read-only explanation. |

### SHOP-05 · Add and edit a tool

| Input | Rules and interface |
| --- | --- |
| Name | Required text up to 255 characters |
| Category | Required selection of an existing category in this shop |
| Brand, model number, serial number | Each optional text up to 255. Preserve leading zeros. Serial is not required to be unique. |
| Daily rental rate | Required nonnegative amount, default 0.00, increments of 0.01. Show currency and daily unit. |
| Initial status | Required Available by default or Maintenance. Never create an already reserved or rented tool. |
| Status on edit | Web offers all four statuses and rejects a change with a Pending, Active or Overdue rental. **Mobile** show Reserved and Rented as states controlled by rental actions. Allow manual selection only between Available and Maintenance when free. |
| Description | Optional multiline details, including supplied accessories |
| Condition notes | Optional multiline text up to 2,000 characters, including wear or damage |
| Tool photo | One optional image up to 2,048 KiB. Web suggests PNG or JPG and validates an image. Show current image when editing. Keep it unless replaced. |

Offer Add Tool or Update Tool and Cancel. Validate the shop's tool cap before insertion. Saving a price change affects future rentals only. A tool with any rental history cannot be deleted, even if every rental was returned. Confirm eligible deletions. Web error copy suggests deactivation, but the current tool model has no inactive or archive status. Explain the actual restriction.

**Mobile media behavior.** Offer camera and platform photo picker, ask for access when needed, preview the chosen image, allow replacing or cancelling the selection, reduce oversized photos before upload when possible and explain validation failures. Provide a fallback if the camera is unavailable or access is denied. A failed upload must leave the existing image usable. No separate remove-existing-photo action is present on the website.

### SHOP-06 · Tool detail, maintenance and condition

Tool detail includes a category badge, name, brand and model, prominent status, serial number or N/A, daily rate, description, latest condition notes, photo when present and Back to List. Provide clear no-description and no-condition messages. Show relative time and the updater's name when known. Authorized users also see Edit Tool, the tag preview and the applicable controls below.

| Current tool state | Quick action | Condition form | Selectable at checkout |
| --- | --- | --- | --- |
| Available | Send to Maintenance | Edit notes, retain Available or choose Maintenance | Yes |
| Maintenance | Mark Available | Edit notes, retain Maintenance or choose Available | No |
| Reserved | Disabled in list, hidden in detail | Notes only, omit status | Only the associated pending pickup |
| Rented | Disabled in list, hidden in detail | Notes only, omit status | No |

- Only owner, manager and floor staff may submit either maintenance or condition changes. Quick maintenance toggles leave existing notes intact. The condition form preloads notes, allows clearing them and optionally changes an eligible status.
- Both dedicated actions record the current user and time. Web general tool create and edit can write notes without updating those fields. **Mobile** stamp every actual condition change consistently and show the full timestamp on request. The current data stores only the latest note and attribution.
- **Mobile** validate the current tool state and open rentals together on every status write. Submit the intended target status and expected record version to avoid toggling twice after a retry. Reject a stale update, refresh the screen and explain the conflict.

### SHOP-07 · Printable QR tag

Owner or manager with both Tools and QR Codes may open the QR action from the inventory row or the tool detail. Web shows a 150 px detail code and a 200 px vector code in the tag view.

- Encode exactly `ToolRentPro:ToolID:{numeric_id}`. For tool 42, the value is `ToolRentPro:ToolID:42`. Preserve existing numeric IDs or a permanent compatibility mapping.
- Center the tool name above the code. Show brand and serial number below, falling back to N/A. Keep a white quiet area and high contrast even in dark mode.
- Provide Print Tag and Back. Web invokes browser print. **Mobile** provide a print preview and native print dialog for the tag alone. Closing or cancelling returns to the same tool. Explain unavailable printing. A tag contains no customer details and grants no access.
- The website generates tags. An in-app scanner or scan-to-checkout flow is a separate product decision.

### SHOP-08 · Customer directory and profile

Owner, manager and counter staff with Customers can manage profiles. Web shows ten newest customers per page. Each row shows name, address shortened to about 30 characters, email and phone with icons or N/A, ID type and number, green Active or red Inactive badge, Edit and Delete. Empty copy invites the first registration. **Mobile** search by name, phone and email, filter by status and mask identity numbers in the directory. Use the profile to reveal details to permitted staff.

| Field | Validation and behavior |
| --- | --- |
| Full name | Required, up to 255 characters |
| Email | Optional valid email, up to 255, no uniqueness rule |
| Phone | Optional string up to 20, preserve country prefix and leading zeros |
| ID type | Optional blank, Driver License, National ID or Passport. The web backend accepts text up to 50. Preserve other legacy values on edit. |
| ID number | Optional string up to 50 characters |
| Physical address | Optional multiline text |
| Internal notes | Optional multiline text for special requirements or history. Keep off the invoice. |
| Account status | Active by default for new profiles, required Active or Inactive selector when editing |

Register Customer and Update Profile save the record. Cancel discards changes. Web uses the edit screen as the profile. It includes the ten most recent rentals by creation, with tool name, status badge, creation date and a no-history state. Link each to rental detail only when Rentals is enabled. Otherwise keep the short history read-only.

Confirm permanent deletion only when the customer has no rental history. With history, explain why deletion is unavailable and offer deactivation. Inactive customers remain in the directory and past records. They cannot be selected for a new transaction. Their outstanding tools can still be returned.

### SHOP-09 · Rental tracking

The Rentals & Returns screen lists bookings, active, overdue and completed rentals together. Web loads the latest ten by creation time with search and sorting on that page. Show New Checkout prominently. Empty copy directs staff to New Checkout. **Mobile** include search by record number, tool or customer, status filters and a clear indication of overdue records.

- The tool name opens the rental, with brand beneath it. Show customer name and phone, checkout date or “Pending checkout”, and due date or N/A. Highlight a past due date in bold red when the tool is still out.
- Use the state labels and actions below on both list and detail. Each action must remain reachable without a swipe. Recheck record, role and shop permissions on submit.
- Keep list position on return from detail. After a committed return, the web routes back to the list. **Mobile** refresh the row and show the final charge with a link to the returned record and authorized invoice.

| Stored state | Display | Action |
| --- | --- | --- |
| `Pending` | Booked, blue information badge | Check Out Booking with confirmation |
| `Active` | In Use, primary badge unless already past due | Return Tool with confirmation |
| `Overdue` | Overdue, red badge and due date | Return Tool with confirmation |
| `Returned` | Returned, green badge. Web dashboard uses Done. | Invoice when enabled. Otherwise show returned date, with no further transaction action. |

### SHOP-10 · New checkout or reservation

Use one form for the two actions. Show the selected customer, tool, fixed daily rate and due date together before submission. Preserve the staff guidance to check identification, explain safe operation, inspect existing damage and record accessories.

| Field or control | Behavior |
| --- | --- |
| Customer | Required same-shop active customer, display name and phone. Searchable mobile picker. Register New Customer only if authorized, then return to the draft with the new customer selected. |
| Tool | Required same-shop Available unit, show name and daily rate. **Mobile** also show serial number to distinguish similar units. Refresh availability before confirming. |
| Return due date | Required date after today, default tomorrow. Web date widget also allows today while server validation rejects it. **Mobile** first selectable date is tomorrow in the business time zone. |
| Security deposit | Optional nonnegative fixed amount, default 0.00. Explain that it is held separately and refundable. |
| Discount | Optional nonnegative fixed amount, default 0.00, applied on return. Only owner and manager can change it. Show a disabled zero and an approval explanation for Counter Staff. Reject positive counter submissions at the backend. |
| Rental notes | Optional multiline text for checkout condition, accessories and other internal notes |
| Process Checkout | Primary action. Issue the tool now. |
| Reserve Booking | Secondary outlined action. Reserve immediately without starting the billing clock. |
| Cancel | Exit the draft without creating a record or changing equipment availability. This does not cancel an existing booking. |

**Mobile** handle no active customers, no available tools and another device taking the selected tool before submit. Offer only permitted setup links, preserve the remaining fields and require a valid replacement. After either successful action, open the saved record. There is no pending discount approval queue or customer signature step.

### SHOP-11 · Rental detail

Use the title “Rental Record #000042” for ID 42. Pad numeric IDs to at least six digits. Arrange the screen as follows.

1. Show status and any past-due warning with a clear due date.
2. Show customer name, phone and email fallback, followed by tool name, brand, model and serial number. Hide unrelated identity and internal customer fields.
3. Show checkout date and 24-hour time or Pending checkout, due date or N/A, and returned date and time or Pending.
4. Show the stored rate, deposit, discount, late fee and emphasized total. The web uses $0.00 and “Estimated upon return” before finalization without a calculated estimate. **Mobile** show “Calculated on return” for a missing final price. Only display a final zero when actually charged zero.
5. Show internal rental notes or “No notes recorded”, plus the original processing user's name and creation date.
6. Show Check Out Booking, Return Tool or Download Invoice as allowed, and Back to List. Confirm pickup with the tool, customer and effective due date. Confirm return with the tool, customer and notice that this calculates and finalizes the charge. Display the committed result only after the backend succeeds.

### SHOP-12 · Invoice and receipt

The web downloads `invoice-{id}.pdf` through the rental list or detail. Require a Returned record, the correct shop and both Rentals and PDF Invoicing. Reject earlier states even on a direct request.

| Document area | Required content |
| --- | --- |
| Header | Shop display name in its primary color, platform name as fallback, “Rental Invoice / Receipt” title |
| Parties and reference | Customer name, phone and email. Six-digit minimum invoice number matching the rental, document date and creating staff name. |
| One item row | Tool name, brand, model, serial number, checkout and return dates and times, billed days, stored daily rate and base subtotal |
| Adjustments | Late fee when positive, fixed discount shown as a deduction when positive, emphasized Total Amount Due, refundable deposit held shown separately if positive |
| Footer | Thank-you text and notice that the computer-generated document requires no signature |

**Mobile** preview, save, share or print using the device's native controls. Handle missing viewer, render failure, cancellation and retry without altering the rental. Keep internal notes, customer ID numbers and authentication data out of the PDF. Use a readable print layout with visible table boundaries and wrapped descriptions. No paid stamp or inferred payment status.

**Web caveat.** The PDF uses the generation date and current linked customer, tool, staff and shop names. Reprinting after edits can change those labels. Its item-day calculation can also disagree with billing. For new mobile returns, retain the issued details and authoritative breakdown so reprints remain consistent. Label the issue date and any regeneration date distinctly.

### SHOP-13 · Business reports

Owner and manager with Reports see the shop's Analytics & Reports screen. The data is specific to the current shop. Show the reporting window, units and definitions near each metric.

| Component | Web computation | Mobile presentation |
| --- | --- | --- |
| Total Revenue, all time | Sum of `total_price` where status is Returned. Web calls the count of all rental records “completed”. | Green money figure and count of Returned records. Label the all-status count separately as Total rentals. Exclude deposits and open records from revenue. |
| Utilization rate | `100 × (Reserved tools + Rented tools) / all tools`, rounded to one decimal. Zero for empty inventory. Maintenance units remain in the denominator. | Show percentage and numerator over total with a short explanation. A booking contributes to utilization before checkout. |
| Top Rented Equipment | Five tools with highest counts of linked rentals across all states, including Pending. Zero-count tools can appear. | Name and count pill. Explain that bookings count. Show a useful empty message when no equipment exists. |
| Currently Overdue | Up to five Active or Overdue rentals with due time before now, sorted by due time descending | Tool, customer, highlighted due date and Overdue badge, or no overdue records. Full detail links require Rentals. |
| Revenue Trend, last 30 days | Returned records with return timestamp at or after now minus 30 days. Sum final prices by return date, ascending. Web includes only dates with returns. | Accent-filled line chart, tappable points, currency axis starting at zero, accessible data list and distinct no-revenue state. Avoid implying a payment was collected. |

The web has fixed reporting windows, no date-range picker and no report export. Mobile refreshes impacted reports after a return. Report access alone does not unlock edit, checkout or invoice actions.

### SHOP-14 · My Shop Settings

Owner only. Present two read-only groups.

- **Shop Brand & Identity** shows the display name, white-label system name, primary and secondary color swatches with hex values, a logo or “No Logo Uploaded”, and an explanation that platform administration handles changes. **Mobile** provide the configured support email as a contact action.
- **Plan & Limits** shows the plan badge, maximum users, maximum equipment and enabled features as checked chips. Web shows limits only. **Mobile** distinguish current usage from limits and show effective features, including legacy defaults and parent dependencies.

No Save or editable branding controls. The registered web update action responds with an error explaining central management. The owner cannot change the slug, branding files, CSS, plan, limits or features through another screen.

## 6. Rental rules and billing

### RENT-01 · State transitions

Use the following table for both list and detail actions. All times come from the backend. “Open” means Pending, Active or Overdue. A tool may belong to at most one open rental.

| Action | Required starting state | Rental result | Tool result |
| --- | --- | --- | --- |
| Reserve Booking | Active customer, available tool, valid future due date | New Pending record, checkout time empty, due set to end of selected day | Reserved immediately |
| Process Checkout | Same checks as reservation | New Active record, checkout now, due at end of selected day | Rented |
| Check Out Booking | Pending, associated tool Reserved or Available with no other commitment | Same record becomes Active, checkout now, apply pickup due-date rule | Rented |
| Mark overdue | Active with due time strictly before now | Overdue, preserve checkout and price inputs | Remains Rented |
| Return Tool | Active or Overdue, corresponding unit still on hire | Returned, stamp return time and persist charges once | Available |
| Send to Maintenance | Available and no open commitment | No rental change | Maintenance |
| Mark Available | Maintenance and no open commitment | No rental change | Available |

**Pickup rule.** Keep the original due time if it has not passed. When it has passed, use the end of tomorrow measured from actual pickup. The web does not shift every booking by the original duration. Preserve the original customer, unit, staff creator, notes, daily rate, deposit and discount. A Pending reservation never ages into Overdue. There is no automatic release of a missed booking.

**Overdue rule.** The daily web command `rentals:update-overdue` moves past-due Active records to Overdue when the scheduler runs. The date helper and reports can flag lateness before the stored status changes. **Mobile** derive the displayed state immediately from authoritative time for open issued rentals and run the scheduled update independently of app activity. Keep Pending and Returned out of overdue lists.

### RENT-02 · Charge calculation

Use the daily rate captured when the rental or booking was created. Calculate once using one authoritative return instant. Count elapsed time from actual pickup. The web configuration uses UTC, two-decimal dollar amounts and `decimal(10,2)` money columns. Keep those conventions until the currency and time zone decision in section 9.

```text
billed_days = max(1, ceil((returned_at - checkout_at) / 24 hours))
base        = billed_days × captured_daily_rate
late_days   = max(0, ceil((returned_at - due_at) / 24 hours))
late_fee    = round_to_cents(late_days × captured_daily_rate × 0.50)
final_total = max(0, base + late_fee - discount)
```

The base charge includes time after the due instant. Lateness adds 50% per started late day. Round the combined late fee to cents, with half cents rounded up. Discount is a fixed amount. Deposit changes neither rental revenue nor the final charge. Record it separately without assuming a refund, payment or balance settlement.

| Example at $25 per day unless stated | Base | Late fee | Discount | Deposit held | Final charge |
| --- | ---: | ---: | ---: | ---: | ---: |
| Returned within an hour, on time | $25.00 | $0.00 | $0.00 | $10.00 | $25.00 |
| Exactly 24 hours, on time | $25.00 | $0.00 | $5.00 | $0.00 | $20.00 |
| 24 hours and one second, on time | $50.00 | $0.00 | $0.00 | $0.00 | $50.00 |
| 30 hours out, one hour late | $50.00 | $12.50 | $5.00 | $10.00 | $57.50 |
| 55 hours out, 25 hours late | $75.00 | $25.00 | $0.00 | $20.00 | $100.00 |
| One billed day and an excessive discount | $25.00 | $0.00 | $40.00 | $0.00 | $0.00 |
| Two billed days at $9.99, one started late day | $19.98 | $5.00 | $0.00 | $0.00 | $24.98 |

**Mobile reconciliation.** Store every monetary amount in Cloud Firestore as an integer number of minor currency units (cents). Calculate the return charge in a trusted Cloud Function using integer arithmetic, check supported ranges and round half cents up. Persist billed days, subtotal, late days, late fee, applied discount and final total with the return. The web PDF independently uses `max(1, diffInDays)` without the return controller's ceiling. Generate the mobile PDF, rental detail and reporting totals from the same committed values. Preserve historical finalized totals on import. Flag mismatches for review instead of changing issued charges.

### RENT-03 · Failure, retries and concurrency

- Treat checkout, booking, pickup and return as single backend transactions. Lock or otherwise serialize changes to the relevant tool and rental. Re-read membership, customer eligibility for new rentals, tool state and rental state before committing. The web locks the tool on creation and pickup, but its return guard runs before the transaction.
- The backend sets the shop, creator, clock, applicable rate and computed amounts. Reject contradictory states, negative amounts, unsupported actions, out-of-range amounts and cross-shop references. A failure leaves both the tool and rental unchanged.
- If two devices request the same available unit, only one may succeed. The loser sees the latest state and can pick another unit. If a repeated request arrives after a timeout, a stable request identifier must return the first outcome without creating another record or recomputing a price.
- Reject returning Pending, returning an already Returned record and picking up any non-Pending record. Do not allow pickup of a tool in Maintenance or rented to someone else. Do not put a reserved or rented tool into maintenance. A successful return makes the tool Available. A subsequent inspection can put it into Maintenance.
- If the rate changed while a new rental form was open, show the new rate for confirmation before committing. Never silently alter a saved booking's rate. Keep the original creator as Processed By even if a different staff member performs pickup or return. Record the actual actors separately for mobile audit purposes.

## 7. Data and backend

The current web route set provides HTML, redirects, form submissions and a PDF. The Flutter apps will use authenticated Firebase services for the following operations. Both apps use the same production Firebase project, so new rentals, shop configuration, permissions and inventory changes are visible to the appropriate accounts immediately after refresh. Use a separate development project and the Local Emulator Suite for isolated testing.

### DATA-00 · Firebase architecture

| Component | Responsibility |
| --- | --- |
| FlutterFire (`firebase_core`) | Register the Admin and Shop Android/iOS apps separately in the same Firebase project. Generate platform configuration with the FlutterFire CLI. Use distinct package names, bundle IDs and app-specific recovery routing. |
| Firebase Authentication (`firebase_auth`) | Email/password accounts, identity UID, password recovery, reauthentication, disable/enable and session handling. |
| Cloud Firestore Standard edition | Single default document database containing shops, memberships, users, customers, equipment, rentals, counters, reporting summaries and settings. |
| Cloud Functions for Firebase, second generation (`cloud_functions`) | Trusted TypeScript backend for protected reads, all business mutations, privileged Auth administration, billing calculations, summaries and media authorization. Use callable functions for app operations and the Firebase Admin SDK only on the server. |
| Cloud Storage for Firebase | Shop logos, favicons, inventory photos and optional generated thumbnails. Store object paths in Firestore rather than image binaries or public download tokens. |
| Firebase App Check (`firebase_app_check`) | Attest both registered apps and enforce App Check on production callable endpoints. Check the verified app ID and the account's permitted app independently. |
| Cloud Scheduler | Invoke the overdue maintenance function on the existing daily schedule, with immediate effective overdue status on reads. |
| Firebase Local Emulator Suite | Local Auth, Firestore, Functions and Storage testing, including access control and concurrent rental operations. |

Use Firebase-managed infrastructure for backend operations. Hosting the original Laravel website separately is optional during migration. The backend uses server identities with limited IAM access and automatically managed credentials. Keep business operations shared between the two Flutter apps. Configure the client region to match the callable functions and choose Firestore, Functions and Storage locations with latency and pricing in mind. [FlutterFire setup](https://firebase.google.com/docs/flutter/setup) · [Callable functions](https://firebase.google.com/docs/functions/callable) · [App Check](https://firebase.google.com/docs/app-check) · [Scheduled functions](https://firebase.google.com/docs/functions/schedule-functions)

### DATA-01 · Records to preserve

All business records use stable IDs and Firestore timestamps for creation and updates. Maintain the numeric references used by printed tags and invoices even if Firestore uses string document IDs. Firebase Authentication UID is the identity key for accounts. The tables below describe the existing records and their new document locations.

| Record | Existing data to carry forward | Ownership and relationships |
| --- | --- | --- |
| Shop (`tenants`) | Name, unique slug, logo, favicon, primary and secondary colors, system name, custom CSS, plan, user and tool limits, active status, nullable feature list | Platform managed. Parent of assigned users, categories, tools, customers and rentals. |
| Role (`roles`) | Display name and unique role slug | Five seeded roles. No role designer in the web interface. |
| Platform or shop account (`users`) | Name, globally unique email, email verification timestamp where present, role, optional shop ID, active flag, last login | Map to a managed authentication identity. Keep prior rental and condition attribution. Never expose password hashes or migrate browser sessions to phones. |
| Category (`categories`) | Shop ID, name, slug | One category has many tools. Reject deletion while referenced. |
| Tool (`tools`) | Shop and category IDs, name, brand, model number, serial number, description, daily rate, status, image, latest condition notes, update time and updater ID | Category and updater must belong to this shop. Updater can be absent. Preserve condition history fields when the actor is unavailable. |
| Customer (`customers`) | Shop ID, name, email, phone, ID type and number, address, notes, active flag | Many rentals per customer, no login requirement |
| Rental (`rentals`) | Shop, customer, tool and original processor IDs, checkout, due and return timestamps, daily rate, deposit, discount, late fee, total price, status and notes | One unit per row. Checkout may be empty for Pending. Returned time and final charge stay empty until return. |
| Global settings (`settings`) | Unique keys `platform_name`, `support_email`, `default_plan`, `maintenance_mode` and their values | Super Admin writes. Expose only required display values to unauthenticated screens. |

#### Cloud Firestore collection layout

| Document path | Required contents |
| --- | --- |
| `users/{uid}` | Server-managed profile, role slug, shop ID or null for Super Admin, active flag, provisioning status, revocation timestamp, processed rental count, legacy ID, last login and timestamps. Email/password credentials remain in Firebase Authentication. |
| `shops/{shopId}` | Shop identity, slug, branding and storage paths, plan, limits, active flag, feature allowlist, usage counters and timestamps. |
| `shopSlugs/{normalizedSlug}` | Unique slug reservation pointing to its shop. Create or change this with the shop document in a transaction. |
| `shops/{shopId}/categories/{categoryId}` | Category name, slug, associated tool count and timestamps. |
| `shops/{shopId}/tools/{toolId}` | Category ID, tool fields, integer rate, storage object path, status, nullable `openRentalId`, condition attribution and rental history count. |
| `shops/{shopId}/customers/{customerId}` | Customer profile, contact and ID details, active flag, rental count and timestamps. |
| `shops/{shopId}/rentals/{rentalId}` | Customer, tool and processor references, historical numeric invoice reference, status, date timestamps, integer money fields, finalized charge and invoice snapshot, condition notes and transition metadata. |
| `shops/{shopId}/stats/current` | Inventory status counts, category/customer counts, rental counts and returned revenue. The callable returns only metrics permitted for the role. |
| `shops/{shopId}/dailyRevenue/{dateKey}` | Return-day charge sum and number of completed rentals. Update transactionally when each rental is finalized. |
| `platformStats/current`, `platformStats/current/months/{monthKey}` | Aggregate shops, active shops, users, active Super Admin count, plan counts and new shop counts grouped by month. Only Admin sees platform analytics. |
| `settings/global` | Platform name, support email, default plan and maintenance flag. Return a limited public configuration for sign-in. |
| `roles/{roleSlug}` | Seeded role names and descriptions. Authorization comes from the protected role assignment, not the label. |
| `operations/{operationId}` | Server-owned request status, actor, shop, request fingerprint, result reference and timestamps for retries. |
| `auditEvents/{eventId}` | Server-owned audit records for privileged changes and transaction events. |
| `legacyToolIds/{numericId}`, `legacyRentalIds/{numericId}` | Global, unique lookup mapping from existing printed numeric identifiers to the shop-scoped document. |
| `sequences/{referenceType}` | Server-owned next numeric tag or invoice reference, initialized beyond all imported values. |

Use string document IDs for internal references and preserve a stable globally unique numeric tag/invoice identifier. Allocate new numbers with a server-owned transactional sequence and initialize it beyond imported IDs. Validate references within the shop's subcollections. Firestore does not enforce relational foreign keys. Maintain dependency counters for category tools, customer rentals, tool rentals and staff history inside the same transactions as the related changes. Retain historical references and snapshot names needed for rendering. For deleted shops explicitly enumerate descendants and media, since removing a parent document does not remove its subcollections. Use a resumable job with a restricted deletion state and progress, subject to ADM-02 and the retention decision.

Keep indexed list summaries small. Use denormalized display fields or bounded server lookups for tool, customer and staff names in rental pages, preserving issued invoice snapshots separately. Read or update the underlying documents as needed when a name changes. Avoid copying customer identity numbers or private notes into search and reporting summaries.

**Mobile additions** include request identifiers for retry safety, concurrency versions for mutable records, finalized monetary and invoice snapshots, and an event history for privileged changes and rental transitions. Identify actor, shop, action, object, timestamp and result. Never log secrets, full customer IDs, password reset URLs, private notes or invoice contents. There is no current web audit-log screen.

### DATA-02 · Required backend operations

| Operation group | Inputs and result | Enforcement |
| --- | --- | --- |
| Session and access | Sign in, refresh, sign out, send recovery, reset or confirm password. Fetch app identity, role, shop, flags, branding, limits, maintenance notice and server time. | Verify active account and app. Shop role requires an active assignment. Invalidate stale grants. |
| Platform summaries | Platform counts, monthly shop creation, plan distribution, scoped shop inspection totals and recent 20 | Global admin only. Aggregate on the server and limit the selected shop's detail fields. |
| Shop configuration | Search, page, create, edit, change status, retrieve effective features and usage, delete eligible shops | Global admin only. Validate unique slug, limits, file references, feature list and retention checks. |
| Accounts | Platform user operations, owner-managed staff operations, password changes, roles, status, eligible deletion | Separate global and shop permissions. Enforce quotas, account protection, history and credential rules. |
| Platform and shop settings | Read or save global keys, fetch owner view of own shop settings | Global writes only. No shop write operation. |
| Inventory | List, search, filter, read detail, category choices, create, edit, delete, condition and maintenance changes, QR tag data | Apply per-operation flags, role, ownership, capacity and open-rental checks. |
| Customers | List, search, add, edit, change status, get limited history, delete eligible profiles | Limit sensitive fields to allowed customer operations. Only expose required picker data during checkout. |
| Rental operations | Active customer and available tool choices, list and detail, create booking, issue immediately, pick up, return and retrieve invoice | Enforce RENT-01 through RENT-03. Generate invoices only for authorized completed rentals. |
| Shop analytics | Dashboard totals, inventory distribution, permitted recent five, returned revenue, utilization, top five, overdue five and daily trend | Independently scope each result to role, module and shop before sending it. |
| Background work | Overdue transition, media replacement cleanup, controlled backup and restore procedures | Run without requiring an open phone app. Repeated jobs must be safe. |

**Mobile errors.** Return a stable reason, user-safe message, any field errors and retry guidance. Distinguish invalid input, expired session, inactive account or shop, insufficient role, feature disabled, plan limit, missing or inaccessible record, stale data, duplicate submission, tool unavailable, upload failure and temporary service failure. Do not return another shop's record to explain a rejection.

#### Firebase implementation of critical operations

- **Accounts and quotas.** Use Firebase Admin SDK account operations only in trusted functions after checking the caller's scope and role. Disable public user creation and self-deletion in the Authentication configuration. Seed the first Super Admin through an authorized setup operation. A valid Auth UID alone grants no business access. During account provisioning, reserve capacity and a stable operation ID in Firestore, create the Auth account in a disabled state, establish the profile and counters, then activate the account if required. Firebase Auth and Firestore changes are separate operations. Persist progress and reconcile partial failures with idempotent retries. Apply the same approach to email/password edits, deactivation, reactivation, reassignment and deletion. Enforce passwords of at least eight characters. Revoke sessions and deny access promptly when permissions change. Protect the last active Super Admin with a transactional guard. [Firebase Admin user management](https://firebase.google.com/docs/auth/admin/manage-users) · [Auth user self-service controls](https://firebase.google.com/docs/auth/users)
- **Inventory and rental transactions.** In one Firestore server transaction, read the current account, shop and target records, confirm limits, role, flags and versions, and check the request's operation ID. Set the tool's `openRentalId` during booking/checkout and require it to match during pickup/return. Clear it on successful return. Write the rental, corresponding tool status, counters, finalized invoice data and operation result together. A retry returns the previous result to the authorized caller. Do not send mail, call Auth or upload media from inside an automatically retried transaction. Use a backend clock for dates and calculations. [Firestore transactions](https://firebase.google.com/docs/firestore/manage-data/transactions)
- **Daily overdue processing.** Schedule an indexed query for Active rentals past their due instant across shops, in bounded pages. Transactionally recheck each rental before updating it. Overlapping executions must be safe, including a return that happens while the job runs. The effective status shown to users is calculated on read as well.
- **Reports.** Maintain per-shop usage/status counts, tool rental counts and daily completed charge summaries in the same transactions as the relevant business operation. Maintain platform plan counts and monthly creation summaries when shops change. Retrieve the fixed recent-five and recent-20 lists from indexed queries. Query active/overdue due dates, top tool counts and the daily revenue window by their indexed fields. Use Firestore aggregation queries or periodic reconciliation to verify maintained totals. The authoritative rental documents retain every finalized charge. Chart counts and role-specific projections are prepared server-side. [Firestore aggregation queries](https://firebase.google.com/docs/firestore/query-data/aggregation-queries)
- **Directory searches.** Use cursor pagination with stable sorting and composite indexes for status, plan, role, created time, due time and normalized directory fields. Search names, brand, model and category using normalized word prefixes. Support exact and prefix matches for phone, email, serial and IDs as appropriate. Index searchable terms or use scoped, bounded server queries across the authorized directory and merge results before paginating. Debounce input. If general substring matching is required, implement a scoped search index or dedicated search provider after reviewing costs and access. Native text search requires Firestore Enterprise, while this design chooses Standard to target its free quotas. [Firestore text search](https://firebase.google.com/docs/firestore/enterprise/text-search)
- **Media and invoices.** Validate and authorize the upload through a callable before saving. Write files under unique shop-scoped object paths, verify the content type and actual image content, then commit the path on the record. Retain the previous image until the replacement is committed. Reconcile interrupted uploads and remove unreferenced objects. Serve protected images through an authorized request, with bounded bytes or short-lived access for each object. Generate PDFs on the device from a server-authorized finalized invoice snapshot, so repeated previews do not consume permanent Storage space. The snapshot grants only the fields allowed by SHOP-12.

### DATA-03 · Security, storage and availability

These are mobile requirements. They do not imply that the current website already provides them.

- Apply deny-by-default Firestore and Storage Security Rules. Both apps access protected business data and file content through callable functions that return authorized projections. Direct client writes to business documents, quota counters, roles, calculated totals, settings and audit data are denied. Keep any explicitly public branding objects separated from protected shop media. Server Admin SDK calls bypass Firestore Rules, so each protected function must check the verified Firebase UID, App Check app ID, current account membership, active state, shop, role and feature before every operation. The attested unauthenticated sign-in configuration endpoint exposes only platform name, support email and maintenance notice. Neither app contains a service account key or other privileged secret. [Firestore security rules for queries](https://firebase.google.com/docs/firestore/security/rules-query) · [Storage security rules](https://firebase.google.com/docs/storage/security)
- Use server-owned profile data for authorization. If custom Auth claims are added for routing hints or rules optimization, always recheck current membership and shop state so outdated tokens cannot grant old permissions. Enforce app pairing at callable endpoints. Use Firebase session revocation and the profile's revocation timestamp, and validate token age on protected requests. Treat the Firebase configuration bundled with each app as public configuration.
- Expose only necessary fields to each feature. Protect customer identifiers, contact details and internal notes. Keep private documents out of public buckets. Limit shared files to an explicit user action, clear temporary previews after use and explain that exported copies remain under the recipient's control.
- Web uploads currently use generated filenames under `public/uploads/logos`, `public/uploads/favicons` and `public/uploads/tools`. Resolve existing absolute links, `uploads/` and `storage/` paths and older relative paths. Copy and verify media before retiring an old location. Keep public branding separate from shop equipment media. Validate content as well as filename and size.
- Use encrypted connections. Protect stored session material, clear prior account data before a new login and revalidate access before showing protected content on resume. Restrict access to an inactive shop even if an earlier session is still on the device.
- Assume online operation for writes. Show connectivity state. Disable booking, issue, return, account and inventory writes when disconnected. Keep safe in-progress form data in memory. After an uncertain callable response, check the original operation before offering retry. Use memory-only protected data caching by default and avoid queued offline Firestore writes. Discard cached shop data on access changes and logout.
- Use paged results, small thumbnails, maintained summary documents and server-side aggregation. Download a full document only on demand. Refresh on entry, resume, pull to refresh and successful writes. If live updates are added, authorize their scoped projections independently and stop inactive listeners to reduce read usage.
- Track Firestore document and index reads/writes, storage size, media usage, data transfer and function costs across both apps. Compress tool photos, generate PDFs on demand and avoid loading entire directories for summaries. Establish an explicit backup schedule for records and media, verify a restore on isolated data and document recovery ownership. The next section defines the low-cost operating target.

### DATA-04 · Firebase costs and long-term low-cost operation

**Target.** Develop locally using the Firebase Local Emulator Suite and use Spark for hosted Auth and Firestore prototypes where appropriate. Full production feature parity requires the Blaze pay-as-you-go plan with a linked billing account because both deployed Cloud Functions and Cloud Storage require it. Those services include no-cost usage allowances, subject to pricing and region. Both apps and all shops share the project's quotas and billing. A $0 monthly bill is an operating target rather than a guaranteed plan price. [Firebase plans](https://firebase.google.com/docs/projects/billing/firebase-pricing-plans) · [Cloud Storage billing requirements](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024) · [Cloud Functions pricing](https://firebase.google.com/docs/functions/faq-and-troubleshooting)

Current Cloud Firestore Standard free allowances for one database per project:

| Resource | No-cost allowance |
| --- | ---: |
| Stored documents and indexes | 1 GiB |
| Reads | 50,000 daily |
| Writes | 20,000 daily |
| Deletions | 20,000 daily |
| Outbound transfer | 10 GiB monthly |

Reads include billable index and Security Rules reads where applicable. Authentication also has operation and email delivery limits. Use the email/password provider and avoid SMS charges. Check the chosen Storage bucket region for its storage, operation and transfer allowances before provisioning, and check Cloud Functions compute, networking, build, Artifact Registry and scheduler usage separately. Managed Firestore backup and restore features can incur costs. [Firestore pricing](https://firebase.google.com/docs/firestore/pricing) · [Authentication limits](https://firebase.google.com/docs/auth/limits) · [Firebase pricing](https://firebase.google.com/pricing)

- Keep one default Firestore database for the two production apps, with per-shop isolation in data and authorization. Use a separate emulator or isolated development project. Avoid running development loops against production.
- Keep directory pages bounded, cache authorized results only for the active session, debounce searches and fetch thumbnails before full images. Render summary metrics using small aggregate documents. Keep only necessary query indexes and exclude large notes, snapshot contents and unqueried fields from indexing where appropriate.
- Set appropriate function instance, timeout and concurrency limits, with no minimum warm instances initially. Use bounded scheduled batches and idempotent operations. Set deployment artifact cleanup and measure media replacement cleanup.
- Configure usage reporting, billing budget notifications and service-specific spend caps where available. Budget alerts alone do not stop charges. Firestore and Storage usage must be monitored separately. The owner of the Firebase project reviews estimated reads/writes and transfer per shop and per day, reset/email quotas, function usage and monthly spend. Set thresholds below the free allowances so usage growth is visible early. Test that limits, quotas and temporary service failures produce useful app feedback.
- Confirm the billing decision before production release. A strict Spark-only requirement would require an independently hosted trusted backend and alternative media hosting for full functionality, or a change of scope. Never bypass access checks or store images as base64 in Firestore merely to avoid enabling billing. Confirm any such change before implementation. [Avoid surprise bills](https://firebase.google.com/docs/projects/billing/avoid-surprise-bills) · [Budget alerts and caps](https://firebase.google.com/docs/projects/billing/budget-alerts)

### DATA-05 · Migration and cutover checks

If existing shop data is retained, use the following release checklist.

1. Take a restorable copy of the original database and uploaded media. Rehearse on an isolated copy. Choose one authoritative backend for writes during transition.
2. Map roles and shops into Firestore, then provision Firebase Authentication identities and UID-based profiles, followed by categories, customers, tools, rentals, settings and Storage objects. Use a verified, supported password-hash import if the existing credentials qualify, or a controlled account activation/password-reset flow. Convert money to integer minor units without floating-point rounding errors. Preserve IDs used by tags and invoices, initialize new reference sequences and map numeric legacy references to Firebase documents.
3. Report orphaned accounts, invalid role assignments, cross-shop references, unavailable files, bookings without reserved tools, duplicate open rentals, discrepancies in returned charges and shops over their limits. Resolve exceptions explicitly.
4. Rebuild Firestore counters, open-rental pointers, search fields and reporting summaries from verified records. Compare counts by shop, role, active state and rental status, totals of returned charges, effective flags, current usage, image resolution and representative invoice and tag outputs. Check that blank optional fields and legacy null flags survive.
5. Rehearse cutover and rollback. Reconcile changes made after the first copy before enabling mobile writes. Avoid separate web and mobile inventories that can both rent out the same unit.

## 8. Acceptance tests

These are test cases for the proposed mobile release. The web test results in section 10 cover only part of this list. Run permission checks through both the UI and backend using test accounts in two shops. Use a controllable server clock for billing tests.

### Shared access and Admin

| Test | Scenario | Expected result |
| --- | --- | --- |
| QA-01 | Try all five roles in both apps, including through a saved link | Each valid user reaches only the correct app and permitted screens. A missing role or missing required shop has no data access. |
| QA-02 | Disable an account or its shop during use, then refresh and attempt a write | Access stops, protected data clears and the attempted change fails. Reactivating a shop leaves individually disabled users disabled. |
| QA-03 | Use wrong credentials repeatedly, request recovery, reuse an expired or consumed link, then reset successfully | Throttle feedback and retry are available, recovery rejects invalid links and a new password works only with valid access. |
| QA-04 | Exercise remembered and non-remembered login, revoke access, sign out and use device Back | Retention matches the declared policy. Revocation wins over remembered login. No protected screen returns after logout. |
| QA-05 | As Shop A, request Shop B records through search, IDs, links, related selectors, files, reports and mutations | No private rows, counts, media, invoices or changes cross the boundary. |
| QA-06 | Create an empty shop, try duplicate slug, malformed color, unsupported file, zero quota and unchecked flags | Invalid fields are identified without data loss. A valid shop saves once. Empty feature selection remains empty. Owner creation is a separate step. |
| QA-07 | Compare legacy null flags, empty flags and partial flags. Enable QR alone or invoicing alone | Null enables seven defaults, empty enables none, dependent actions require their parents. Both UI and backend agree. |
| QA-08 | Change platform name, support address, maintenance switch and default plan | Notice appears in both apps without locking out users. Future shops inherit the new default. Existing plans and custom names are unchanged. |
| QA-09 | Create owners and staff from Admin, try role and shop mismatches, duplicate email, self-delete or removal of the only active Super Admin | Valid assignments work, invalid combinations fail and the platform keeps an active administrator. Blank edit password preserves login. |
| QA-10 | Fill the last user or tool slot from two devices. Include an inactive user and a tool in maintenance. Lower the limit below usage. | Exactly one final slot is assigned. Both Admin and Shop respect the cap. Existing records remain usable and additions pause. |
| QA-11 | Inspect a shop with 21 or more rentals, including a Pending booking, an Overdue record and an older return outside the latest 20 | No null-date error. Correct badges, 20 recent rows, separately labeled sample and all-time totals. No records from the other shop. |
| QA-12 | Compare dashboard counts with active and inactive shops in different plans and creation months | Correct monthly new-shop counts, distribution and global user count. No invented uptime. |
| QA-13 | Cancel shop deletion, attempt with unresolved rentals and then test the approved retention policy on disposable data | Cancel leaves data unchanged. Open obligations block removal. No unrelated shop or user changes. |

### Shop operations and billing

| Test | Scenario | Expected result |
| --- | --- | --- |
| QA-14 | Owner creates all three staff roles. Manager tries to manage staff. Owner attempts to change another owner through Staff. | Only eligible non-admin accounts are manageable. Manager has neither Staff nor Settings access. |
| QA-15 | Create and rename a category, assign a tool and try to delete the category | Slug regenerates, linked tool remains and deletion is blocked until empty. |
| QA-16 | Create a tool with no category, a foreign category, a negative rate, very long notes or an oversized photo | Each invalid input fails. A valid free tool saves. Edit without replacement keeps the old photo. |
| QA-17 | Filter inventory by each status. As Floor Staff, update condition while the tool is rented and after return. | Notes can change with attribution while rented. Status is locked until return. Maintenance then removes the unit from availability. |
| QA-18 | Open and print the tag for existing tool 42, then disable QR and retry | Printed value decodes to `ToolRentPro:ToolID:42`. Unauthorized generation and printing are blocked. Inventory browsing still works. |
| QA-19 | Register a customer from checkout, edit the profile, create 11 rentals, disable Rentals and deactivate the customer | Draft resumes, history shows newest ten, disabled links do not open, inactive profile is excluded from new rentals. Existing obligations can be returned once Rentals is enabled. |
| QA-20 | Try deleting a tool, customer or staff user with a returned rental, then delete unreferenced records | Historical references survive. Authorized and confirmed deletes work only for eligible records. |
| QA-21 | Disable Customers and Tools but retain Rentals for Counter Staff | Existing active customers and available tools remain selectable through limited pickers. Registration and inventory management are inaccessible. |
| QA-22 | Attempt a due date of today, inactive customer, stale availability or a positive counter discount | Server rejects each invalid request without changing inventory. Owner and manager can set a fixed discount. |
| QA-23 | Reserve a tool, change its catalog rate and pick up before the due date. Repeat with an expired due date. | Pending reserves without starting billing. Pickup starts at actual time, retains captured rate and original valid due date, or resets an expired due date to tomorrow's end. |
| QA-24 | Check out directly, cross the due instant before the daily job and run the job twice | Immediate Active and Rented states, timely overdue UI, one persisted Overdue transition. Pending and Returned remain untouched. |
| QA-25 | Race two checkouts on one available tool. Retry after a lost response and submit two returns. | One open rental, one final price, one return timestamp and one available unit. No second charge or orphaned booking. |
| QA-26 | Try returning Pending, picking up Returned or generating an invoice before return | Each action is unavailable and rejected at the backend. No state changes. |
| QA-27 | Reproduce every billing example in section 6 and test return exactly at due time and one second later | Stored total, screen and PDF reconcile to the cent. No fee at the exact due instant. A started late day incurs the fee. |
| QA-28 | Return a tool, edit related names later, reprint the PDF, cancel sharing and turn off invoicing | Issued values stay consistent. No customer ID or internal notes appear. Cancellation leaves charges intact. Disabled invoices cannot be downloaded again. |
| QA-29 | Populate four tools, one per state, with mixed rental states and returns spanning 31 days | Utilization is 50.0%. Completed count and all-time revenue use Returned only. Trend uses the defined window. Top tools and overdue entries follow their own ordering rules. |
| QA-30 | Open My Shop Settings and try a direct branding change, then change the logo as Super Admin | Owner sees accurate read-only values. Owner write fails. Admin change appears after refresh. |

### Device and release checks

| Test | Scenario | Expected result |
| --- | --- | --- |
| QA-31 | Use a record outside the first page, change sorting, navigate away and return | Full-scope search finds the record. Filters, scroll and order persist. Clear restores the default list. |
| QA-32 | Switch light, dark and automatic modes, change system theme and restart both apps | Preference persists independently. Charts, forms, warnings and branded controls remain readable. |
| QA-33 | Use a small screen, large text, assistive reading, reduced motion and an on-screen keyboard | Labels, amounts, validation, charts, actions and confirmation dialogs remain accessible without hover or color alone. |
| QA-34 | Deny camera access, cancel the file picker, fail an upload, open a missing image and cancel printing | Fallbacks work. Existing files and records stay intact. Partial uploads are recoverable or cleaned up. |
| QA-35 | Lose connectivity before submission, during a write and on refresh | App distinguishes unsent, uncertain and confirmed changes, offers a safe retry and avoids stale success or false zero counts. |
| QA-36 | Restore a trial migration with two shops, historical IDs, legacy paths and active rentals | Shop-level reconciliation passes, printed references still resolve, active rentals can be returned and no cross-shop data appears. |
| QA-37 | With Firebase emulators, test direct SDK/REST reads and writes to Firestore and Storage, unauthenticated callable requests and stale role tokens. Validate actual App Check enforcement and mismatched app registration in the isolated staging project. | Private collections and media are protected. Callables enforce verified identity, expected app, current role and active shop. |
| QA-38 | Interrupt Firebase Auth account provisioning, quota reservation, deactivation, media replacement and shop cleanup at different stages | No unapproved account obtains data access. Retries reconcile partial states without duplicate accounts, quota leakage, lost images or orphaned active rentals. |
| QA-39 | Count Firestore reads and writes for pagination, reports and repeated refreshes using realistic synthetic shop data. Simulate exhausted quota or unavailable functions. | Cursor queries and summaries limit usage. Offline or unavailable writes report failure or uncertain status accurately. Project usage stays measurable and safe retries are available. |
| QA-40 | Exercise two apps using one Firebase project with separate app registrations, change permissions, and sign in or recover an account in both | Both apps see the correct shared business state. Account and app routing rules, password reset links, account suspension and 30-day session policy behave consistently. |

## 9. Decisions and exclusions

The proposed defaults keep the two apps usable without silently changing existing contracts. Confirm these choices before production rollout.

| Decision | Proposed default | Why it matters |
| --- | --- | --- |
| Currency and business day | Preserve the existing dollar display and UTC business dates during migration. Confirm the actual currency code and each shop's intended time zone before live billing. | The website displays `$` without storing a currency code. A different cutoff changes due dates and late fees. |
| Shop deletion and retention | Use deactivation as the normal path. Keep permanent deletion protected and disabled for historical data until retention, backups and recovery are agreed. | Web deletion is destructive. Historical records can include customer identity details and issued charges. |
| Uncollected bookings | Preserve Pending until pickup. Decide whether to add cancellation, expiry or a controlled release of the tool. | Current bookings can keep a unit reserved indefinitely. Cancelling the entry form does not release a saved reservation. |
| Plan downgrades and module removal | Preserve existing data, warn about open business and require explicit re-enablement to use a disabled module. | Disabling Rentals can prevent returns. A decision to permit return-only access would change existing permissions. |
| Historical invoices | Retain original totals and identifiers. Freeze new issue details at return. Review imported discrepancies separately. | Current web reprints use linked data and an independent display calculation. |
| Backend and launch | Two Flutter apps on a shared Firebase project using Firebase Authentication, Firestore Standard, Cloud Functions and Storage. Confirm device launch order, migration versus a fresh start, ongoing web access, recovery email delivery, Blaze billing decision, region and backup ownership. | Full mobile functionality requires billing-enabled Firebase services. A rebuilt Shop app and a live website need the same authoritative inventory if both accept transactions. |

**Outside current web parity.** There is no customer app, public self-registration, employee shop switcher, admin impersonation, custom role builder, booking calendar, saved-booking cancellation, rental extension, multi-tool basket, partial return, stock quantity, multi-photo gallery, QR scanner, service schedule, tool retirement flow, damage-fee workflow, payment collection, deposit refund ledger, tax calculation, automatic plan billing, report export, push reminders or offline write synchronization. These require separate scope decisions. The website's introductory copy and older project notes alone do not establish working features.

## 10. Web evidence

Source inspection covered 69 registered application routes and 42 Blade templates. The routes include 11 shared, 18 Admin and 40 Shop routes. A single screen can use multiple routes, including form submissions and redirects. The inventory also includes a denied update and three unimplemented detail actions.

The [route definitions](routes/web.php) and `php artisan route:list --except-vendor` give the following breakdown. A six-route resource includes list, create form, store, edit form, update and delete. A seventh resource route is a generic detail request. The template names below are relative to [resources/views](resources/views) with the `.blade.php` suffix omitted.

| Requirements | Web path group | Routes | Templates and behavior |
| --- | --- | ---: | --- |
| AUTH-01–04, AUTH-07 | `/`, `/home`, `/login`, `/logout` | 5 | `welcome`, `home`, `auth/login`. Login includes GET and POST. Home routes recognized roles to their dashboards. |
| AUTH-05–06 | `/password/*` | 6 | `auth/passwords/email`, `reset` and `confirm`. Request, send, token form, reset and two confirmation routes. |
| ADM-01 | `/super-admin/dashboard` | 1 | `super-admin/dashboard` |
| ADM-02–04 | `/super-admin/tenants` | 8 | `super-admin/tenants/` index, create, edit, inspect. Six resource operations, inspect and an unimplemented generic show. |
| ADM-05 | `/super-admin/users` | 7 | `super-admin/users/` index, create, edit. Generic show unimplemented. |
| ADM-06 | `/super-admin/settings` | 2 | `super-admin/settings/index`, read and update |
| SHOP-01 | `/shop/dashboard` | 1 | `shop-admin/dashboard` |
| SHOP-02 | `/shop/staff` | 6 | `shop-admin/staff/` index, create, edit |
| SHOP-03 | `/shop/categories` | 6 | `shop-admin/categories/` index, create, edit |
| SHOP-04–07 | `/shop/tools` | 10 | `shop-admin/tools/` index, create, edit, show, qrcode. Full resource plus maintenance, condition and tag. |
| SHOP-08 | `/shop/customers` | 7 | `shop-admin/customers/` index, create, edit. Generic show unimplemented. |
| SHOP-09–12, RENT-01–03 | `/shop/rentals` | 7 | `shop-admin/rentals/` index, create, show, invoice. List, two checkout-form routes, detail, booking pickup, return and invoice. |
| SHOP-13 | `/shop/reports` | 1 | `shop-admin/reports/index` |
| SHOP-14 | `/shop/settings` | 2 | `shop-admin/settings/edit`. GET displays settings and PUT refuses changes. |

**Template reconciliation.** Six shared screens, nine Admin templates and 21 Shop templates including the invoice account for 36 files. The other six are `layouts/app`, `layouts/admin`, `partials/theme-head`, `partials/theme-toggle` and the unused `auth/register` and `auth/verify` templates. Use Inspect for shop detail and the edit forms for platform user and customer profiles. No mobile workflow depends on an unimplemented generic show route.

### Source map and verification limits

- **Access and authentication** use [login](app/Http/Controllers/Auth/LoginController.php), [home routing](app/Http/Controllers/HomeController.php), [role checks](app/Http/Middleware/CheckRole.php), [feature checks](app/Http/Middleware/CheckFeature.php), [shop session selection](app/Http/Middleware/TenantScope.php), [query scope](app/Scopes/TenantScope.php), [record ownership](app/Traits/BelongsToTenant.php) and [feature defaults](app/Models/Tenant.php).
- **UI and branding** use the [public layout](resources/views/layouts/app.blade.php), [workspace layout](resources/views/layouts/admin.blade.php), [theme initialization](resources/views/partials/theme-head.blade.php), [appearance control](resources/views/partials/theme-toggle.blade.php) and [theme styles](public/assets/css/theme.css).
- **Admin** uses [platform controllers](app/Http/Controllers/SuperAdmin) and [Admin templates](resources/views/super-admin). **Shop** uses [shop controllers](app/Http/Controllers/ShopAdmin) and [Shop templates](resources/views/shop-admin).
- **Billing and reporting** use the [rental controller](app/Http/Controllers/ShopAdmin/RentalController.php), [invoice layout](resources/views/shop-admin/rentals/invoice.blade.php), [report calculations](app/Http/Controllers/ShopAdmin/ReportController.php), [overdue helper](app/Models/Rental.php), [scheduled command](app/Console/Commands/UpdateOverdueRentals.php) and [daily schedule](routes/console.php).
- **Data and media** use [schema migrations](database/migrations), [models](app/Models), [roles](database/seeders/RoleSeeder.php), [default settings](database/seeders/SettingSeeder.php), [upload storage](app/Traits/StoresPublicUploads.php) and [media URL handling](app/Traits/ResolvesPublicMediaUrls.php).

The [Laravel feature suite](tests/Feature) passed on in-memory SQLite with **8 tests and 25 assertions**. It checks the landing page, inactive-shop access, disabled report access, the tool limit, three category isolation scenarios and a booking through pickup and return. It does not establish complete UI, financial, production database or concurrency coverage. This was a source and test audit without a live browser or device walkthrough. Section 8 defines future mobile verification.
