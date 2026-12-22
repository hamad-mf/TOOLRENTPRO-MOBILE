'use strict';

// POST /notifications/send: super-admin only, FCM via injected fakes.
// Fake db/messaging mirror the Firestore/Admin SDK shapes app.js uses:
// collection('shops').where('active','==',true).get(),
// collection('shops').doc(id).get(),
// collection('shops').doc(id).collection('devices').get() -> docs {id,data(),ref}
// messaging.sendEachForMulticast({tokens,...}) -> {responses:[{success,error?}]}

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const logic = require('../src/logic');

function caller(role = 'super-admin', active = true) {
  return async (req) => {
    const header = req.get('authorization') || '';
    if (!/^Bearer\s+.+$/i.test(header)) {
      throw { status: 401, error: 'unauthenticated', message: 'Missing Bearer ID token.' };
    }
    return { uid: 'u1', role, shopId: role === 'super-admin' ? null : 'shop1', active };
  };
}

/**
 * shops: { shopId: { active, devices: [{ id, token }] } }
 * Returns { db, deleted, queries } — deleted holds device doc paths
 * passed to ref.delete(), queries records where() calls.
 */
function makeFakeDb(shops) {
  const deleted = [];
  const queries = [];

  function deviceDoc(shopId, device) {
    const path = `shops/${shopId}/devices/${device.id}`;
    return {
      id: device.id,
      data: () => ({ token: device.token }),
      ref: {
        id: device.id,
        path,
        delete: async () => { deleted.push(path); },
      },
    };
  }

  function shopDoc(id) {
    return {
      get: async () => {
        const shop = shops[id];
        return shop
          ? { exists: true, id, data: () => ({ active: shop.active }) }
          : { exists: false, id, data: () => undefined };
      },
      collection: (name) => {
        assert.equal(name, 'devices');
        return {
          get: async () => ({
            docs: ((shops[id] && shops[id].devices) || []).map((d) => deviceDoc(id, d)),
          }),
        };
      },
    };
  }

  const db = {
    collection: (name) => {
      assert.equal(name, 'shops');
      return {
        doc: shopDoc,
        where: (field, op, value) => {
          queries.push([field, op, value]);
          return {
            get: async () => ({
              docs: Object.entries(shops)
                .filter(([, shop]) => shop[field] === value)
                .map(([id, shop]) => ({ id, data: () => ({ active: shop.active }) })),
            }),
          };
        },
      };
    },
  };
  return { db, deleted, queries };
}

/**
 * outcome(token) -> { success: true } | { success: false, error: { code } }
 * or throw to simulate a whole-send FCM failure.
 */
function makeFakeMessaging(outcome = () => ({ success: true })) {
  const calls = [];
  return {
    calls,
    sendEachForMulticast: async (message) => {
      calls.push(message);
      const responses = message.tokens.map((token) => outcome(token));
      return {
        responses,
        successCount: responses.filter((r) => r.success).length,
        failureCount: responses.filter((r) => !r.success).length,
      };
    },
  };
}

async function withServer(options, run) {
  const server = createApp(options).listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    await run(base);
  } finally {
    server.close();
  }
}

function send(base, body, headers = { Authorization: 'Bearer test-token' }) {
  return fetch(`${base}/notifications/send`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: JSON.stringify(body),
  });
}

const VALID = { title: 'Hello', body: 'Offer today', all: true };

// ---- validateNotificationInput -------------------------------------------

test('validateNotificationInput accepts all and selected, trims and dedupes', () => {
  assert.deepEqual(
    logic.validateNotificationInput({ title: '  Hi ', body: ' There ', all: true }).value,
    { title: 'Hi', body: 'There', all: true, shopIds: [] }
  );
  assert.deepEqual(
    logic.validateNotificationInput({
      title: 'Hi', body: 'There', shopIds: [' shop1 ', 'shop2', 'shop1'],
    }).value,
    { title: 'Hi', body: 'There', all: false, shopIds: ['shop1', 'shop2'] }
  );
  // all:false with shopIds is the selected mode, not an error.
  assert.equal(
    logic.validateNotificationInput({ title: 'Hi', body: 'There', all: false, shopIds: ['s1'] }).error,
    undefined
  );
});

test('validateNotificationInput rejects bad title/body', () => {
  const bad = [
    { body: 'x', all: true },
    { title: '   ', body: 'x', all: true },
    { title: 'x'.repeat(101), body: 'x', all: true },
    { title: 42, body: 'x', all: true },
    { title: 'x', all: true },
    { title: 'x', body: '  ', all: true },
    { title: 'x', body: 'x'.repeat(501), all: true },
    null,
    'nope',
  ];
  for (const input of bad) {
    assert.equal(logic.validateNotificationInput(input).error, 'invalid-notification', JSON.stringify(input));
  }
  // Boundary lengths pass.
  assert.equal(logic.validateNotificationInput({
    title: 'x'.repeat(100), body: 'y'.repeat(500), all: true,
  }).error, undefined);
});

test('validateNotificationInput requires exactly one target mode', () => {
  const bad = [
    { title: 't', body: 'b' }, // neither
    { title: 't', body: 'b', all: false }, // neither
    { title: 't', body: 'b', shopIds: [] }, // empty selection
    { title: 't', body: 'b', all: true, shopIds: ['s1'] }, // both
    { title: 't', body: 'b', all: 'yes' }, // all not boolean
    { title: 't', body: 'b', shopIds: 's1' }, // shopIds not array
    { title: 't', body: 'b', shopIds: ['s1', ''] }, // blank id
    { title: 't', body: 'b', shopIds: ['s1', 7] }, // non-string id
    { title: 't', body: 'b', shopIds: Array.from({ length: 501 }, (_, i) => `s${i}`) }, // over cap
  ];
  for (const input of bad) {
    assert.equal(logic.validateNotificationInput(input).error, 'invalid-notification', JSON.stringify(input));
  }
});

// ---- auth -----------------------------------------------------------------

test('send rejects shop-admin with 403 and never calls FCM', async () => {
  const { db } = makeFakeDb({ shop1: { active: true, devices: [{ id: 'd1', token: 'tok1' }] } });
  const messaging = makeFakeMessaging();
  await withServer({ callerResolver: caller('shop-admin'), db, messaging }, async (base) => {
    const res = await send(base, VALID);
    assert.equal(res.status, 403);
    assert.equal((await res.json()).error, 'forbidden');
    assert.equal(messaging.calls.length, 0);
  });
});

test('send rejects inactive super-admin with 403', async () => {
  const { db } = makeFakeDb({});
  const messaging = makeFakeMessaging();
  await withServer({ callerResolver: caller('super-admin', false), db, messaging }, async (base) => {
    const res = await send(base, VALID);
    assert.equal(res.status, 403);
    assert.equal(messaging.calls.length, 0);
  });
});

test('send requires auth', async () => {
  const { db } = makeFakeDb({});
  await withServer(
    { callerResolver: caller(), db, messaging: makeFakeMessaging() },
    async (base) => {
      const res = await send(base, VALID, {});
      assert.equal(res.status, 401);
      assert.equal((await res.json()).error, 'unauthenticated');
    }
  );
});

test('send validates body over HTTP with 400 invalid-notification', async () => {
  const { db } = makeFakeDb({});
  const messaging = makeFakeMessaging();
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, { title: 't', body: 'b', all: true, shopIds: ['s1'] });
    assert.equal(res.status, 400);
    const body = await res.json();
    assert.equal(body.error, 'invalid-notification');
    assert.ok(body.message);
    assert.equal(messaging.calls.length, 0);
  });
});

// ---- targeting / collection ------------------------------------------------

test('selected send skips unknown/inactive shops and dedupes tokens', async () => {
  const { db } = makeFakeDb({
    shop1: { active: true, devices: [{ id: 'd1', token: 'tok-shared' }, { id: 'd2', token: 'tok-1' }] },
    shop2: { active: true, devices: [{ id: 'd3', token: 'tok-shared' }, { id: 'd4', token: '' }] },
    shop3: { active: false, devices: [{ id: 'd5', token: 'tok-suspended' }] },
  });
  const messaging = makeFakeMessaging();
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, {
      title: 'Hello', body: 'Offer today', shopIds: ['shop1', 'shop2', 'shop3', 'ghost'],
    });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), {
      targetShops: 2, // shop1 + shop2; suspended and unknown skipped
      devices: 2, // tok-shared deduped, blank token ignored
      sent: 2,
      failed: 0,
      invalidRemoved: 0,
      errorSummary: [],
    });
    assert.equal(messaging.calls.length, 1);
    assert.deepEqual(messaging.calls[0], {
      tokens: ['tok-shared', 'tok-1'],
      notification: { title: 'Hello', body: 'Offer today' },
      android: { priority: 'high', notification: { channelId: 'toolrent_notifications' } },
      data: { type: 'custom' },
    });
  });
});

test('all send targets only active shops via where(active == true)', async () => {
  const { db, queries } = makeFakeDb({
    shop1: { active: true, devices: [{ id: 'd1', token: 'tok-1' }] },
    shop2: { active: false, devices: [{ id: 'd2', token: 'tok-2' }] },
    shop3: { active: true, devices: [] },
  });
  const messaging = makeFakeMessaging();
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, VALID);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), {
      targetShops: 2, devices: 1, sent: 1, failed: 0, invalidRemoved: 0,
      errorSummary: [],
    });
    assert.deepEqual(queries, [['active', '==', true]]);
    assert.deepEqual(messaging.calls[0].tokens, ['tok-1']);
  });
});

test('zero devices is a 200 with zero counts and no FCM call', async () => {
  const { db } = makeFakeDb({
    shop1: { active: true, devices: [] },
    shop2: { active: true, devices: [{ id: 'd1', token: '  ' }] },
  });
  const messaging = makeFakeMessaging();
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, VALID);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), {
      targetShops: 2, devices: 0, sent: 0, failed: 0, invalidRemoved: 0,
      errorSummary: [],
    });
    assert.equal(messaging.calls.length, 0);
  });
});

// ---- per-token results ------------------------------------------------------

test('invalid tokens delete their device docs; other failures count as failed', async () => {
  const { db, deleted } = makeFakeDb({
    shop1: {
      active: true,
      devices: [
        { id: 'd1', token: 'tok-ok' },
        { id: 'd2', token: 'tok-gone' },
        { id: 'd3', token: 'tok-bad' },
        { id: 'd4', token: 'tok-quota' },
      ],
    },
    // Same dead token held by a second shop: both docs must be cleaned.
    shop2: { active: true, devices: [{ id: 'd5', token: 'tok-gone' }] },
  });
  const messaging = makeFakeMessaging((token) => {
    if (token === 'tok-gone') {
      return { success: false, error: { code: 'messaging/registration-token-not-registered' } };
    }
    if (token === 'tok-bad') {
      return { success: false, error: { code: 'messaging/invalid-registration-token' } };
    }
    if (token === 'tok-quota') {
      return { success: false, error: { code: 'messaging/message-rate-exceeded' } };
    }
    return { success: true };
  });
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, VALID);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), {
      targetShops: 2,
      devices: 4,
      sent: 1,
      failed: 1, // quota only; invalid tokens are not "failed"
      invalidRemoved: 3, // d2 + d5 (tok-gone) + d3 (tok-bad)
      errorSummary: [
        {
          code: 'messaging/registration-token-not-registered',
          count: 1,
          hint: 'Stale device token — the server removed it. Reopening the Shop app registers a fresh one.',
        },
        {
          code: 'messaging/invalid-registration-token',
          count: 1,
          hint: 'Stale device token — the server removed it. Reopening the Shop app registers a fresh one.',
        },
        {
          code: 'messaging/message-rate-exceeded',
          count: 1,
          hint: 'FCM rate/quota limit hit. Wait a bit and send again.',
        },
      ],
    });
    assert.deepEqual(deleted.sort(), [
      'shops/shop1/devices/d2',
      'shops/shop1/devices/d3',
      'shops/shop2/devices/d5',
    ]);
  });
});

test('sends in batches of 500 tokens', async () => {
  const devices = Array.from({ length: 501 }, (_, i) => ({ id: `d${i}`, token: `tok-${i}` }));
  const { db } = makeFakeDb({ shop1: { active: true, devices } });
  const messaging = makeFakeMessaging();
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, { title: 't', body: 'b', shopIds: ['shop1'] });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.devices, 501);
    assert.equal(body.sent, 501);
    assert.deepEqual(messaging.calls.map((c) => c.tokens.length), [500, 1]);
    assert.equal(messaging.calls[1].android.notification.channelId, 'toolrent_notifications');
  });
});

// ---- whole-send FCM failures -------------------------------------------------

test('FCM permission failure maps to 502 with setup hint, no internals leaked', async () => {
  const { db } = makeFakeDb({
    shop1: { active: true, devices: [{ id: 'd1', token: 'tok-1' }] },
  });
  const messaging = {
    sendEachForMulticast: async () => {
      const err = new Error('secret internal detail from Google');
      err.code = 'messaging/mismatched-credential';
      throw err;
    },
  };
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, VALID);
    assert.equal(res.status, 502);
    const body = await res.json();
    assert.equal(body.error, 'notification-send-failed');
    assert.match(body.message, /Firebase Cloud Messaging API/);
    assert.match(body.message, /service account/);
    assert.deepEqual(body.errorSummary, [{
      code: 'messaging/mismatched-credential',
      count: 1,
      hint: 'The server credential belongs to a different Firebase project than the Shop app. The Render FIREBASE_SERVICE_ACCOUNT key must be from the same project as the Shop app google-services.json (toolrent-pro).',
    }]);
    assert.ok(!JSON.stringify(body).includes('secret internal detail'));
  });
});

test('other FCM throw maps to generic 502', async () => {
  const { db } = makeFakeDb({
    shop1: { active: true, devices: [{ id: 'd1', token: 'tok-1' }] },
  });
  const messaging = {
    sendEachForMulticast: async () => {
      const err = new Error('socket exploded');
      err.code = 'messaging/internal-error';
      throw err;
    },
  };
  await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
    const res = await send(base, VALID);
    assert.equal(res.status, 502);
    const body = await res.json();
    assert.equal(body.error, 'notification-send-failed');
    assert.deepEqual(body.errorSummary, [{
      code: 'messaging/internal-error',
      count: 1,
      hint: 'FCM had a temporary error. Try again in a few minutes.',
    }]);
    assert.ok(!JSON.stringify(body).includes('socket exploded'));
  });
});

test('send is rate limited to 10/min/IP', async () => {
  const { db } = makeFakeDb({ shop1: { active: true, devices: [] } });
  await withServer(
    { callerResolver: caller(), db, messaging: makeFakeMessaging() },
    async (base) => {
      for (let i = 0; i < 10; i += 1) {
        const res = await send(base, VALID);
        assert.equal(res.status, 200, `request ${i + 1}`);
        await res.json();
      }
      const res = await send(base, VALID);
      assert.equal(res.status, 429);
      assert.equal((await res.json()).error, 'rate-limited');
    }
  );
});

// ---- error diagnostics -------------------------------------------------------

test('single-device third-party-auth failure surfaces code + hint, token never logged', async () => {
  const { db } = makeFakeDb({
    shop1: { active: true, devices: [{ id: 'd1', token: 'tok-secret-123' }] },
  });
  const messaging = makeFakeMessaging(() => ({
    success: false,
    error: {
      code: 'messaging/third-party-auth-error',
      message: 'Auth error for token tok-secret-123',
    },
  }));
  const logged = [];
  const originalError = console.error;
  console.error = (...args) => logged.push(args.join(' '));
  try {
    await withServer({ callerResolver: caller(), db, messaging }, async (base) => {
      const res = await send(base, VALID);
      assert.equal(res.status, 200);
      const body = await res.json();
      assert.equal(body.sent, 0);
      assert.equal(body.failed, 1);
      assert.equal(body.invalidRemoved, 0);
      assert.equal(body.errorSummary.length, 1);
      assert.equal(body.errorSummary[0].code, 'messaging/third-party-auth-error');
      assert.equal(body.errorSummary[0].count, 1);
      assert.match(body.errorSummary[0].hint, /Firebase Cloud Messaging API/);
      assert.match(body.errorSummary[0].hint, /Firebase Cloud Messaging Admin/);
      assert.ok(!JSON.stringify(body).includes('tok-secret-123'));
    });
  } finally {
    console.error = originalError;
  }
  assert.ok(logged.some((line) => line.includes('messaging/third-party-auth-error')));
  assert.ok(!logged.join('\n').includes('tok-secret-123'));
});

test('notificationErrorHint maps known codes, null for unknown', () => {
  assert.match(logic.notificationErrorHint('messaging/sender-id-mismatch'), /different Firebase project/);
  assert.match(logic.notificationErrorHint('messaging/permission-denied'), /Firebase Cloud Messaging API/);
  assert.match(logic.notificationErrorHint('app/api-not-enabled'), /Firebase Cloud Messaging Admin/);
  assert.equal(logic.notificationErrorHint('messaging/some-new-code'), null);
  assert.equal(logic.notificationErrorHint(undefined), null);
});
