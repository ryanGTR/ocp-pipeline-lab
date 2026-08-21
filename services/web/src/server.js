const express = require('express');
const app = express();
const API = process.env.API_URL || 'http://api:8000';

app.get('/', async (_req, res) => {
  let api = { error: 'unreachable' };
  try { api = await (await fetch(`${API}/api/info`)).json(); } catch (e) {}
  res.send(`<!doctype html><meta charset="utf-8">
    <body style="font-family:monospace;padding:2rem;line-height:1.8">
    <h1>OCP Pipeline Lab v3</h1>
    <p><b>banner</b> ${process.env.BANNER || '(no configmap)'}
       color=${process.env.FEATURE_COLOR || '-'}
       secret=${process.env.API_TOKEN ? 'present' : 'absent'}</p>
    <p><b>web</b>  commit=${process.env.GIT_SHA || 'unknown'}
       pod=${process.env.HOSTNAME} uid=${process.getuid()}</p>
    <p><b>api</b>  ${JSON.stringify(api)}</p>
    </body>`);
});

app.listen(8080, () => console.log('web on 8080'));
