// The site and the store's functions on this machine, for trying the whole
// flow before anything is deployed. Never part of a deployment.
//
//   node api/_dev/server.js                       a made-up Paddle, in memory
//   node --env-file=<file outside the repo> api/_dev/server.js
//                                                 the real sandbox (or live)
//                                                 keys from that file
//
// PORT (default 8787) and STORE_DATA (a folder to keep the ledger in between
// runs) are optional. With a made-up Paddle, POST /__fake/<pay|decline|refund|
// approve|reject|chargeback|resend>?t=<txn> makes it send what Paddle would.
// The owner's desk for characters and their codes (desk.js) is at /__desk/,
// on this server's own database, whatever keys are used.

import { randomBytes } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { readFile, stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createService } from '../_lib/service.js';
import { createDeskPage } from './desk-page.js';
import { createDesk } from './gifts.js';
import { fakeEnv, fakePaddle, localDatabase } from './local.js';

const site = fileURLToPath(new URL('../../', import.meta.url));
const port = Number(process.env.PORT ?? 8787);
const made = !process.env.PADDLE_SANDBOX_API_KEY && !process.env.PADDLE_LIVE_API_KEY;
const env = made ? { ...fakeEnv(process.env.PADDLE_SANDBOX_ORIGIN ?? `https://localhost:${port}`), ...process.env } : process.env;
const paddle = made ? fakePaddle(env) : null;
const local = await localDatabase(process.env.STORE_DATA || undefined);
const services = {};
for (const environment of ['sandbox', 'live']) {
  services[environment] = createService({ environment, db: local.db, env, ...(paddle ? { fetcher: paddle.fetcher } : {}) });
}

const deskKey = randomBytes(24).toString('base64url');
const deskPage = createDeskPage({
  desk: createDesk(local.db, 'sandbox'),
  environment: 'sandbox',
  key: deskKey,
  hosts: () => [`127.0.0.1:${port}`, `localhost:${port}`],
  ready: async () => true,
  prepare: async () => {},
});

const rules = JSON.parse(await readFile(join(site, 'vercel.json'), 'utf8')).headers.map((rule) => ({
  pattern: new RegExp(`^${rule.source}$`),
  headers: rule.headers,
}));
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.mp4': 'video/mp4', '.txt': 'text/plain; charset=utf-8', '.xml': 'application/xml', '.gz': 'application/gzip', '.mesh': 'application/octet-stream' };

async function body(request) {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  return Buffer.concat(chunks);
}

/// What the made-up Paddle would send, delivered over HTTP like the real one.
const sent = new Map();
const refunds = new Map();
async function pretend(action, transaction) {
  let notice;
  if (action === 'pay') notice = paddle.pay(transaction);
  else if (action === 'decline') notice = paddle.decline(transaction);
  else if (action === 'refund') refunds.set(transaction, (notice = paddle.adjust(transaction, 'refund')).adjustment);
  else if (action === 'approve') notice = paddle.settle(refunds.get(transaction), 'approved');
  else if (action === 'reject') notice = paddle.settle(refunds.get(transaction), 'rejected');
  else if (action === 'chargeback') notice = paddle.adjust(transaction, 'chargeback', { status: 'approved' });
  else if (action === 'resend') notice = paddle.resend(sent.get(transaction));
  else return { status: 404, body: { error: 'not_found' } };
  if (action !== 'resend') sent.set(transaction, notice);
  const answer = await fetch(`http://127.0.0.1:${port}/api/sandbox/webhook`, { method: 'POST', headers: notice.headers, body: notice.body });
  return { status: answer.status, body: await answer.json() };
}

const server = createServer(async (request, response) => {
  try {
    const url = new URL(request.url, `http://${request.headers.host}`);
    const api = /^\/api\/(sandbox|live)\/([a-z]+)$/.exec(url.pathname);
    if (api) {
      const headers = new Headers();
      for (const [name, value] of Object.entries(request.headers)) if (typeof value === 'string') headers.set(name, value);
      headers.set('x-real-ip', request.socket.remoteAddress ?? '');
      const has = !['GET', 'HEAD'].includes(request.method);
      const answer = await services[api[1]].handle(api[2], new Request(url, { method: request.method, headers, ...(has ? { body: await body(request) } : {}) }));
      response.writeHead(answer.status, Object.fromEntries(answer.headers));
      return response.end(Buffer.from(await answer.arrayBuffer()));
    }
    if (url.pathname.startsWith('/__desk/')) return await deskPage(request, response, url.pathname.slice('/__desk/'.length), url.searchParams);
    const fake = /^\/__fake\/([a-z]+)$/.exec(url.pathname);
    if (fake && paddle && request.method === 'POST') {
      const result = await pretend(fake[1], url.searchParams.get('t'));
      response.writeHead(result.status, { 'Content-Type': 'application/json' });
      return response.end(JSON.stringify(result.body));
    }
    const path = normalize(decodeURIComponent(url.pathname));
    // Vercel serves neither the functions' sources nor the installed packages.
    const kept = path.startsWith('/api/') || path.includes('node_modules') || path.split('/').some((part) => part.startsWith('.'));
    let file = join(site, path);
    if ((await stat(file).catch(() => null))?.isDirectory()) file = join(file, 'index.html');
    const found = !kept && (await stat(file).catch(() => null))?.isFile();
    if (!found) file = join(site, '404.html');
    const headers = { 'Content-Type': types[extname(file)] ?? 'application/octet-stream' };
    for (const rule of rules) if (rule.pattern.test(url.pathname)) for (const header of rule.headers) headers[header.key] = header.value;
    response.writeHead(found ? 200 : 404, headers);
    createReadStream(file).pipe(response);
  } catch {
    response.writeHead(500).end();
  }
});

server.listen(port, '127.0.0.1', () => {
  const state = (environment) => {
    const { complete, sales, page } = services[environment].config;
    return `${environment}: ${complete ? 'keys complete' : 'keys missing'}, sales ${sales ? 'on' : 'off'}${page ? `, pay page ${page}` : ''}`;
  };
  console.log(`store on http://127.0.0.1:${port} (${made ? 'made-up Paddle' : 'real Paddle keys'})`);
  console.log(state('sandbox'));
  console.log(state('live'));
  console.log(`desk (sandbox): http://127.0.0.1:${port}/__desk/#${deskKey}`);
});
for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, async () => {
    server.close();
    await local.close().catch(() => {});
    process.exit(0);
  });
}
