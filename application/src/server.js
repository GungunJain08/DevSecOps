'use strict';

const { createApp } = require('./app');

const PORT = Number(process.env.PORT || 3000);
const app = createApp();

const server = app.listen(PORT, '0.0.0.0', () => {
  console.log(JSON.stringify({
    level: 'info',
    message: 'UC08 DevSecOps application started',
    port: PORT
  }));
});

process.on('SIGTERM', () => {
  server.close(() => {
    process.exit(0);
  });
});
