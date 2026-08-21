// minimal smoke test: module loads, /health answers 200
const http = require('http');
process.env.PORT = 18080;
require('./server.js');
setTimeout(() => {
  http.get('http://127.0.0.1:18080/health', res => { console.log('health', res.statusCode); process.exit(res.statusCode === 200 ? 0 : 1); })
      .on('error', e => { console.error(e); process.exit(1); });
}, 300);
