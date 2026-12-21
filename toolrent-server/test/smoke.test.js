'use strict';

// Smoke test: server must boot WITHOUT Firebase credentials, answer /health,
// and return 503 (not crash) on staff endpoints. This is what makes the
// Render sleep test possible before the service-account key is set up.

delete process.env.FIREBASE_SERVICE_ACCOUNT;
delete process.env.FIREBASE_WEB_API_KEY;

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');

let server;
let base;

before(async () => {
  server = createApp().listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

after(() => server.close());

test('GET /health works without credentials', async () => {
  const res = await fetch(`${base}/health`);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.ok, true);
  assert.equal(body.firebase, 'not-configured');
  assert.ok(body.time);
});

test('staff endpoints return 503 when not configured', async () => {
  const res = await fetch(`${base}/staff/create`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ displayName: 'A', email: 'a@b.co', role: 'manager' }),
  });
  assert.equal(res.status, 503);
  const body = await res.json();
  assert.equal(body.error, 'server-not-configured');
});

test('unknown route returns JSON 404', async () => {
  const res = await fetch(`${base}/nope`);
  assert.equal(res.status, 404);
  assert.equal((await res.json()).error, 'not-found');
});
