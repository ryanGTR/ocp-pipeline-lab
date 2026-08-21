// zero-dependency HTTP server; /health for ibm-health-check
const http = require('http');
const port = process.env.PORT || 8080;
http.createServer((req, res) => {
  if (req.url === '/health') { res.writeHead(200, {'Content-Type': 'application/json'}); return res.end('{"status":"UP"}'); }
  res.writeHead(200, {'Content-Type': 'text/plain'});
  res.end(`demo-node ${process.env.GIT_SHA || 'dev'}\n`);
}).listen(port, () => console.log(`listening on ${port}`));
