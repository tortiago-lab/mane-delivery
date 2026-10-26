import { createApp } from './app.js';

const app = createApp({
  verifyToken: process.env.META_VERIFY_TOKEN,
  appSecret: process.env.META_APP_SECRET,
});
const port = Number(process.env.PORT || 3000);
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('PORT invalida.');
}
const server = app.listen(port, '0.0.0.0', () => {
  console.info('WhatsApp webhook iniciado', { port });
});
for (const signal of ['SIGTERM', 'SIGINT']) {
  process.on(signal, () => {
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(1), 10000).unref();
  });
}
