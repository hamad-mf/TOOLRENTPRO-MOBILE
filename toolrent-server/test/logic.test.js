'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const logic = require('../src/logic');
const { parseServiceAccount } = require('../src/firebase');

test('shop-admin can assign staff roles but not shop-admin/super-admin', () => {
  assert.equal(logic.canAssignRole('shop-admin', 'manager'), true);
  assert.equal(logic.canAssignRole('shop-admin', 'counter-staff'), true);
  assert.equal(logic.canAssignRole('shop-admin', 'floor-staff'), true);
  assert.equal(logic.canAssignRole('shop-admin', 'shop-admin'), false);
  assert.equal(logic.canAssignRole('shop-admin', 'super-admin'), false);
});

test('super-admin can assign shop-admin but never super-admin', () => {
  assert.equal(logic.canAssignRole('super-admin', 'shop-admin'), true);
  assert.equal(logic.canAssignRole('super-admin', 'super-admin'), false);
});

test('other roles cannot assign anything', () => {
  assert.equal(logic.canAssignRole('manager', 'floor-staff'), false);
  assert.equal(logic.canAssignRole('floor-staff', 'floor-staff'), false);
});

test('validateCreateInput normalizes and accepts valid input', () => {
  const r = logic.validateCreateInput({
    displayName: '  Ravi Kumar ',
    email: ' Ravi@Example.COM ',
    role: 'counter-staff',
  });
  assert.deepEqual(r.value, {
    displayName: 'Ravi Kumar',
    email: 'ravi@example.com',
    role: 'counter-staff',
    shopId: null,
  });
});

test('validateCreateInput rejects bad email / role / name', () => {
  assert.equal(logic.validateCreateInput({ displayName: 'A', email: 'nope', role: 'manager' }).error, 'invalid-email');
  assert.equal(logic.validateCreateInput({ displayName: 'A', email: 'a@b.co', role: 'boss' }).error, 'invalid-role');
  assert.equal(logic.validateCreateInput({ displayName: ' ', email: 'a@b.co', role: 'manager' }).error, 'invalid-display-name');
  assert.equal(logic.validateCreateInput(null).error, 'invalid-body');
});

test('validatePatchInput requires at least one valid field', () => {
  assert.equal(logic.validatePatchInput({}).error, 'no-fields');
  assert.equal(logic.validatePatchInput({ active: 'yes' }).error, 'invalid-active');
  assert.deepEqual(logic.validatePatchInput({ active: false }).value, { active: false });
  assert.deepEqual(logic.validatePatchInput({ role: 'manager', extra: 1 }).value, { role: 'manager' });
});

test('resolveCreateShopId pins shop-admin to own shop', () => {
  const caller = { uid: 'u1', role: 'shop-admin', shopId: 'shopA' };
  assert.deepEqual(logic.resolveCreateShopId(caller, null), { shopId: 'shopA' });
  assert.deepEqual(logic.resolveCreateShopId(caller, 'shopA'), { shopId: 'shopA' });
  assert.equal(logic.resolveCreateShopId(caller, 'shopB').status, 403);
});

test('resolveCreateShopId requires shopId for super-admin', () => {
  const caller = { uid: 'u0', role: 'super-admin', shopId: null };
  assert.equal(logic.resolveCreateShopId(caller, null).status, 400);
  assert.deepEqual(logic.resolveCreateShopId(caller, 'shopB'), { shopId: 'shopB' });
});

test('authorizeTarget: shop-admin only own-shop staff', () => {
  const caller = { uid: 'owner', role: 'shop-admin', shopId: 'shopA' };
  assert.equal(logic.authorizeTarget(caller, { uid: 's1', role: 'manager', shopId: 'shopA' }).ok, true);
  assert.equal(logic.authorizeTarget(caller, { uid: 's2', role: 'manager', shopId: 'shopB' }).status, 403);
  assert.equal(logic.authorizeTarget(caller, { uid: 's3', role: 'shop-admin', shopId: 'shopA' }).status, 403);
  assert.equal(logic.authorizeTarget(caller, null).status, 404);
});

test('authorizeTarget: super-admin cannot manage other super-admins', () => {
  const caller = { uid: 'root', role: 'super-admin', shopId: null };
  assert.equal(logic.authorizeTarget(caller, { uid: 'o1', role: 'shop-admin', shopId: 'shopA' }).ok, true);
  assert.equal(logic.authorizeTarget(caller, { uid: 'root2', role: 'super-admin', shopId: null }).status, 403);
});

test('parseServiceAccount accepts valid JSON, rejects junk without throwing', () => {
  const good = JSON.stringify({
    type: 'service_account',
    project_id: 'toolrent-pro',
    client_email: 'x@y.iam.gserviceaccount.com',
    private_key: '-----BEGIN PRIVATE KEY-----\n...',
  });
  assert.equal(parseServiceAccount(good).project_id, 'toolrent-pro');
  assert.equal(parseServiceAccount(''), null);
  assert.equal(parseServiceAccount(undefined), null);
  assert.equal(parseServiceAccount('not json'), null);
  assert.equal(parseServiceAccount('{"type":"service_account"}'), null);
});
