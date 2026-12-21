'use strict';

const { createApp } = require('./app');
const fb = require('./firebase');

const port = Number(process.env.PORT) || 3000;

const app = createApp();

app.listen(port, () => {
  console.log(`[toolrent-server] Listening on port ${port}.`);
  console.log(
    `[toolrent-server] Firebase: ${fb.isConfigured() ? 'configured' : 'NOT configured (staff endpoints return 503)'}`
  );
});
