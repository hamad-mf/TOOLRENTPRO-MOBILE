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
};
