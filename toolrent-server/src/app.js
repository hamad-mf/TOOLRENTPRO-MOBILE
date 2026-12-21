'use strict';

const crypto = require('crypto');
const express = require('express');
const fb = require('./firebase');
const logic = require('./logic');

function fail(res, status, error, message) {
  return res.status(status).json({ error, message });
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
 * Auth middleware for staff endpoints.
 * Verifies the Firebase ID token, loads users/{uid}, and requires an active
 * shop-admin (own shop, shop must be active) or super-admin caller.
 */
async function requireStaffManager(req, res, next) {
  if (!fb.isConfigured()) {
    return fail(res, 503, 'server-not-configured', 'Server is not configured yet (missing Firebase credentials).');
  }
  const header = req.get('authorization') || '';
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) {
    return fail(res, 401, 'unauthenticated', 'Missing Bearer ID token.');
  }

  let decoded;
  try {
    decoded = await fb.getAuth().verifyIdToken(match[1]);
  } catch {
    return fail(res, 401, 'unauthenticated', 'Invalid or expired ID token.');
  }

  const db = fb.getDb();
  const callerSnap = await db.collection('users').doc(decoded.uid).get();
  if (!callerSnap.exists) {
    return fail(res, 403, 'forbidden', 'No user profile found for this account.');
  }
  const profile = callerSnap.data();
  const caller = {
    uid: decoded.uid,
    email: profile.email || decoded.email || null,
    displayName: profile.displayName || null,
    role: profile.role,
    shopId: profile.shopId || null,
    active: profile.active === true,
  };

  if (!caller.active) {
    return fail(res, 403, 'account-inactive', 'Your account is inactive.');
  }
  if (caller.role !== 'shop-admin' && caller.role !== 'super-admin') {
    return fail(res, 403, 'forbidden', 'Only shop owners and super admins can manage staff.');
  }
  if (caller.role === 'shop-admin') {
    if (!caller.shopId) {
      return fail(res, 403, 'forbidden', 'Your account is not assigned to a shop.');
    }
    const shopSnap = await db.collection('shops').doc(caller.shopId).get();
    if (!shopSnap.exists || shopSnap.data().active !== true) {
      return fail(res, 403, 'shop-suspended', 'Your shop is suspended. Contact support.');
    }
  }

  req.caller = caller;
  return next();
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

function createApp() {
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
  staff.use(requireStaffManager);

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

module.exports = { createApp, rateLimiter };
