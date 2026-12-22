'use strict';

const crypto = require('crypto');
const express = require('express');
const fb = require('./firebase');
const logic = require('./logic');

function fail(res, status, error, message, extra) {
  return res.status(status).json({ error, message, ...(extra || {}) });
}

/** Simple in-memory fixed-window rate limiter (per IP). */
function rateLimiter({ windowMs = 60_000, max = 60 } = {}) {
  const hits = new Map();
  return (req, res, next) => {
    const now = Date.now();
    const key = req.ip || 'unknown';
    let entry = hits.get(key);
    if (!entry || now - entry.start >= windowMs) {
      entry = { start: now, count: 0 };
      hits.set(key, entry);
    }
    entry.count += 1;
    if (entry.count > max) {
      return fail(res, 429, 'rate-limited', 'Too many requests. Try again in a minute.');
    }
    // Opportunistic cleanup so the map cannot grow unbounded.
    if (hits.size > 10_000) {
      for (const [k, v] of hits) {
        if (now - v.start >= windowMs) hits.delete(k);
      }
    }
    return next();
  };
}

/**
 * Load and verify the caller from the Bearer ID token.
 * Returns the caller profile, or null after sending an error response.
 * Shared by staff endpoints and image upload so auth rules stay identical.
 * `callerResolver` is injectable for tests; production uses Firebase.
 */
async function defaultCallerResolver(req) {
  if (!fb.isConfigured()) {
    throw { status: 503, error: 'server-not-configured', message: 'Server is not configured yet (missing Firebase credentials).' };
  }
  const header = req.get('authorization') || '';
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) {
    throw { status: 401, error: 'unauthenticated', message: 'Missing Bearer ID token.' };
  }
  let decoded;
  try {
    decoded = await fb.getAuth().verifyIdToken(match[1]);
  } catch {
    throw { status: 401, error: 'unauthenticated', message: 'Invalid or expired ID token.' };
  }
  const db = fb.getDb();
  const callerSnap = await db.collection('users').doc(decoded.uid).get();
  if (!callerSnap.exists) {
    throw { status: 403, error: 'forbidden', message: 'No user profile found for this account.' };
  }
  const profile = callerSnap.data();
  return {
    uid: decoded.uid,
    email: profile.email || decoded.email || null,
    displayName: profile.displayName || null,
    role: profile.role,
    shopId: profile.shopId || null,
    active: profile.active === true,
  };
}

/** Require an active shop (for non-super-admin callers). Throws on failure. */
async function requireActiveShop(caller, shopChecker) {
  if (shopChecker) return shopChecker(caller);
  if (!caller.shopId) {
    throw { status: 403, error: 'forbidden', message: 'Your account is not assigned to a shop.' };
  }
  const shopSnap = await fb.getDb().collection('shops').doc(caller.shopId).get();
  if (!shopSnap.exists || shopSnap.data().active !== true) {
    throw { status: 403, error: 'shop-suspended', message: 'Your shop is suspended. Contact support.' };
  }
}

function authMiddleware(callerResolver, authorize) {
  return async (req, res, next) => {
    try {
      const caller = await callerResolver(req);
      if (!caller.active) {
        return fail(res, 403, 'account-inactive', 'Your account is inactive.');
      }
      const denial = await authorize(caller);
      if (denial) return fail(res, denial.status, denial.error, denial.message);
      req.caller = caller;
      return next();
    } catch (err) {
      if (err && typeof err.status === 'number' && err.error) {
        return fail(res, err.status, err.error, err.message);
      }
      return handleThrown(res, err);
    }
  };
}

/** Staff endpoints: active shop-admin (own active shop) or super-admin. */
function requireStaffManager(callerResolver, shopChecker) {
  return authMiddleware(callerResolver, async (caller) => {
    if (caller.role !== 'shop-admin' && caller.role !== 'super-admin') {
      return { status: 403, error: 'forbidden', message: 'Only shop owners and super admins can manage staff.' };
    }
    if (caller.role === 'shop-admin') {
      try {
        await requireActiveShop(caller, shopChecker);
      } catch (err) {
        return err;
      }
    }
    return null;
  });
}

/** Image upload: any active shop member, or super-admin. */
function requireShopMember(callerResolver, shopChecker) {
  return authMiddleware(callerResolver, async (caller) => {
    if (caller.role === 'super-admin') return null;
    if (!logic.SHOP_MEMBER_ROLES.includes(caller.role)) {
      return { status: 403, error: 'forbidden', message: 'Only shop staff can upload images.' };
    }
    try {
      await requireActiveShop(caller, shopChecker);
    } catch (err) {
      return err;
    }
    return null;
  });
}

/** Push notifications: active super-admin only (authMiddleware checks active). */
function requireSuperAdmin(callerResolver) {
  return authMiddleware(callerResolver, async (caller) => {
    if (caller.role !== 'super-admin') {
      return { status: 403, error: 'forbidden', message: 'Only super admins can send notifications.' };
    }
    return null;
  });
}

async function loadTarget(db, uid) {
  const snap = await db.collection('users').doc(uid).get();
  if (!snap.exists) return null;
  const d = snap.data();
  return { uid, ...d };
}

/** Transactionally reserve one user slot; throws {status,error,message} if full/missing. */
async function reserveUserSlot(db, shopId) {
  const shopRef = db.collection('shops').doc(shopId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(shopRef);
    if (!snap.exists) {
      throw { status: 404, error: 'shop-not-found', message: 'Shop not found.' };
    }
    const shop = snap.data();
    if (shop.active !== true) {
      throw { status: 403, error: 'shop-suspended', message: 'Shop is suspended.' };
    }
    const count = typeof shop.currentUsersCount === 'number' ? shop.currentUsersCount : 0;
    const max = typeof shop.maxUsers === 'number' ? shop.maxUsers : 0;
    if (count >= max) {
      throw {
        status: 409,
        error: 'user-limit-reached',
        message: `User limit reached (${count}/${max}). Contact support to increase it.`,
      };
    }
    tx.update(shopRef, {
      currentUsersCount: count + 1,
      updatedAt: fb.serverTimestamp(),
    });
  });
}

async function releaseUserSlot(db, shopId) {
  if (!shopId) return;
  const shopRef = db.collection('shops').doc(shopId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(shopRef);
    if (!snap.exists) return;
    const count = snap.data().currentUsersCount;
    const next = Math.max(0, (typeof count === 'number' ? count : 0) - 1);
    tx.update(shopRef, { currentUsersCount: next, updatedAt: fb.serverTimestamp() });
  });
}

function handleThrown(res, err) {
  if (err && typeof err.status === 'number' && err.error) {
    return fail(res, err.status, err.error, err.message);
  }
  console.error('[toolrent-server] Unexpected error:', err && err.code ? err.code : err);
  return fail(res, 500, 'internal', 'Something went wrong. Try again.');
}

// FCM error codes meaning the registration token is dead and its device
// doc should be deleted so future sends do not retry it.
const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

const NOTIFICATION_BATCH_SIZE = 500; // sendEachForMulticast token cap.

/** Injectable option may be the object itself or a factory returning it. */
function resolveInjectable(value, fallback) {
  if (value === undefined || value === null) return fallback();
  return typeof value === 'function' ? value() : value;
}

/**
 * Shops actually targeted: existing + active only. Unknown or suspended
 * shop ids in a selected send are skipped, never an error.
 */
async function collectTargetShopIds(db, { all, shopIds }) {
  if (all) {
    const snap = await db.collection('shops').where('active', '==', true).get();
    return snap.docs.map((doc) => doc.id);
  }
  const snaps = await Promise.all(
    shopIds.map((id) => db.collection('shops').doc(id).get())
  );
  return shopIds.filter((id, i) => snaps[i].exists && snaps[i].data().active === true);
}

/**
 * Deduped FCM tokens across the target shops' devices subcollections.
 * Returns a Map token -> [device doc refs] so a dead token can be
 * deleted from every shop doc that still holds it.
 */
async function collectDeviceTokens(db, targetShopIds) {
  const byToken = new Map();
  for (const shopId of targetShopIds) {
    const snap = await db.collection('shops').doc(shopId).collection('devices').get();
    for (const doc of snap.docs) {
      const data = doc.data() || {};
      const token = typeof data.token === 'string' ? data.token.trim() : '';
      if (!token) continue;
      if (!byToken.has(token)) byToken.set(token, []);
      byToken.get(token).push(doc.ref);
    }
  }
  return byToken;
}

/** True for FCM credential/permission failures (setup problem, not retryable). */
function isMessagingPermissionError(err) {
  const code = err && typeof err.code === 'string' ? err.code : '';
  return (
    code === 'messaging/mismatched-credential' ||
    code.includes('permission') ||
    code.includes('unauthorized') ||
    code.includes('unauthenticated') ||
    code === 'messaging/third-party-auth-error' ||
    code === 'messaging/sender-id-mismatch'
  );
}


/**
 * One errorSummary entry for an FCM error code. The hint (when we
 * know one) tells the super admin what to fix; unknown codes still
 * surface verbatim so the failure is diagnosable.
 */
function notificationErrorEntry(code, count) {
  const entry = { code, count };
  const hint = logic.notificationErrorHint(code);
  if (hint) entry.hint = hint;
  return entry;
}

/** FCM error message with any device token stripped before logging. */
function safeFcmMessage(err, token) {
  let message = err && typeof err.message === 'string' ? err.message : '';
  if (token && message.includes(token)) message = message.split(token).join('<token>');
  return message.slice(0, 300);
}

function createApp(options = {}) {
  const callerResolver = options.callerResolver || defaultCallerResolver;
  const fetchImpl = options.fetchImpl || fetch;
  const imgbbApiKey = options.imgbbApiKey !== undefined
    ? options.imgbbApiKey
    : process.env.IMGBB_API_KEY;
  const imgbbUploadUrl = options.imgbbUploadUrl || 'https://api.imgbb.com/1/upload';
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', 1); // Render sits behind a proxy; needed for req.ip.

  // Mobile app client — no browser origin to restrict.
  app.use((req, res, next) => {
    res.set('Access-Control-Allow-Origin', '*');
    res.set('Access-Control-Allow-Headers', 'Authorization, Content-Type');
    res.set('Access-Control-Allow-Methods', 'GET, POST, PATCH, DELETE, OPTIONS');
    if (req.method === 'OPTIONS') return res.sendStatus(204);
    return next();
  });

  // ---- Image upload (tool photos via ImgBB) ------------------------------
  // Mounted before the global 16kb JSON parser: this route alone accepts
  // a larger body (base64 photo). Auth runs before body parsing, and the
  // ImgBB key stays in Render env vars — never in the app, never returned.
  app.post(
    '/upload/image',
    rateLimiter({ windowMs: 60_000, max: 30 }),
    requireShopMember(callerResolver, options.shopChecker),
    express.json({ limit: '6mb' }),
    async (req, res) => {
      if (!imgbbApiKey) {
        return fail(res, 503, 'image-upload-not-configured',
          'Photo upload is not set up yet. Ask the platform owner to add the ImgBB key.');
      }
      const parsed = logic.validateUploadInput(req.body);
      if (parsed.error) {
        const status = parsed.error === 'image-too-large' ? 413 : 400;
        return fail(res, status, parsed.error, parsed.message);
      }
      const { imageBase64, name } = parsed.value;
      try {
        const form = new URLSearchParams();
        form.set('key', imgbbApiKey);
        form.set('image', imageBase64);
        if (name) form.set('name', name);
        const upstream = await fetchImpl(imgbbUploadUrl, {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: form.toString(),
        });
        let payload = null;
        try { payload = await upstream.json(); } catch { /* handled below */ }
        const data = payload && payload.data;
        if (!upstream.ok || !data || !data.url) {
          // Never forward upstream bodies: they can echo request details.
          console.error('[toolrent-server] ImgBB upload failed, status', upstream.status);
          return fail(res, 502, 'image-upload-failed', 'Photo upload failed. Try again.');
        }
        return res.status(201).json({
          url: data.url,
          displayUrl: data.display_url || data.url,
          thumbUrl: (data.thumb && data.thumb.url) || data.display_url || data.url,
        });
      } catch (err) {
        console.error('[toolrent-server] ImgBB upload error:', err && err.code ? err.code : 'network');
        return fail(res, 502, 'image-upload-failed', 'Photo upload failed. Check connection and try again.');
      }
    }
  );

  app.use(express.json({ limit: '16kb' }));

  // Public: used by Render health checks and the UptimeRobot keep-alive ping.
  // Must answer even before Firebase credentials are configured.
  app.get('/health', (req, res) => {
    res.json({
      ok: true,
      service: 'toolrent-server',
      time: new Date().toISOString(),
      firebase: fb.isConfigured() ? 'configured' : 'not-configured',
    });
  });

  app.get('/', (req, res) => {
    res.json({ ok: true, service: 'toolrent-server', health: '/health' });
  });

  const staff = express.Router();
  staff.use(rateLimiter({ windowMs: 60_000, max: 60 }));
  staff.use(requireStaffManager(callerResolver, options.shopChecker));

  // ---- Create staff -------------------------------------------------------
  staff.post('/create', async (req, res) => {
    const parsed = logic.validateCreateInput(req.body);
    if (parsed.error) return fail(res, 400, parsed.error, parsed.message);
    const { displayName, email, role, shopId: bodyShopId } = parsed.value;

    if (!logic.canAssignRole(req.caller.role, role)) {
      return fail(res, 403, 'forbidden', `You cannot create a user with role ${role}.`);
    }
    const resolved = logic.resolveCreateShopId(req.caller, bodyShopId);
    if (resolved.error) return fail(res, resolved.status, resolved.error, resolved.message);
    const shopId = resolved.shopId;

    const db = fb.getDb();
    const auth = fb.getAuth();

    let slotReserved = false;
    let createdUid = null;
    try {
      await reserveUserSlot(db, shopId);
      slotReserved = true;

      const tempPassword = crypto.randomBytes(24).toString('base64url');
      const userRecord = await auth.createUser({
        email,
        password: tempPassword,
        displayName,
        disabled: false,
      });
      createdUid = userRecord.uid;

      await auth.setCustomUserClaims(createdUid, { role, shopId });
      await db.collection('users').doc(createdUid).set({
        displayName,
        email,
        role,
        shopId,
        active: true,
        lastLogin: null,
        processedRentalsCount: 0,
        createdAt: fb.serverTimestamp(),
        updatedAt: fb.serverTimestamp(),
      });

      // Staff sets their own password from the emailed reset link.
      const passwordEmailSent = await fb.sendPasswordResetEmail(email);

      return res.status(201).json({
        uid: createdUid,
        displayName,
        email,
        role,
        shopId,
        active: true,
        passwordEmailSent,
      });
    } catch (err) {
      // Roll back partial work so counts and accounts stay consistent.
      if (createdUid) {
        try { await auth.deleteUser(createdUid); } catch { /* already gone */ }
        try { await db.collection('users').doc(createdUid).delete(); } catch { /* ignore */ }
      }
      if (slotReserved) {
        try { await releaseUserSlot(db, shopId); } catch { /* ignore */ }
      }
      if (err && err.code === 'auth/email-already-exists') {
        return fail(res, 409, 'email-already-exists', 'An account with this email already exists.');
      }
      if (err && err.code === 'auth/invalid-email') {
        return fail(res, 400, 'invalid-email', 'A valid email is required.');
      }
      return handleThrown(res, err);
    }
  });

  // ---- Edit staff ---------------------------------------------------------
  staff.patch('/:uid', async (req, res) => {
    const parsed = logic.validatePatchInput(req.body);
    if (parsed.error) return fail(res, 400, parsed.error, parsed.message);
    const updates = parsed.value;
    const targetUid = req.params.uid;

    const db = fb.getDb();
    const auth = fb.getAuth();
    try {
      const target = await loadTarget(db, targetUid);
      const authz = logic.authorizeTarget(req.caller, target);
      if (!authz.ok) return fail(res, authz.status, authz.error, authz.message);

      if (targetUid === req.caller.uid && ('role' in updates || 'active' in updates)) {
        return fail(res, 403, 'forbidden', 'You cannot change your own role or active status.');
      }
      if ('role' in updates && !logic.canAssignRole(req.caller.role, updates.role)) {
        return fail(res, 403, 'forbidden', `You cannot assign role ${updates.role}.`);
      }

      const authUpdate = {};
      if ('displayName' in updates) authUpdate.displayName = updates.displayName;
      if ('active' in updates) authUpdate.disabled = !updates.active;
      if (Object.keys(authUpdate).length > 0) {
        await auth.updateUser(targetUid, authUpdate);
      }
      if ('role' in updates && updates.role !== target.role) {
        await auth.setCustomUserClaims(targetUid, { role: updates.role, shopId: target.shopId || null });
      }

      await db.collection('users').doc(targetUid).update({
        ...updates,
        updatedAt: fb.serverTimestamp(),
      });

      return res.json({ uid: targetUid, ...target, ...updates });
    } catch (err) {
      if (err && err.code === 'auth/user-not-found') {
        return fail(res, 404, 'user-not-found', 'Staff login not found.');
      }
      return handleThrown(res, err);
    }
  });

  // ---- Delete staff -------------------------------------------------------
  staff.delete('/:uid', async (req, res) => {
    const targetUid = req.params.uid;
    if (targetUid === req.caller.uid) {
      return fail(res, 403, 'forbidden', 'You cannot delete your own account.');
    }
    const db = fb.getDb();
    const auth = fb.getAuth();
    try {
      const target = await loadTarget(db, targetUid);
      const authz = logic.authorizeTarget(req.caller, target);
      if (!authz.ok) return fail(res, authz.status, authz.error, authz.message);

      try {
        await auth.deleteUser(targetUid);
      } catch (err) {
        if (!err || err.code !== 'auth/user-not-found') throw err;
      }
      await db.collection('users').doc(targetUid).delete();
      await releaseUserSlot(db, target.shopId);

      return res.json({ uid: targetUid, deleted: true });
    } catch (err) {
      return handleThrown(res, err);
    }
  });

  // ---- Password reset email ----------------------------------------------
  staff.post('/:uid/password-reset', async (req, res) => {
    const targetUid = req.params.uid;
    const db = fb.getDb();
    try {
      const target = await loadTarget(db, targetUid);
      const authz = logic.authorizeTarget(req.caller, target);
      if (!authz.ok) return fail(res, authz.status, authz.error, authz.message);
      if (!target.email) {
        return fail(res, 400, 'invalid-email', 'This user has no email on record.');
      }
      if (!fb.hasWebApiKey()) {
        return fail(res, 503, 'email-not-configured', 'Password reset email is not configured on the server.');
      }
      const sent = await fb.sendPasswordResetEmail(target.email);
      if (!sent) {
        return fail(res, 502, 'email-failed', 'Could not send the password reset email. Try again.');
      }
      return res.json({ uid: targetUid, passwordEmailSent: true });
    } catch (err) {
      return handleThrown(res, err);
    }
  });

  app.use('/staff', staff);

  // ---- Push notification (super-admin only, via FCM) ----------------------
  // Body: { title, body, all: true } or { title, body, shopIds: [...] }.
  // Sends to every device token under the targeted active shops'
  // devices subcollections. Zero devices is a 200 with zero counts —
  // the admin UI explains that no shop device is registered yet.
  app.post(
    '/notifications/send',
    rateLimiter({ windowMs: 60_000, max: 10 }),
    requireSuperAdmin(callerResolver),
    async (req, res) => {
      const parsed = logic.validateNotificationInput(req.body);
      if (parsed.error) return fail(res, 400, parsed.error, parsed.message);
      const { title, body, all, shopIds } = parsed.value;

      const db = resolveInjectable(options.db, () => fb.getDb());
      const messaging = resolveInjectable(options.messaging, () => fb.getMessaging());
      if (!db || !messaging) {
        return fail(res, 503, 'server-not-configured',
          'Server is not configured yet (missing Firebase credentials).');
      }

      try {
        const targetShopIds = await collectTargetShopIds(db, { all, shopIds });
        const byToken = await collectDeviceTokens(db, targetShopIds);
        const tokens = [...byToken.keys()];

        let sent = 0;
        let failed = 0;
        let invalidRemoved = 0;
        // Per-message FCM error codes -> count, returned as
        // errorSummary so the admin UI can show why sends failed.
        const errorCounts = new Map();
        const loggedCodes = new Set();
        const recordError = (code, err, token) => {
          const key = typeof code === 'string' && code ? code : 'messaging/unknown-error';
          errorCounts.set(key, (errorCounts.get(key) || 0) + 1);
          if (!loggedCodes.has(key)) {
            loggedCodes.add(key);
            // Code + message only, never the device token.
            console.error('[toolrent-server] FCM message failed:', key,
              safeFcmMessage(err, token));
          }
        };

        for (let i = 0; i < tokens.length; i += NOTIFICATION_BATCH_SIZE) {
          const batch = tokens.slice(i, i + NOTIFICATION_BATCH_SIZE);
          let result;
          try {
            result = await messaging.sendEachForMulticast({
              tokens: batch,
              notification: { title, body },
              android: {
                priority: 'high',
                notification: { channelId: 'toolrent_notifications' },
              },
              data: { type: 'custom' },
            });
          } catch (err) {
            // Whole-send failure: surface the FCM code + hint to the
            // admin (never tokens or raw internals beyond the code).
            const code = err && typeof err.code === 'string' && err.code
              ? err.code : 'messaging/unknown-error';
            console.error('[toolrent-server] FCM send failed:', code,
              safeFcmMessage(err));
            const extra = { errorSummary: [notificationErrorEntry(code, batch.length)] };
            if (isMessagingPermissionError(err)) {
              return fail(res, 502, 'notification-send-failed',
                'Notification send failed. Check that the Firebase Cloud Messaging API is enabled for this project and that the server service account has permission to send FCM messages.',
                extra);
            }
            return fail(res, 502, 'notification-send-failed',
              'Notification send failed. Try again.', extra);
          }

          const responses = (result && result.responses) || [];
          for (let j = 0; j < batch.length; j += 1) {
            const response = responses[j];
            if (response && response.success) {
              sent += 1;
              continue;
            }
            const code = response && response.error && response.error.code;
            recordError(code, response && response.error, batch[j]);
            if (INVALID_TOKEN_CODES.has(code)) {
              // Dead token: delete every device doc holding it.
              for (const ref of byToken.get(batch[j]) || []) {
                try {
                  await ref.delete();
                  invalidRemoved += 1;
                } catch (err) {
                  console.error('[toolrent-server] Invalid device doc delete failed:',
                    err && err.code ? err.code : 'unknown-error');
                }
              }
            } else {
              failed += 1;
            }
          }
        }

        return res.json({
          targetShops: targetShopIds.length,
          devices: tokens.length,
          sent,
          failed,
          invalidRemoved,
          errorSummary: [...errorCounts.entries()]
            .sort((a, b) => b[1] - a[1])
            .map(([code, count]) => notificationErrorEntry(code, count)),
        });
      } catch (err) {
        return handleThrown(res, err);
      }
    }
  );

  app.use((req, res) => fail(res, 404, 'not-found', 'Route not found.'));

  // JSON body parse errors etc.
  app.use((err, req, res, next) => {
    if (err && err.type === 'entity.too.large') {
      return fail(res, 413, 'body-too-large', 'Request body too large.');
    }
    if (err instanceof SyntaxError) {
      return fail(res, 400, 'invalid-json', 'Request body is not valid JSON.');
    }
    return handleThrown(res, err);
  });

  return app;
}

module.exports = { createApp, rateLimiter, requireSuperAdmin };
