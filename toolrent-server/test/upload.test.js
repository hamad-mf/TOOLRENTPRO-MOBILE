'use strict';

// POST /upload/image: auth, validation, not-configured, ImgBB proxy.
// Firebase + ImgBB are injected fakes — no network, no real keys.

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const logic = require('../src/logic');

// Minimal valid JPEG: SOI + APP0 marker bytes (magic-byte check only).
const JPEG_B64 = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1]).toString('base64');
const PNG_B64 = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0]).toString('base64');
const WEBP_B64 = Buffer.concat([
  Buffer.from('RIFF', 'ascii'), Buffer.from([0x10, 0, 0, 0]), Buffer.from('WEBP', 'ascii'),
]).toString('base64');

function memberCaller(role = 'counter-staff') {
  return async (req) => {
    const header = req.get('authorization') || '';
    if (!/^Bearer\s+.+$/i.test(header)) {
      throw { status: 401, error: 'unauthenticated', message: 'Missing Bearer ID token.' };
    }
    // Shop-active check is injected in tests (Firestore in production).
    return { uid: 'u1', role, shopId: 'shop1', active: true };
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

function upload(base, body, headers = { Authorization: 'Bearer test-token' }) {
  return fetch(`${base}/upload/image`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: JSON.stringify(body),
  });
}

test('validateUploadInput accepts jpeg/png/webp and data URLs', () => {
  for (const imageBase64 of [JPEG_B64, PNG_B64, WEBP_B64]) {
    assert.equal(logic.validateUploadInput({ imageBase64 }).error, undefined);
  }
  const dataUrl = logic.validateUploadInput({ imageBase64: `data:image/jpeg;base64,${JPEG_B64}` });
  assert.equal(dataUrl.value.imageType, 'jpeg');
  assert.equal(dataUrl.value.imageBase64, JPEG_B64);
});

test('validateUploadInput rejects bad base64, non-images and oversize', () => {
  assert.equal(logic.validateUploadInput({}).error, 'invalid-image');
  assert.equal(logic.validateUploadInput({ imageBase64: 'not!base64' }).error, 'invalid-image');
  const text = Buffer.from('hello world, not an image').toString('base64');
  assert.equal(logic.validateUploadInput({ imageBase64: text }).error, 'invalid-image');
  const big = Buffer.alloc(logic.MAX_IMAGE_BYTES + 1);
  big[0] = 0xff; big[1] = 0xd8; big[2] = 0xff;
  assert.equal(
    logic.validateUploadInput({ imageBase64: big.toString('base64') }).error,
    'image-too-large'
  );
});

test('upload requires auth', async () => {
  await withServer(
    { callerResolver: memberCaller('super-admin'), imgbbApiKey: 'test-key' },
    async (base) => {
      const res = await upload(base, { imageBase64: JPEG_B64 }, {});
      assert.equal(res.status, 401);
      assert.equal((await res.json()).error, 'unauthenticated');
    }
  );
});

test('upload rejects unknown roles', async () => {
  await withServer(
    { callerResolver: memberCaller('customer'), imgbbApiKey: 'test-key' },
    async (base) => {
      const res = await upload(base, { imageBase64: JPEG_B64 });
      assert.equal(res.status, 403);
      assert.equal((await res.json()).error, 'forbidden');
    }
  );
});

test('upload returns 503 when ImgBB key is not configured', async () => {
  await withServer(
    { callerResolver: memberCaller('super-admin'), imgbbApiKey: '' },
    async (base) => {
      const res = await upload(base, { imageBase64: JPEG_B64 });
      assert.equal(res.status, 503);
      assert.equal((await res.json()).error, 'image-upload-not-configured');
    }
  );
});

test('upload validates image before calling ImgBB', async () => {
  let called = false;
  await withServer(
    {
      callerResolver: memberCaller('super-admin'),
      imgbbApiKey: 'test-key',
      fetchImpl: async () => { called = true; throw new Error('must not be called'); },
    },
    async (base) => {
      const res = await upload(base, { imageBase64: Buffer.from('nope nope nope').toString('base64') });
      assert.equal(res.status, 400);
      assert.equal((await res.json()).error, 'invalid-image');
      assert.equal(called, false);
    }
  );
});

test('upload proxies to ImgBB and returns urls without leaking the key', async () => {
  let seen = null;
  await withServer(
    {
      callerResolver: memberCaller('super-admin'),
      imgbbApiKey: 'secret-test-key',
      fetchImpl: async (url, init) => {
        seen = { url, body: init.body };
        return {
          ok: true,
          status: 200,
          json: async () => ({
            data: {
              url: 'https://i.ibb.co/abc/tool.jpg',
              display_url: 'https://i.ibb.co/abc/tool-display.jpg',
              thumb: { url: 'https://i.ibb.co/abc/tool-thumb.jpg' },
            },
          }),
        };
      },
    },
    async (base) => {
      const res = await upload(base, { imageBase64: JPEG_B64, name: 'Angle Grinder!' });
      assert.equal(res.status, 201);
      const body = await res.json();
      assert.equal(body.url, 'https://i.ibb.co/abc/tool.jpg');
      assert.equal(body.displayUrl, 'https://i.ibb.co/abc/tool-display.jpg');
      assert.equal(body.thumbUrl, 'https://i.ibb.co/abc/tool-thumb.jpg');
      assert.ok(!JSON.stringify(body).includes('secret-test-key'));
      assert.equal(seen.url, 'https://api.imgbb.com/1/upload');
      const form = new URLSearchParams(seen.body);
      assert.equal(form.get('key'), 'secret-test-key');
      assert.equal(form.get('image'), JPEG_B64);
      assert.equal(form.get('name'), 'Angle Grinder');
    }
  );
});

test('upload maps ImgBB failure to 502', async () => {
  await withServer(
    {
      callerResolver: memberCaller('super-admin'),
      imgbbApiKey: 'test-key',
      fetchImpl: async () => ({ ok: false, status: 400, json: async () => ({ error: { message: 'bad' } }) }),
    },
    async (base) => {
      const res = await upload(base, { imageBase64: JPEG_B64 });
      assert.equal(res.status, 502);
      assert.equal((await res.json()).error, 'image-upload-failed');
    }
  );
});
