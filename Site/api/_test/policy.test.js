import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import catalog from '../_lib/catalog.js';
import { PAID, StoreError, entitled, orderActors, ownerOf, priceLabel, readEvent, standing, verifySignature } from '../_lib/policy.js';
import { settings } from '../_lib/settings.js';

const secret = 'pdl_ntfset_01hv8wptq8987qeep44cyrewp9_7xkIXTMhNPKtEYnBMsOXSZIUyMqBAEZH';
const now = Date.parse('2026-12-19T03:00:00Z');
const sign = (body, key = secret, at = now) => {
  const stamp = Math.floor(at / 1000);
  return `ts=${stamp};h1=${createHmac('sha256', key).update(`${stamp}:${body}`).digest('hex')}`;
};
const refuses = (work, code) => assert.throws(work, (error) => error instanceof StoreError && error.code === code);

test('the catalog module and the catalog file say the same thing', async () => {
  const file = JSON.parse(await readFile(new URL('../_lib/catalog.json', import.meta.url), 'utf8'));
  assert.deepEqual(file, catalog);
  assert.equal(PAID.length, 22);
  assert.ok(!PAID.includes('tabby') && !PAID.includes('original'));
});

test('a signature holds only for the bytes that were signed, with the right secret, while fresh', () => {
  const body = '{"event_id":"evt_x"}';
  verifySignature(Buffer.from(body), sign(body), secret, now);
  verifySignature(Buffer.from(body), sign(body), secret, now + 20_000);
  refuses(() => verifySignature(Buffer.from(body + ' '), sign(body), secret, now), 'invalid_signature');
  refuses(() => verifySignature(Buffer.from(body), sign(body, 'pdl_ntfset_other'), secret, now), 'invalid_signature');
  refuses(() => verifySignature(Buffer.from(body), sign(body), secret, now + 31_000), 'invalid_signature');
  refuses(() => verifySignature(Buffer.from(body), sign(body), secret, now - 31_000), 'invalid_signature');
  refuses(() => verifySignature(Buffer.from(body), null, secret, now), 'invalid_signature');
  refuses(() => verifySignature(Buffer.from(body), 'h1=abc', secret, now), 'invalid_signature');
  refuses(() => verifySignature(Buffer.from(body), sign(body), '', now), 'invalid_signature');
  refuses(() => verifySignature(Buffer.from(body), `${sign(body)};ts=1`, secret, now), 'invalid_signature');
});

test('while a secret is being replaced, any one of the signatures is enough', () => {
  const body = '{}';
  const [stamp, good] = sign(body).split(';');
  const bad = `h1=${'0'.repeat(64)}`;
  verifySignature(Buffer.from(body), `${stamp};${bad};${good}`, secret, now);
  refuses(() => verifySignature(Buffer.from(body), `${stamp};${bad};${bad}`, secret, now), 'invalid_signature');
});

test('an order is one character, five different ones, or everything on sale', () => {
  assert.deepEqual(orderActors('single', ['fox']), ['fox']);
  assert.deepEqual(orderActors('five', ['owl', 'fox', 'robot', 'panda', 'corgi']), ['corgi', 'fox', 'panda', 'robot', 'owl']);
  assert.deepEqual(orderActors('all'), PAID);
  assert.deepEqual(orderActors('all', ['fox']), PAID);
  for (const [offer, actors] of [
    ['single', []],
    ['single', ['fox', 'owl']],
    ['single', ['tabby']],
    ['single', ['original']],
    ['single', ['dragon']],
    ['single', 'fox'],
    ['five', ['fox', 'owl', 'robot', 'panda']],
    ['five', ['fox', 'fox', 'robot', 'panda', 'corgi']],
    ['five', ['fox', 'owl', 'robot', 'panda', 'tabby']],
    ['bundle', ['fox']],
  ]) {
    refuses(() => orderActors(offer, actors), 'invalid_request');
  }
});

test('an install is known by the hash of a well-formed secret', () => {
  const key = 'A'.repeat(43);
  assert.match(ownerOf(`Bearer ${key}`), /^[a-f0-9]{64}$/);
  assert.notEqual(ownerOf(`Bearer ${key}`), ownerOf(`Bearer ${'B'.repeat(43)}`));
  for (const header of [null, '', key, `Bearer ${'A'.repeat(42)}`, `Bearer ${'A'.repeat(44)}`, `Bearer ${'A'.repeat(42)}+`, `bearer ${key}`]) {
    refuses(() => ownerOf(header), 'unauthorized');
  }
});

test('an order stands by all that is known about it', () => {
  const pending = { paidAt: null, total: null };
  const paid = { paidAt: '2026-12-19T03:00:00.000Z', total: 4900 };
  const entry = (action, status, total = 4900) => ({ action, status, total });
  assert.equal(standing(pending), 'pending');
  assert.equal(standing(pending, [entry('refund', 'approved')]), 'pending');
  assert.equal(standing(paid), 'paid');
  assert.equal(standing(paid, [entry('refund', 'pending_approval')]), 'paid');
  assert.equal(standing(paid, [entry('refund', 'rejected')]), 'paid');
  assert.equal(standing(paid, [entry('refund', 'approved')]), 'refunded');
  assert.equal(standing(paid, [entry('refund', 'approved', 1000)]), 'paid');
  assert.equal(standing(paid, [entry('refund', 'approved', 1000), entry('refund', 'approved', 3900)]), 'refunded');
  assert.equal(standing(paid, [entry('credit', 'approved')]), 'paid');
  assert.equal(standing(paid, [entry('chargeback_warning', 'approved')]), 'paid');
  assert.equal(standing(paid, [entry('chargeback', 'approved')]), 'disputed');
  assert.equal(standing(paid, [entry('chargeback', 'approved'), entry('chargeback_reverse', 'approved')]), 'paid');
  assert.equal(standing(paid, [entry('chargeback', 'reversed'), entry('chargeback_reverse', 'approved')]), 'paid');
  // Paid in full by a discount: there is nothing to refund, and it stays.
  assert.equal(standing({ ...paid, total: 0 }, [entry('refund', 'approved', 0)]), 'paid');
});

test('what an install may use is the union of its paid orders', () => {
  const orders = [
    { status: 'paid', actors: ['owl', 'fox'] },
    { status: 'refunded', actors: ['fox', 'robot'] },
    { status: 'pending', actors: ['panda'] },
    { status: 'disputed', actors: ['corgi'] },
  ];
  assert.deepEqual(entitled(orders), ['fox', 'owl']);
});

test('a notification is read into the facts the ledger keeps', () => {
  const txn = 'txn_01hv8wptq8987qeep44cyrewp9';
  const completed = {
    event_id: 'evt_01hv8x29kz0t586xy6zn1a62ny',
    event_type: 'transaction.completed',
    occurred_at: '2026-12-19T03:00:01.000Z',
    notification_id: 'ntf_01hv8x29v5wr2tx8n5a1b2c3d4',
    data: {
      id: txn,
      status: 'completed',
      customer_id: 'ctm_01hv6y1jedq4p1n0yqn5ba3ky4',
      currency_code: 'KRW',
      billed_at: '2026-12-19T03:00:00.000Z',
      items: [{ price: { id: 'pri_01gsz8x8sawmvhz1pv30nge1ke' }, quantity: 1 }],
      details: { totals: { grand_total: '1100' } },
    },
  };
  const read = readEvent(Buffer.from(JSON.stringify(completed)));
  assert.equal(read.fact.kind, 'completed');
  assert.equal(read.fact.transaction, txn);
  assert.equal(read.fact.total, 1100);
  assert.deepEqual(read.fact.prices, [{ id: 'pri_01gsz8x8sawmvhz1pv30nge1ke', quantity: 1 }]);
  // A resend differs in its notification id alone and is the same event.
  const resent = readEvent(Buffer.from(JSON.stringify({ ...completed, notification_id: 'ntf_01hv8x29v5wr2tx8n5a1b2c3d5' })));
  assert.equal(resent.digest, read.digest);
  const altered = readEvent(Buffer.from(JSON.stringify({ ...completed, data: { ...completed.data, currency_code: 'USD' } })));
  assert.notEqual(altered.digest, read.digest);
  // Events the store does not act on are read and left alone.
  assert.equal(readEvent(Buffer.from(JSON.stringify({ ...completed, event_type: 'subscription.created' }))).fact, null);
  // The simulator's ids pass only where they are let in.
  const simulated = { ...completed, event_id: 'ntfsimevt_01hv8x29kz0t586xy6zn1a62ny' };
  refuses(() => readEvent(Buffer.from(JSON.stringify(simulated))), 'invalid_event');
  assert.equal(readEvent(Buffer.from(JSON.stringify(simulated)), { simulated: true }).fact.kind, 'completed');
  refuses(() => readEvent(Buffer.from('not json')), 'invalid_event');
  refuses(() => readEvent(Buffer.from(JSON.stringify({ ...completed, data: { ...completed.data, status: 'paid' } }))), 'invalid_event');
});

test('prices are shown the Korean way, whatever the currency', () => {
  assert.equal(priceLabel('1100', 'KRW'), '₩1,100');
  assert.equal(priceLabel('13000', 'KRW'), '₩13,000');
  assert.equal(priceLabel('499', 'USD'), 'US$4.99');
});

test('settings take only keys of their own kind, and sales are off unless switched on', () => {
  const sandbox = {
    PADDLE_SANDBOX_API_KEY: 'pdl_sdbx_apikey_01hv8wptq8987qeep44cyrewp9_abcDEF',
    PADDLE_SANDBOX_CLIENT_TOKEN: 'test_0123456789abcdef0123456789a',
    PADDLE_SANDBOX_WEBHOOK_SECRET: secret,
    PADDLE_SANDBOX_PRICE_SINGLE: 'pri_01gsz8x8sawmvhz1pv30nge1ka',
    PADDLE_SANDBOX_PRICE_FIVE: 'pri_01gsz8x8sawmvhz1pv30nge1kb',
    PADDLE_SANDBOX_PRICE_ALL: 'pri_01gsz8x8sawmvhz1pv30nge1kc',
    PADDLE_SANDBOX_ORIGIN: 'https://preview.example.com',
  };
  const off = settings('sandbox', sandbox);
  assert.equal(off.complete, true);
  assert.equal(off.sales, false);
  assert.equal(off.page, 'https://preview.example.com/pay/sandbox/');
  assert.equal(off.api, 'https://sandbox-api.paddle.com');
  assert.equal(settings('sandbox', { ...sandbox, PADDLE_SANDBOX_SALES_ENABLED: 'true' }).sales, true);
  assert.equal(settings('sandbox', { ...sandbox, PADDLE_SANDBOX_SALES_ENABLED: 'TRUE' }).sales, false);

  // The same values under the live names are not live keys.
  const mislabelled = Object.fromEntries(Object.entries(sandbox).map(([name, value]) => [name.replace('SANDBOX', 'LIVE'), value]));
  const wrong = settings('live', { ...mislabelled, PADDLE_LIVE_SALES_ENABLED: 'true' });
  assert.equal(wrong.apiKey, '');
  assert.equal(wrong.clientToken, '');
  assert.equal(wrong.complete, false);
  assert.equal(wrong.sales, false);

  const live = settings('live', {
    ...mislabelled,
    PADDLE_LIVE_API_KEY: 'pdl_live_apikey_01hv8wptq8987qeep44cyrewp9_abcDEF',
    PADDLE_LIVE_CLIENT_TOKEN: 'live_0123456789abcdef0123456789a',
    PADDLE_LIVE_ORIGIN: 'https://evil.example.com',
  });
  assert.equal(live.complete, true);
  assert.equal(live.sales, false);
  // Live checkouts open on the approved domain and nowhere else.
  assert.equal(live.page, 'https://www.lilloop.app/pay/');
  assert.equal(live.api, 'https://api.paddle.com');
  // Live keys under the sandbox names are refused the same way.
  assert.equal(settings('sandbox', { ...sandbox, PADDLE_SANDBOX_API_KEY: 'pdl_live_apikey_01hv8wptq8987qeep44cyrewp9_abcDEF' }).complete, false);
  // Two offers on one price would make an order ambiguous.
  assert.equal(settings('sandbox', { ...sandbox, PADDLE_SANDBOX_PRICE_FIVE: sandbox.PADDLE_SANDBOX_PRICE_SINGLE }).complete, false);
  assert.equal(settings('sandbox', { ...sandbox, PADDLE_SANDBOX_ORIGIN: 'http://insecure.example.com' }).complete, false);
  assert.equal(settings('sandbox', {}).complete, false);
});
