import express from 'express';
import { createHmac, timingSafeEqual } from 'node:crypto';

export function validSignature(rawBody, signature, appSecret) {
  if (!Buffer.isBuffer(rawBody) || typeof signature !== 'string' ||
      !/^sha256=[a-fA-F0-9]{64}$/.test(signature)) return false;
  const expected = createHmac('sha256', appSecret).update(rawBody).digest();
  return timingSafeEqual(expected, Buffer.from(signature.slice(7), 'hex'));
}

function matchingToken(value, expected) {
  if (typeof value !== 'string') return false;
  const actualBuffer = Buffer.from(value);
  const expectedBuffer = Buffer.from(expected);
  return actualBuffer.length === expectedBuffer.length &&
    timingSafeEqual(actualBuffer, expectedBuffer);
}

// Extension points only: default handlers intentionally do not persist events.
export function createApp({ verifyToken, appSecret, onMessage = async () => {},
  onStatus = async () => {}, logger = console } = {}) {
  if (typeof verifyToken !== 'string' || !verifyToken.trim() ||
      typeof appSecret !== 'string' || !appSecret.trim()) {
    throw new Error('META_VERIFY_TOKEN e META_APP_SECRET sao obrigatorios.');
  }
  const app = express();
  app.disable('x-powered-by');
  app.get('/healthz', (_req, res) => res.json({ status: 'ok' }));

  app.get('/webhooks/whatsapp', (req, res) => {
    const challenge = req.query['hub.challenge'];
    if (req.query['hub.mode'] !== 'subscribe' ||
        !matchingToken(req.query['hub.verify_token'], verifyToken) ||
        typeof challenge !== 'string' || !challenge.length) {
      return res.sendStatus(403);
    }
    return res.status(200).type('text/plain').send(challenge);
  });

  // Never install express.json() before this route: HMAC uses original bytes.
  // No decompression: a proxy must also preserve the signed body unchanged.
  app.post('/webhooks/whatsapp', express.raw({
    type: () => true, limit: '1mb', inflate: false,
  }), async (req, res) => {
    if (!validSignature(req.body, req.get('X-Hub-Signature-256'), appSecret)) {
      return res.sendStatus(403);
    }
    let payload;
    try { payload = JSON.parse(req.body.toString('utf8')); }
    catch { return res.status(400).send('Invalid JSON'); }

    if (payload?.object !== 'whatsapp_business_account') return res.sendStatus(200);
    let messages = 0;
    let statuses = 0;
    try {
      for (const entry of Array.isArray(payload.entry) ? payload.entry : []) {
        for (const change of Array.isArray(entry?.changes) ? entry.changes : []) {
          if (change?.field !== 'messages') continue;
          const value = change.value;
          for (const message of Array.isArray(value?.messages) ? value.messages : []) {
            await onMessage(message, value.metadata);
            messages++;
          }
          for (const status of Array.isArray(value?.statuses) ? value.statuses : []) {
            await onStatus(status, value.metadata);
            statuses++;
          }
        }
      }
      // Never log payloads, headers, query strings, phone numbers or secrets.
      logger.info('whatsapp_webhook_received', { messages, statuses });
      return res.sendStatus(200);
    } catch {
      logger.error('whatsapp_webhook_processing_failed');
      return res.sendStatus(500);
    }
  });
  app.use((err, _req, res, _next) => {
    const status = err.type === 'entity.too.large' ? 413 :
      err.status === 415 ? 415 : 400;
    res.status(status).send('Request rejected');
  });
  return app;
}
