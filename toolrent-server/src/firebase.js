'use strict';

/**
 * Lazy Firebase Admin initialization.
 *
 * The server must boot and answer /health even before credentials are set
 * (so the Render sleep test works first). Credentials come from the
 * FIREBASE_SERVICE_ACCOUNT env var: the full service-account JSON as one
 * string, set only in the Render dashboard. Key material is never logged.
 */

let adminApp = null;
let initAttempted = false;
let configured = false;

function parseServiceAccount(raw) {
  if (!raw || typeof raw !== 'string' || !raw.trim()) return null;
  try {
    const parsed = JSON.parse(raw);
    if (
      parsed &&
      parsed.type === 'service_account' &&
      typeof parsed.project_id === 'string' &&
      typeof parsed.client_email === 'string' &&
      typeof parsed.private_key === 'string'
    ) {
      return parsed;
    }
    return null;
  } catch {
    return null;
  }
}

function initFirebase() {
  if (initAttempted) return configured;
  initAttempted = true;

  const serviceAccount = parseServiceAccount(process.env.FIREBASE_SERVICE_ACCOUNT);
  if (!serviceAccount) {
    // Missing or malformed — server still runs; staff endpoints return 503.
    console.warn('[toolrent-server] FIREBASE_SERVICE_ACCOUNT not set or invalid; staff endpoints disabled.');
    configured = false;
    return configured;
  }

  try {
    // Required lazily so a missing/broken credential never blocks /health.
    const admin = require('firebase-admin');
    adminApp = admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
      projectId: serviceAccount.project_id,
    });
    configured = true;
    console.log(`[toolrent-server] Firebase Admin initialized for project ${serviceAccount.project_id}.`);
  } catch (err) {
    // Log the failure class only — never the credential contents.
    console.error('[toolrent-server] Firebase Admin init failed:', err && err.code ? err.code : 'unknown-error');
    adminApp = null;
    configured = false;
  }
  return configured;
}

function isConfigured() {
  return initFirebase();
}

function getAdmin() {
  if (!initFirebase()) return null;
  return require('firebase-admin');
}

function getAuth() {
  const admin = getAdmin();
  return admin ? admin.auth(adminApp) : null;
}

function getDb() {
  const admin = getAdmin();
  return admin ? admin.firestore(adminApp) : null;
}

function getMessaging() {
  const admin = getAdmin();
  return admin ? admin.messaging(adminApp) : null;
}

function serverTimestamp() {
  const admin = getAdmin();
  return admin ? admin.firestore.FieldValue.serverTimestamp() : null;
}

/**
 * Email a password-reset link via the Identity Toolkit REST API.
 * (Admin SDK's generatePasswordResetLink only returns a link; it does not
 * send email. sendOobCode with the project's Web API key does.)
 * Returns true if the email was accepted by Google, false otherwise.
 */
async function sendPasswordResetEmail(email) {
  const apiKey = process.env.FIREBASE_WEB_API_KEY;
  if (!apiKey) return false;
  try {
    const res = await fetch(
      `https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=${encodeURIComponent(apiKey)}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ requestType: 'PASSWORD_RESET', email }),
      }
    );
    return res.ok;
  } catch {
    return false;
  }
}

function hasWebApiKey() {
  return Boolean(process.env.FIREBASE_WEB_API_KEY);
}

module.exports = {
  parseServiceAccount,
  isConfigured,
  getAuth,
  getDb,
  getMessaging,
  serverTimestamp,
  sendPasswordResetEmail,
  hasWebApiKey,
};
