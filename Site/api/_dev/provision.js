// Sets up a Paddle account for the store: one product, the three one-time
// prices, a client-side token and a notification destination. It finds what
// is already there before making anything, so it can be run again.
//
//   node --env-file=<store.env outside the repo> api/_dev/provision.js <store.env> sandbox [--tax internal]
//   node --env-file=<store.env outside the repo> api/_dev/provision.js <store.env> live --tax internal --create-live
//
// It needs that environment's API key in the file (and PADDLE_SANDBOX_ORIGIN
// for the sandbox) and writes the ids, the token and the destination's
// secret back into it. Only ids are printed.
//
// Live makes nothing unless --create-live is given. Its destination is the
// approved domain's webhook and is left switched off: it is switched on when
// the server is deployed. Nothing here touches checkout, tax, payout or
// business settings, and nothing is ever deleted.

import { chmod, readFile, writeFile } from 'node:fs/promises';

const [file, environment, ...flags] = process.argv.slice(2);
const live = environment === 'live';
const prefix = live ? 'PADDLE_LIVE_' : 'PADDLE_SANDBOX_';
const key = process.env[`${prefix}API_KEY`] ?? '';
const origin = live ? 'https://www.lilloop.app' : process.env.PADDLE_SANDBOX_ORIGIN ?? '';
const keyKind = live ? /^pdl_live_apikey_/ : /^pdl_sdbx_apikey_/;
if (!file || !['sandbox', 'live'].includes(environment) || !keyKind.test(key) || !/^https:\/\/[^/]+$/.test(origin)) {
  console.error('Usage: provision.js <env file> sandbox|live, with that environment’s API key (and PADDLE_SANDBOX_ORIGIN for the sandbox).');
  process.exit(2);
}
const tax = flags.includes('--tax') ? flags[flags.indexOf('--tax') + 1] : null;
const create = !live || flags.includes('--create-live');
const api = live ? 'https://api.paddle.com' : 'https://sandbox-api.paddle.com';

async function paddle(path, body, method = body ? 'POST' : 'GET') {
  if (method !== 'GET' && !create) throw new Error(`would ${method} ${path.split('?')[0]}; pass --create-live to make it`);
  const response = await fetch(`${api}${path}`, {
    method,
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', 'Paddle-Version': '1' },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const answer = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(`${method} ${path.split('?')[0]} → ${response.status} ${answer?.error?.code ?? ''} ${answer?.error?.detail ?? ''}`);
  return answer.data;
}

// The amounts on https://lilloop.app/pricing/ as of 2026-12-18, for testing.
const OFFERS = {
  SINGLE: { offer: 'single', name: '캐릭터 1개', amount: '1100' },
  FIVE: { offer: 'five', name: '원하는 캐릭터 5개', amount: '4900' },
  ALL: { offer: 'all', name: '전체 캐릭터', amount: '13000' },
};

const products = await paddle('/products?status=active&per_page=200');
const product =
  products.find((entry) => entry.custom_data?.product === 'lilloop') ??
  (await paddle('/products', { name: 'LIL LOOP 캐릭터', tax_category: 'standard', description: 'LIL LOOP 데스크톱 캐릭터', custom_data: { product: 'lilloop' } }));
console.log('product', product.id);

const prices = await paddle(`/prices?product_id=${product.id}&status=active&per_page=200`);
const found = {};
for (const [name, want] of Object.entries(OFFERS)) {
  const price =
    prices.find((entry) => entry.custom_data?.offer === want.offer && entry.unit_price.amount === want.amount && entry.unit_price.currency_code === 'KRW' && !entry.billing_cycle) ??
    (await paddle('/prices', {
      product_id: product.id,
      description: `LIL LOOP ${want.offer}`,
      name: want.name,
      unit_price: { amount: want.amount, currency_code: 'KRW' },
      quantity: { minimum: 1, maximum: 1 },
      custom_data: { offer: want.offer },
      ...(tax ? { tax_mode: tax } : {}),
    }));
  found[name] = price.id;
  console.log(`price ${want.offer}`, price.id, `${price.unit_price.amount} ${price.unit_price.currency_code}`, `tax_mode=${price.tax_mode}`);
}

const tokens = await paddle('/client-tokens?per_page=200');
const token =
  tokens.find((entry) => entry.name === 'LIL LOOP store' && entry.status === 'active') ??
  (await paddle('/client-tokens', { name: 'LIL LOOP store', description: 'Checkout page of the LIL LOOP store' }));
console.log('client token', token.id);

const destination = `${origin}/api/${environment}/webhook`;
const events = ['transaction.completed', 'adjustment.created', 'adjustment.updated'];
const settings = await paddle('/notification-settings?per_page=200');
let setting = settings.find((entry) => entry.description === 'LIL LOOP store');
if (!setting) {
  setting = await paddle('/notification-settings', {
    description: 'LIL LOOP store',
    type: 'url',
    destination,
    api_version: 1,
    include_sensitive_fields: false,
    subscribed_events: events,
    // Live takes real events only; the simulator is for the sandbox.
    traffic_source: live ? 'platform' : 'all',
  });
  // Nothing answers at the live address until the server is deployed.
  if (live) setting = await paddle(`/notification-settings/${setting.id}`, { active: false }, 'PATCH');
} else if (!live && (setting.destination !== destination || !setting.active)) {
  // The address of a tunnel changes; the destination and its secret stay.
  setting = await paddle(`/notification-settings/${setting.id}`, { destination, active: true, subscribed_events: events }, 'PATCH');
}
console.log('notification destination', setting.id, setting.active ? 'active' : 'inactive', '→', setting.destination);

const values = {
  [`${prefix}CLIENT_TOKEN`]: token.token,
  [`${prefix}WEBHOOK_SECRET`]: setting.endpoint_secret_key,
  [`${prefix}PRICE_SINGLE`]: found.SINGLE,
  [`${prefix}PRICE_FIVE`]: found.FIVE,
  [`${prefix}PRICE_ALL`]: found.ALL,
};
let text = await readFile(file, 'utf8');
for (const [name, value] of Object.entries(values)) {
  if (!value) throw new Error(`Paddle did not return ${name}`);
  const line = `${name}=${value}`;
  text = new RegExp(`^${name}=.*$`, 'm').test(text) ? text.replace(new RegExp(`^${name}=.*$`, 'm'), line) : `${text.replace(/\n*$/, '\n')}${line}\n`;
}
await writeFile(file, text);
await chmod(file, 0o600);
console.log('written to', file);
