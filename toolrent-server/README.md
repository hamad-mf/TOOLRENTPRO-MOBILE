# ToolRent Server (mini-server)

Small Node.js server that lets **shop owners create / edit / delete / disable
their own staff instantly** from the Shop app — without putting a Firebase
service-account key in the Shop app, and without the Firebase Blaze plan.

It runs on **Render's free tier**, kept awake by an **UptimeRobot** ping.
The Super Admin app keeps working exactly as before (key import); this server
only adds owner-side staff management.

## How it works

1. Owner taps "Add Staff" in the Shop app.
2. Shop app sends the request here with the owner's Firebase ID token.
3. Server verifies the token, loads `users/{uid}`, and checks:
   caller is an **active shop-admin**, shop is **active**, role being
   assigned is allowed, and the shop is **under its `maxUsers` limit**.
4. Server uses the Firebase Admin SDK (key lives only in Render env vars)
   to create the login with a random temp password, set custom claims
   `{ role, shopId }`, write the `users/{uid}` doc, and increment
   `shops/{shopId}.currentUsersCount` transactionally.
5. Staff receives a **"set your password" email** (password-reset link).
   Nobody ever sees or types the staff password.

Owners can only touch staff in **their own shop**, and can only assign
`manager` / `counter-staff` / `floor-staff`. A super-admin caller may also
create `shop-admin` accounts (with `shopId` in the body). Nobody can create
a `super-admin` through this server.

## Endpoints

All staff endpoints require header `Authorization: Bearer <Firebase ID token>`
and return JSON. Errors look like `{ "error": "code", "message": "..." }`.

| Method | Path | Who | Body | Notes |
|---|---|---|---|---|
| GET | `/health` | public | — | `{ ok, time, firebase: configured\|not-configured }`. Used by Render + UptimeRobot. Works before credentials are set. |
| POST | `/staff/create` | shop-admin / super-admin | `{ displayName, email, role, shopId? }` | `shopId` only for super-admin; owners are pinned to their own shop. Returns `201 { uid, ..., passwordEmailSent }`. |
| PATCH | `/staff/:uid` | shop-admin / super-admin | `{ displayName?, role?, active? }` | `active:false` also disables the Firebase login. Cannot change own role/active. |
| DELETE | `/staff/:uid` | shop-admin / super-admin | — | Deletes login + profile doc, decrements user count. Cannot delete self. |
| POST | `/staff/:uid/password-reset` | shop-admin / super-admin | — | Emails a password-reset link to that staff member. |
| POST | `/upload/image` | any active shop member / super-admin | `{ imageBase64, name? }` | Tool photo upload. Validates JPEG/PNG/WebP, max 4 MB decoded, uploads to ImgBB with the server-side key, returns `201 { url, displayUrl, thumbUrl }`. `503 image-upload-not-configured` until `IMGBB_API_KEY` is set. Rate limit 30/min/IP. |

## Environment variables

| Name | Required | What |
|---|---|---|
| `FIREBASE_SERVICE_ACCOUNT` | yes (for staff endpoints) | Full service-account JSON as **one string**. Set only in Render dashboard. Never commit it. |
| `FIREBASE_WEB_API_KEY` | for reset emails | Firebase console → Project settings → General → **Web API Key**. Used to email password-reset links via Identity Toolkit REST. Without it, accounts are still created but `passwordEmailSent:false`. |
| `IMGBB_API_KEY` | for photo uploads | Free key from [api.imgbb.com](https://api.imgbb.com/) (create an imgbb.com account first). Used only server-side for `/upload/image`; never put it in the app or repo. Without it, uploads return `503 image-upload-not-configured` and tools can still be saved without photos. |
| `PORT` | no | Render sets this automatically. Defaults to 3000 locally. |

The server **boots and answers `/health` even without credentials**
(staff endpoints return `503 server-not-configured`). That is deliberate:
deploy first, run the sleep test, add the key after.

## One-time setup

### 1. Create a dedicated service account

Do **not** reuse the admin app's key — separate key, separate revoke switch.

1. [Google Cloud Console](https://console.cloud.google.com/) → project
   `toolrent-pro` → IAM & Admin → Service Accounts → **Create service account**
2. Name: `toolrent-server`
3. Grant roles:
   - **Firebase Authentication Admin** — create/edit/disable/delete logins, set claims
   - **Cloud Datastore User** — read/write Firestore `users` / `shops` docs
     (Admin SDK bypasses Firestore rules, so the server enforces shop
     boundaries itself — see `src/logic.js`)
4. Keys → Add key → JSON → download. Keep it private; it goes into Render
   env vars only, then delete the local copy or store it safely offline.

### 2. Deploy on Render (free)

Option A — Blueprint (uses `render.yaml` in the repo root):
Render dashboard → **New → Blueprint** → connect this repo → Apply.
Then open the service → Environment → set the two env vars below.

Option B — Manual:
Render dashboard → **New → Web Service** → connect this repo, then:

- Root Directory: `toolrent-server`
- Runtime: Node · Plan: **Free** · Region: **Singapore** (closest to India)
- Build Command: `npm install`
- Start Command: `npm start`
- Health Check Path: `/health`

Either way, set environment variables in the Render dashboard:

- `FIREBASE_SERVICE_ACCOUNT` = paste the **entire JSON file contents**
  (one value; newlines inside `private_key` are fine as `\n` in JSON)
- `FIREBASE_WEB_API_KEY` = Web API Key from Firebase project settings

Deploy, then open `https://<your-service>.onrender.com/health` —
expect `"firebase":"configured"` once the key is set
(`"not-configured"` before that is also a successful deploy).

### 3. UptimeRobot keep-alive

Render free services sleep after ~15 minutes without traffic; waking takes
~30–60 seconds. Prevent that:

1. [UptimeRobot](https://uptimerobot.com/) free account → **Add New Monitor**
2. Type: **HTTP(s)** · URL: `https://<your-service>.onrender.com/health`
3. Interval: **5 minutes**
4. Save. UptimeRobot now pings `/health` around the clock and emails you
   if the server ever goes down.

Free-tier math: 750 instance-hours/month ≈ one service awake 24/7
(a month is ~730–744 hours). Fine for this single small server.

### 4. Sleep test (do this before building the Shop app on top)

1. Deploy + UptimeRobot as above. Note the `/health` response time.
2. Wait **at least 30–60 minutes** (ideally overnight).
3. Open `/health` again and time it. **Fast (<2s) = keep-alive works.**
   Slow (~30–60s) = it slept; check the UptimeRobot monitor is active
   and the URL is exact.
4. Also check UptimeRobot's uptime % — should be ~100%.

## Local development

```bash
cd toolrent-server
npm install
npm test          # unit + smoke tests (no credentials needed)
npm start         # http://localhost:3000/health
```

To test staff endpoints locally, set the env vars in your shell first
(never commit them):

```bash
FIREBASE_SERVICE_ACCOUNT="$(cat /path/to/toolrent-server-key.json)" \
FIREBASE_WEB_API_KEY="..." npm start
```

## Security notes

- The service-account key exists **only** in Render's environment variables.
  Never in git, never in the Shop app, never in chat/screenshots.
  `.gitignore` blocks key-file patterns as a backstop.
- Every staff request is authorized server-side from the verified ID token
  + Firestore profile — the Shop app cannot fake a shop or role.
- `maxUsers` is enforced transactionally (slot reserved before account
  creation, released on failure), so parallel requests can't overshoot.
- Rate limited (60 req/min/IP), 16 KB body cap, JSON errors, no key
  material in logs.
- If the key ever leaks: Google Cloud Console → service account
  `toolrent-server` → Keys → delete the key, create a new one, update the
  Render env var. The admin app's separate key is unaffected.

## Free-tier caveats (honest list)

- No SLA on Render free / UptimeRobot free. If the ping misses, the first
  staff request waits ~30–60s while the server wakes — the Shop app should
  show "processing…" and allow retry.
- If Render changes free terms later, this same code moves to Firebase
  Cloud Functions (Blaze) or any Node host in a day — endpoints don't change.
- One free service awake 24/7 fits the 750h quota; don't add a second
  always-awake free service to the same workspace.


## Photo uploads (Phase 3a)

Tool photos are hosted on ImgBB, but the app never talks to ImgBB
directly — a key inside an APK can be extracted. Instead:

1. App sends the photo (base64) to `POST /upload/image` with the
   signed-in staff member's Firebase ID token.
2. Server verifies the token, active profile, shop role and active
   shop (same checks as staff endpoints), validates the image
   (JPEG/PNG/WebP magic bytes, max 4 MB decoded).
3. Server uploads to ImgBB with `IMGBB_API_KEY` from Render env vars
   and returns `{ url, displayUrl, thumbUrl }`; the app stores those
   URLs on the tool document.

### One-time ImgBB setup (Hamad)

1. Create a free account at [imgbb.com](https://imgbb.com/).
2. Go to [api.imgbb.com](https://api.imgbb.com/) → **Get API key** →
   copy the key. Do not paste it in chat or commit it anywhere.
3. Render dashboard → `toolrent-server` service → **Environment** →
   **Add Environment Variable**: key `IMGBB_API_KEY`, value = the key →
   Save. Render redeploys automatically; if it does not, use
   **Manual Deploy → Deploy latest commit**.
4. Add a tool with a photo in the Shop app to verify.
