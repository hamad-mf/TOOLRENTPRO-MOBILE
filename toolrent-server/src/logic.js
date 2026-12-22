'use strict';

/**
 * Pure validation / authorization logic for staff management.
 * Kept free of Express and Firebase so it can be unit-tested directly.
 */

const ROLES = ['super-admin', 'shop-admin', 'manager', 'counter-staff', 'floor-staff'];

// Roles a shop owner (shop-admin) may assign to their own staff.
const SHOP_ASSIGNABLE_ROLES = ['manager', 'counter-staff', 'floor-staff'];

// A super-admin caller may additionally create shop-admins (never super-admins
// through this server — that stays a manual, console-level action).
const SUPER_ASSIGNABLE_ROLES = ['shop-admin', ...SHOP_ASSIGNABLE_ROLES];

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function isPlainObject(v) {
  return v !== null && typeof v === 'object' && !Array.isArray(v);
}

/** Roles the given caller role is allowed to assign. Empty = cannot manage staff. */
function assignableRoles(callerRole) {
  if (callerRole === 'super-admin') return SUPER_ASSIGNABLE_ROLES;
  if (callerRole === 'shop-admin') return SHOP_ASSIGNABLE_ROLES;
  return [];
}

function canAssignRole(callerRole, role) {
  return assignableRoles(callerRole).includes(role);
}

/**
 * Validate POST /staff/create body.
 * Returns { value } on success or { error, message }.
 */
function validateCreateInput(body) {
  if (!isPlainObject(body)) {
    return { error: 'invalid-body', message: 'Request body must be a JSON object.' };
  }
  const displayName = typeof body.displayName === 'string' ? body.displayName.trim() : '';
  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
  const role = typeof body.role === 'string' ? body.role.trim() : '';
  const shopId = typeof body.shopId === 'string' && body.shopId.trim() ? body.shopId.trim() : null;

  if (!displayName || displayName.length > 100) {
    return { error: 'invalid-display-name', message: 'displayName is required (max 100 characters).' };
  }
  if (!EMAIL_RE.test(email) || email.length > 254) {
    return { error: 'invalid-email', message: 'A valid email is required.' };
  }
  if (!ROLES.includes(role)) {
    return { error: 'invalid-role', message: `role must be one of: ${ROLES.join(', ')}.` };
  }
  return { value: { displayName, email, role, shopId } };
}

/**
 * Validate PATCH /staff/:uid body. At least one editable field is required.
 * Returns { value } (only provided fields) or { error, message }.
 */
function validatePatchInput(body) {
  if (!isPlainObject(body)) {
    return { error: 'invalid-body', message: 'Request body must be a JSON object.' };
  }
  const value = {};
  if ('displayName' in body) {
    const displayName = typeof body.displayName === 'string' ? body.displayName.trim() : '';
    if (!displayName || displayName.length > 100) {
      return { error: 'invalid-display-name', message: 'displayName must be 1-100 characters.' };
    }
    value.displayName = displayName;
  }
  if ('role' in body) {
    const role = typeof body.role === 'string' ? body.role.trim() : '';
    if (!ROLES.includes(role)) {
      return { error: 'invalid-role', message: `role must be one of: ${ROLES.join(', ')}.` };
    }
    value.role = role;
  }
  if ('active' in body) {
    if (typeof body.active !== 'boolean') {
      return { error: 'invalid-active', message: 'active must be a boolean.' };
    }
    value.active = body.active;
  }
  if (Object.keys(value).length === 0) {
    return { error: 'no-fields', message: 'Provide at least one of: displayName, role, active.' };
  }
  return { value };
}

/**
 * Decide which shop a create request targets.
 * Shop-admins are pinned to their own shop; a mismatched body shopId is rejected.
 * Super-admins must name the shop explicitly.
 * Returns { shopId } or { error, message, status }.
 */
function resolveCreateShopId(caller, bodyShopId) {
  if (caller.role === 'shop-admin') {
    if (bodyShopId && bodyShopId !== caller.shopId) {
      return {
        error: 'shop-mismatch',
        message: 'You can only create staff for your own shop.',
        status: 403,
      };
    }
    return { shopId: caller.shopId };
  }
  // super-admin
  if (!bodyShopId) {
    return { error: 'shop-required', message: 'shopId is required.', status: 400 };
  }
  return { shopId: bodyShopId };
}

/**
 * May `caller` manage the existing user `target`?
 * Caller: { uid, role, shopId } — Target: { uid, role, shopId }.
 * Returns { ok: true } or { error, message, status }.
 */
function authorizeTarget(caller, target) {
  if (!target) {
    return { error: 'user-not-found', message: 'Staff user not found.', status: 404 };
  }
  if (caller.role === 'super-admin') {
    if (target.role === 'super-admin' && target.uid !== caller.uid) {
      return {
        error: 'forbidden',
        message: 'Super-admin accounts cannot be managed through this server.',
        status: 403,
      };
    }
    return { ok: true };
  }
  // shop-admin: own shop only, and never other shop-admins/super-admins.
  if (target.shopId !== caller.shopId) {
    return { error: 'forbidden', message: 'That user belongs to a different shop.', status: 403 };
  }
  if (!SHOP_ASSIGNABLE_ROLES.includes(target.role)) {
    return {
      error: 'forbidden',
      message: 'Shop owners can only manage manager, counter-staff and floor-staff accounts.',
      status: 403,
    };
  }
  return { ok: true };
}

/** Roles allowed to upload tool photos (any active shop member). */
const SHOP_MEMBER_ROLES = ['shop-admin', 'manager', 'counter-staff', 'floor-staff'];

const MAX_IMAGE_BYTES = 4 * 1024 * 1024; // 4 MB decoded

/** Detect jpeg/png/webp from magic bytes. Returns type or null. */
function detectImageType(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 12) return null;
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'jpeg';
  if (
    buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47 &&
    buf[4] === 0x0d && buf[5] === 0x0a && buf[6] === 0x1a && buf[7] === 0x0a
  ) return 'png';
  if (
    buf.toString('ascii', 0, 4) === 'RIFF' &&
    buf.toString('ascii', 8, 12) === 'WEBP'
  ) return 'webp';
  return null;
}

/**
 * Validate POST /upload/image body { imageBase64, name? }.
 * Accepts a raw base64 string or a data: URL. Returns
 * { value: { imageBase64, name, imageType, byteLength } } or
 * { error, message }.
 */
function validateUploadInput(body) {
  if (!isPlainObject(body)) {
    return { error: 'invalid-body', message: 'Request body must be a JSON object.' };
  }
  let imageBase64 = typeof body.imageBase64 === 'string' ? body.imageBase64.trim() : '';
  const dataUrl = /^data:image\/(?:jpeg|png|webp);base64,(.+)$/is.exec(imageBase64);
  if (dataUrl) imageBase64 = dataUrl[1].replace(/\s/g, '');
  if (!imageBase64) {
    return { error: 'invalid-image', message: 'imageBase64 is required.' };
  }
  // Strict base64: alphabet + padding, length multiple of 4.
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(imageBase64) || imageBase64.length % 4 !== 0) {
    return { error: 'invalid-image', message: 'imageBase64 is not valid base64.' };
  }
  // Reject oversize before decoding fully (base64 inflates by ~4/3).
  if (imageBase64.length > Math.ceil(MAX_IMAGE_BYTES / 3) * 4 + 4) {
    return { error: 'image-too-large', message: 'Image is too large (max 4 MB).' };
  }
  const buf = Buffer.from(imageBase64, 'base64');
  if (buf.length === 0 || buf.length > MAX_IMAGE_BYTES) {
    return { error: 'image-too-large', message: 'Image is too large (max 4 MB).' };
  }
  const imageType = detectImageType(buf);
  if (!imageType) {
    return { error: 'invalid-image', message: 'Only JPEG, PNG or WebP images are allowed.' };
  }
  let name = null;
  if (body.name !== undefined && body.name !== null) {
    if (typeof body.name !== 'string') {
      return { error: 'invalid-name', message: 'name must be a string.' };
    }
    // Keep it filename-safe for ImgBB; never pass raw user text through.
    name = body.name.trim().replace(/[^A-Za-z0-9 _-]/g, '').slice(0, 100).trim() || null;
  }
  return { value: { imageBase64, name, imageType, byteLength: buf.length } };
}

const MAX_NOTIFICATION_TITLE = 100;
const MAX_NOTIFICATION_BODY = 500;
const MAX_NOTIFICATION_SHOPS = 500;

/**
 * Validate POST /notifications/send body { title, body, all?, shopIds? }.
 * Exactly one target mode: all === true XOR a non-empty shopIds array.
 * Returns { value: { title, body, all, shopIds } } (shopIds deduped,
 * empty when all is true) or { error: 'invalid-notification', message }.
 */
function validateNotificationInput(body) {
  const invalid = (message) => ({ error: 'invalid-notification', message });
  if (!isPlainObject(body)) {
    return invalid('Request body must be a JSON object.');
  }
  const title = typeof body.title === 'string' ? body.title.trim() : '';
  if (!title || title.length > MAX_NOTIFICATION_TITLE) {
    return invalid(`title is required (1-${MAX_NOTIFICATION_TITLE} characters).`);
  }
  const text = typeof body.body === 'string' ? body.body.trim() : '';
  if (!text || text.length > MAX_NOTIFICATION_BODY) {
    return invalid(`body is required (1-${MAX_NOTIFICATION_BODY} characters).`);
  }
  if (body.all !== undefined && typeof body.all !== 'boolean') {
    return invalid('all must be a boolean.');
  }
  let shopIds = [];
  if (body.shopIds !== undefined) {
    if (!Array.isArray(body.shopIds)) {
      return invalid('shopIds must be an array of shop ids.');
    }
    for (const id of body.shopIds) {
      if (typeof id !== 'string' || !id.trim()) {
        return invalid('shopIds must contain only non-empty shop id strings.');
      }
      const trimmed = id.trim();
      if (!shopIds.includes(trimmed)) shopIds.push(trimmed);
    }
    if (shopIds.length > MAX_NOTIFICATION_SHOPS) {
      return invalid(`shopIds is capped at ${MAX_NOTIFICATION_SHOPS} shops.`);
    }
  }
  const all = body.all === true;
  if (all === (shopIds.length > 0)) {
    return invalid('Provide exactly one of: all: true, or a non-empty shopIds array.');
  }
  return { value: { title, body: text, all, shopIds: all ? [] : shopIds } };
}

/**
 * Human hint for an FCM per-message (or whole-send) error code, or
 * null when we have nothing useful to add. Shown to the super admin
 * in the result dialog so a failed send names its likely cause
 * instead of just a count.
 */
function notificationErrorHint(code) {
  if (typeof code !== 'string') return null;
  switch (code) {
    case 'messaging/third-party-auth-error':
      return 'FCM rejected the server credentials. Enable the Firebase Cloud Messaging API for the toolrent-pro project and give the toolrent-server service account the Firebase Cloud Messaging Admin role.';
    case 'messaging/mismatched-credential':
      return 'The server credential belongs to a different Firebase project than the Shop app. The Render FIREBASE_SERVICE_ACCOUNT key must be from the same project as the Shop app google-services.json (toolrent-pro).';
    case 'messaging/sender-id-mismatch':
      return 'This device token was registered under a different Firebase project/sender. Check the Shop app google-services.json is from toolrent-pro, then reopen the Shop app to re-register.';
    case 'messaging/registration-token-not-registered':
    case 'messaging/invalid-registration-token':
      return 'Stale device token — the server removed it. Reopening the Shop app registers a fresh one.';
    case 'messaging/invalid-argument':
      return 'FCM rejected the message payload or token format.';
    case 'messaging/message-rate-exceeded':
    case 'messaging/device-message-rate-exceeded':
    case 'messaging/quota-exceeded':
      return 'FCM rate/quota limit hit. Wait a bit and send again.';
    case 'messaging/server-unavailable':
    case 'messaging/internal-error':
      return 'FCM had a temporary error. Try again in a few minutes.';
    default:
      break;
  }
  if (
    code.includes('permission') ||
    code.includes('unauthenticated') ||
    code.includes('unauthorized') ||
    code.includes('api-not-enabled') ||
    code.includes('service-disabled')
  ) {
    return 'FCM permission/API problem. Enable the Firebase Cloud Messaging API for toolrent-pro and give the toolrent-server service account the Firebase Cloud Messaging Admin role.';
  }
  return null;
}

module.exports = {
  ROLES,
  SHOP_ASSIGNABLE_ROLES,
  SUPER_ASSIGNABLE_ROLES,
  assignableRoles,
  canAssignRole,
  validateCreateInput,
  validatePatchInput,
  resolveCreateShopId,
  authorizeTarget,
  SHOP_MEMBER_ROLES,
  MAX_IMAGE_BYTES,
  detectImageType,
  validateUploadInput,
  MAX_NOTIFICATION_TITLE,
  MAX_NOTIFICATION_BODY,
  MAX_NOTIFICATION_SHOPS,
  validateNotificationInput,
  notificationErrorHint,
};
