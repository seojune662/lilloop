// The store end to end on this machine: the real service and ledger, the
// real Postgres driver against a real (in-process) Postgres, and a stand-in
// for Paddle that signs its notifications as Paddle does. What Paddle itself
// does with a card is not tested here; that is what the sandbox run is for.

import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { after, before, test } from 'node:test';
import { fakeEnv, fakePaddle, localDatabase, paddleId } from '../_dev/local.js';
import { PAID } from '../_lib/policy.js';
import { createService } from '../_lib/service.js';

let local;
before(async () => {
  local = await localDatabase();
});
after(async () => {
  await local.close();
});

const quiet = { error() {} };
const install = () => randomBytes(32).toString('base64url');

/// A store with its own sandbox credentials, so tests do not see each other.
function store({ env: extra = {}, db = local.db, now } = {}) {
  const env = { ...fakeEnv(), ...extra };
  const paddle = fakePaddle(env);
  const service = createService({ environment: 'sandbox', db, env, fetcher: paddle.fetcher, log: quiet, ...(now ? { now } : {}) });
  const call = async (action, { method = 'GET', key, body, headers = {} } = {}) => {
    const response = await service.handle(
      action,
      new Request(`https://store.test/api/sandbox/${action}`, {
        method,
        headers: { ...(key ? { Authorization: `Bearer ${key}` } : {}), ...headers },
        ...(body === undefined ? {} : { body: typeof body === 'string' ? body : JSON.stringify(body) }),
      }),
    );
    return { status: response.status, body: await response.json() };
  };
  return {
    env,
    paddle,
    call,
    checkout: (key, offer, actors) => call('checkout', { method: 'POST', key, body: { offer, actors } }),
    have: async (key) => (await call('entitlements', { key })).body,
    deliver: (sent) => call('webhook', { method: 'POST', body: sent.body, headers: sent.headers }),
  };
}

test('the checkout is shut until it is switched on, and then says what things cost', async () => {
  const shut = store({ env: { PADDLE_SANDBOX_SALES_ENABLED: 'false' } });
  const closed = await shut.call('config');
  assert.equal(closed.status, 200);
  assert.deepEqual(closed.body, { environment: 'sandbox', enabled: false, clientToken: '', offers: null, actors: PAID });
  assert.equal((await shut.checkout(install(), 'single', ['fox'])).body.error, 'sales_disabled');
  assert.equal(shut.paddle.calls.length, 0);

  const open = store();
  const config = (await open.call('config')).body;
  assert.equal(config.enabled, true);
  assert.equal(config.clientToken, open.env.PADDLE_SANDBOX_CLIENT_TOKEN);
  assert.deepEqual(config.offers.single, { amount: '1100', currency: 'KRW', label: '₩1,100' });
  assert.equal(config.offers.five.label, '₩4,900');
  assert.equal(config.offers.all.label, '₩13,000');
  // Asked of Paddle once, then remembered.
  await open.call('config');
  assert.equal(open.paddle.calls.filter((entry) => entry.path === '/prices').length, 1);
  // Never the keys.
  const text = JSON.stringify(config);
  assert.ok(!text.includes(open.env.PADDLE_SANDBOX_API_KEY) && !text.includes(open.env.PADDLE_SANDBOX_WEBHOOK_SECRET));
});

test('buying a character: checkout, then nothing until Paddle says it was paid', async () => {
  const shop = store();
  const key = install();
  const started = await shop.checkout(key, 'single', ['fox']);
  assert.equal(started.status, 200);
  assert.match(started.body.transaction, /^txn_/);
  assert.equal(started.body.url, `https://store.test/pay/sandbox/?_ptxn=${started.body.transaction}`);

  // The note for the dashboard says what and for which install, never the secret.
  const note = shop.paddle.transactions.get(started.body.transaction).custom_data;
  assert.equal(note.offer, 'single');
  assert.equal(note.actors, 'fox');
  assert.ok(!JSON.stringify(note).includes(key));

  let have = await shop.have(key);
  assert.deepEqual(have.actors, []);
  assert.deepEqual(have.pending, [started.body.transaction]);
  assert.equal(have.orders[0].status, 'pending');

  const paid = await shop.deliver(shop.paddle.pay(started.body.transaction));
  assert.deepEqual(paid, { status: 200, body: { ok: true, outcome: 'paid' } });
  have = await shop.have(key);
  assert.deepEqual(have.actors, ['fox']);
  assert.deepEqual(have.pending, []);
  assert.equal(have.orders[0].status, 'paid');

  // Another install has nothing, and cannot see this one's orders.
  const other = await shop.have(install());
  assert.deepEqual(other, { environment: 'sandbox', actors: [], orders: [], pending: [], characters: [] });
});

test('nothing is granted without Paddle\'s signature', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['owl'])).body;
  const real = shop.paddle.pay(transaction);

  const unsigned = await shop.call('webhook', { method: 'POST', body: real.body });
  assert.equal(unsigned.status, 401);
  const forged = shop.paddle.resend(real, { secret: 'pdl_ntfset_someone_elses_secret' });
  assert.equal((await shop.deliver(forged)).status, 401);
  const tampered = { body: real.body.replace('"quantity":1', '"quantity":1 '), headers: real.headers };
  assert.equal((await shop.deliver(tampered)).status, 401);
  const stale = shop.paddle.resend(real, { at: Date.now() - 120_000 });
  assert.equal((await shop.deliver(stale)).status, 401);
  // Telling the server the checkout succeeded is not a thing it listens to.
  const claimed = await shop.call('entitlements', { method: 'POST', key, body: { transaction, status: 'completed' } });
  assert.equal(claimed.status, 405);

  assert.deepEqual((await shop.have(key)).actors, []);
  assert.equal((await shop.deliver(real)).body.outcome, 'paid');
  assert.deepEqual((await shop.have(key)).actors, ['owl']);
});

test('the same notification twice changes nothing the second time', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['robot'])).body;
  const sent = shop.paddle.pay(transaction);
  assert.equal((await shop.deliver(sent)).body.outcome, 'paid');
  // Exactly the same request, then Paddle's own resend with a new notification id.
  assert.deepEqual((await shop.deliver(sent)).body, { ok: true, outcome: 'duplicate' });
  assert.deepEqual((await shop.deliver(shop.paddle.resend(sent))).body, { ok: true, outcome: 'duplicate' });
  // Both at once.
  const both = await Promise.all([shop.deliver(shop.paddle.resend(sent)), shop.deliver(shop.paddle.resend(sent))]);
  assert.deepEqual(both.map((answer) => answer.body.outcome), ['duplicate', 'duplicate']);
  const have = await shop.have(key);
  assert.deepEqual(have.actors, ['robot']);
  assert.equal(have.orders.length, 1);
  const rows = await local.db.query(`select count(*)::int as n from lilloop_events where id = $1`, [sent.eventId]);
  assert.equal(rows.rows[0].n, 1);

  // The same event id with different contents is refused, not taken as a repeat.
  const event = JSON.parse(sent.body);
  event.data.currency_code = 'USD';
  const altered = shop.paddle.notification(event.event_type, event.data, { eventId: event.event_id, occurredAt: event.occurred_at });
  assert.deepEqual(await shop.deliver(altered), { status: 409, body: { error: 'event_conflict' } });
});

test('a declined card leaves the order unpaid, and paying later still works', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['panda'])).body;
  assert.deepEqual((await shop.deliver(shop.paddle.decline(transaction))).body, { ok: true, outcome: 'ignored' });
  let have = await shop.have(key);
  assert.deepEqual(have.actors, []);
  assert.deepEqual(have.pending, [transaction]);
  // The buyer tries again with another card on the same checkout.
  assert.equal((await shop.deliver(shop.paddle.pay(transaction))).body.outcome, 'paid');
  have = await shop.have(key);
  assert.deepEqual(have.actors, ['panda']);
});

test('a refund takes the character back once Paddle approves it, and only then', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['corgi'])).body;
  await shop.deliver(shop.paddle.pay(transaction));

  const asked = shop.paddle.adjust(transaction, 'refund');
  assert.equal((await shop.deliver(asked)).body.outcome, 'adjusted:refund:pending_approval');
  assert.deepEqual((await shop.have(key)).actors, ['corgi']);

  const approved = shop.paddle.settle(asked.adjustment, 'approved');
  assert.equal((await shop.deliver(approved)).body.outcome, 'adjusted:refund:approved');
  const have = await shop.have(key);
  assert.deepEqual(have.actors, []);
  assert.equal(have.orders[0].status, 'refunded');
  // Refunded, it can be bought again.
  assert.equal((await shop.checkout(key, 'single', ['corgi'])).status, 200);
});

test('a refused refund changes nothing', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['rabbit'])).body;
  await shop.deliver(shop.paddle.pay(transaction));
  const asked = shop.paddle.adjust(transaction, 'refund');
  await shop.deliver(asked);
  assert.equal((await shop.deliver(shop.paddle.settle(asked.adjustment, 'rejected'))).body.outcome, 'adjusted:refund:rejected');
  assert.deepEqual((await shop.have(key)).actors, ['rabbit']);
});

test('notifications out of order end in the same place', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['ninja'])).body;
  const paid = shop.paddle.pay(transaction);
  const asked = shop.paddle.adjust(transaction, 'refund');
  const approved = shop.paddle.settle(asked.adjustment, 'approved');

  // The approval first, then the request it approves, then the payment.
  assert.equal((await shop.deliver(approved)).body.outcome, 'adjusted:refund:approved');
  assert.deepEqual((await shop.have(key)).actors, []);
  assert.equal((await shop.deliver(asked)).body.outcome, 'stale');
  assert.equal((await shop.deliver(paid)).body.outcome, 'paid');
  const have = await shop.have(key);
  assert.deepEqual(have.actors, []);
  assert.equal(have.orders[0].status, 'refunded');

  // And the usual order, for another install, gives the same standing.
  const usual = store();
  const other = install();
  const second = (await usual.checkout(other, 'single', ['ninja'])).body.transaction;
  await usual.deliver(usual.paddle.pay(second));
  const request = usual.paddle.adjust(second, 'refund');
  await usual.deliver(request);
  await usual.deliver(usual.paddle.settle(request.adjustment, 'approved'));
  assert.equal((await usual.have(other)).orders[0].status, 'refunded');
});

test('part of a bundle refunded leaves the bundle; all of it refunded takes it back', async () => {
  const shop = store();
  const key = install();
  const five = ['corgi', 'fox', 'panda', 'robot', 'owl'];
  const { transaction } = (await shop.checkout(key, 'five', five)).body;
  await shop.deliver(shop.paddle.pay(transaction));
  assert.deepEqual((await shop.have(key)).actors, five);

  await shop.deliver(shop.paddle.adjust(transaction, 'refund', { status: 'approved', total: '1000' }));
  assert.deepEqual((await shop.have(key)).actors, five);
  await shop.deliver(shop.paddle.adjust(transaction, 'refund', { status: 'approved', total: '3900' }));
  const have = await shop.have(key);
  assert.deepEqual(have.actors, []);
  assert.equal(have.orders[0].status, 'refunded');
});

test('a chargeback takes the order back, and its reversal returns it', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['knight'])).body;
  await shop.deliver(shop.paddle.pay(transaction));
  await shop.deliver(shop.paddle.adjust(transaction, 'chargeback_warning', { status: 'approved' }));
  assert.deepEqual((await shop.have(key)).actors, ['knight']);
  await shop.deliver(shop.paddle.adjust(transaction, 'chargeback', { status: 'approved' }));
  let have = await shop.have(key);
  assert.deepEqual(have.actors, []);
  assert.equal(have.orders[0].status, 'disputed');
  await shop.deliver(shop.paddle.adjust(transaction, 'chargeback_reverse', { status: 'approved' }));
  have = await shop.have(key);
  assert.deepEqual(have.actors, ['knight']);
});

test('what was bought twice survives the refund of one of the two', async () => {
  const shop = store();
  const key = install();
  const single = (await shop.checkout(key, 'single', ['fox'])).body.transaction;
  await shop.deliver(shop.paddle.pay(single));

  // Having the fox, a bundle with the fox in it is refused; everything is not.
  assert.deepEqual(await shop.checkout(key, 'single', ['fox']), { status: 409, body: { error: 'already_owned' } });
  assert.equal((await shop.checkout(key, 'five', ['fox', 'owl', 'robot', 'panda', 'corgi'])).body.error, 'already_owned');
  const all = (await shop.checkout(key, 'all')).body.transaction;
  await shop.deliver(shop.paddle.pay(all));
  assert.deepEqual((await shop.have(key)).actors, PAID);
  assert.equal((await shop.checkout(key, 'all')).body.error, 'already_owned');

  await shop.deliver(shop.paddle.adjust(single, 'refund', { status: 'approved' }));
  assert.deepEqual((await shop.have(key)).actors, PAID);
  await shop.deliver(shop.paddle.adjust(all, 'refund', { status: 'approved' }));
  assert.deepEqual((await shop.have(key)).actors, []);
});

test('other products of the same seller pass through untouched', async () => {
  const shop = store();
  const key = install();
  await shop.checkout(key, 'single', ['fox']);
  // A transaction this server never created, on a price it does not sell.
  const foreign = {
    id: paddleId('txn'),
    status: 'completed',
    customer_id: paddleId('ctm'),
    currency_code: 'KRW',
    billed_at: '2026-12-19T03:00:00Z',
    items: [{ price: { id: paddleId('pri') }, quantity: 1 }],
    details: { totals: { grand_total: '4900' } },
  };
  assert.deepEqual((await shop.deliver(shop.paddle.notification('transaction.completed', foreign))).body, { ok: true, outcome: 'foreign' });
  const refund = { id: paddleId('adj'), transaction_id: foreign.id, action: 'refund', status: 'approved', currency_code: 'KRW', totals: { total: '4900' }, updated_at: '2026-12-19T03:10:00Z' };
  assert.deepEqual((await shop.deliver(shop.paddle.notification('adjustment.created', refund))).body, { ok: true, outcome: 'foreign' });
  assert.deepEqual((await shop.deliver(shop.paddle.notification('subscription.created', { id: 'sub_x' }))).body, { ok: true, outcome: 'ignored' });
  assert.deepEqual((await shop.have(key)).actors, []);

  // Our own price on a transaction we did not create grants nobody anything:
  // who it is for is only ever what the server itself wrote down.
  const loose = { ...foreign, id: paddleId('txn'), items: [{ price: { id: shop.env.PADDLE_SANDBOX_PRICE_ALL }, quantity: 1 }], custom_data: { install: 'whoever' } };
  assert.equal((await shop.deliver(shop.paddle.notification('transaction.completed', loose))).body.outcome, 'foreign');
});

test('a completed transaction that is not what was ordered pays for nothing', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'all')).body;
  const sent = shop.paddle.pay(transaction);
  const event = JSON.parse(sent.body);
  // The order was for everything; what was paid was the single price.
  event.data.items[0].price.id = shop.env.PADDLE_SANDBOX_PRICE_SINGLE;
  const cheaper = shop.paddle.notification(event.event_type, event.data);
  assert.deepEqual((await shop.deliver(cheaper)).body, { ok: true, outcome: 'mismatch' });
  event.data.items[0].price.id = shop.env.PADDLE_SANDBOX_PRICE_ALL;
  event.data.items[0].quantity = 2;
  assert.equal((await shop.deliver(shop.paddle.notification(event.event_type, event.data))).body.outcome, 'mismatch');
  assert.deepEqual((await shop.have(key)).actors, []);
});

test('asking twice for the same thing opens one checkout, and there is a limit', async () => {
  const shop = store();
  const key = install();
  const first = await shop.checkout(key, 'single', ['mallard']);
  const again = await shop.checkout(key, 'single', ['mallard']);
  assert.deepEqual(again.body, first.body);
  assert.equal(shop.paddle.calls.filter((entry) => entry.path === '/transactions').length, 1);

  let last;
  for (const name of PAID.slice(0, 13)) last = await shop.checkout(key, 'single', [name]);
  assert.deepEqual(last, { status: 429, body: { error: 'too_many_requests' } });
});

test('bad requests are turned away before anything is asked of Paddle', async () => {
  const shop = store();
  const key = install();
  assert.equal((await shop.call('checkout', { method: 'POST', body: { offer: 'single', actors: ['fox'] } })).status, 401);
  assert.equal((await shop.call('entitlements')).status, 401);
  assert.equal((await shop.call('entitlements', { key: 'short' })).status, 401);
  for (const body of [{ offer: 'single', actors: ['tabby'] }, { offer: 'five', actors: ['fox'] }, { offer: 'free' }, [], 'not json', null]) {
    assert.deepEqual(await shop.call('checkout', { method: 'POST', key, body }), { status: 400, body: { error: 'invalid_request' } });
  }
  assert.equal((await shop.call('checkout', { method: 'POST', key, body: `{"offer":"single","actors":["fox"],"pad":"${'x'.repeat(3000)}"}` })).status, 413);
  assert.equal((await shop.call('checkout', { key })).status, 405);
  assert.equal((await shop.call('webhook')).status, 405);
  assert.equal((await shop.call('nothing')).status, 404);
  assert.equal(shop.paddle.calls.length, 0);
});

test('while Paddle cannot be reached no order is made, and the answer says so', async () => {
  const shop = store();
  const key = install();
  shop.paddle.outage(true);
  assert.deepEqual(await shop.checkout(key, 'single', ['fox']), { status: 503, body: { error: 'provider_unavailable' } });
  assert.deepEqual((await shop.have(key)).orders, []);
  assert.equal((await shop.call('config')).body.enabled, false);
  shop.paddle.outage(false);
  assert.equal((await shop.checkout(key, 'single', ['fox'])).status, 200);
});

test('with sales switched off, what was bought stays and refunds still arrive', async () => {
  const key = install();
  const open = store();
  const { transaction } = (await open.checkout(key, 'single', ['puffin'])).body;
  await open.deliver(open.paddle.pay(transaction));

  // The same account and ledger, with the switch off.
  const closed = createService({
    environment: 'sandbox',
    db: local.db,
    env: { ...open.env, PADDLE_SANDBOX_SALES_ENABLED: 'false' },
    fetcher: open.paddle.fetcher,
    log: quiet,
  });
  const ask = async (action, init) => {
    const response = await closed.handle(action, new Request(`https://store.test/api/sandbox/${action}`, init));
    return { status: response.status, body: await response.json() };
  };
  const auth = { Authorization: `Bearer ${key}` };
  assert.equal((await ask('config')).body.enabled, false);
  assert.equal((await ask('checkout', { method: 'POST', headers: auth, body: '{"offer":"single","actors":["fox"]}' })).body.error, 'sales_disabled');
  assert.deepEqual((await ask('entitlements', { headers: auth })).body.actors, ['puffin']);
  const refund = open.paddle.adjust(transaction, 'refund', { status: 'approved' });
  assert.equal((await ask('webhook', { method: 'POST', headers: refund.headers, body: refund.body })).status, 200);
  assert.deepEqual((await ask('entitlements', { headers: auth })).body.actors, []);
});

test('sandbox and live never meet, even in one database', async () => {
  const key = install();
  const sandbox = store();
  const { transaction } = (await sandbox.checkout(key, 'all')).body;
  const paid = sandbox.paddle.pay(transaction);
  await sandbox.deliver(paid);
  assert.deepEqual((await sandbox.have(key)).actors, PAID);

  const liveEnv = {
    PADDLE_LIVE_API_KEY: 'pdl_live_apikey_01hv8wptq8987qeep44cyrewp9_abcDEF',
    PADDLE_LIVE_CLIENT_TOKEN: 'live_0123456789abcdef0123456789a',
    PADDLE_LIVE_WEBHOOK_SECRET: 'pdl_ntfset_01hv8wptq8987qeep44cyrewp9_liveSecretValue',
    PADDLE_LIVE_PRICE_SINGLE: paddleId('pri'),
    PADDLE_LIVE_PRICE_FIVE: paddleId('pri'),
    PADDLE_LIVE_PRICE_ALL: paddleId('pri'),
    // The sandbox's values are present too, as they would be if someone set both.
    ...sandbox.env,
  };
  const reached = [];
  const live = createService({
    environment: 'live',
    db: local.db,
    env: liveEnv,
    fetcher: async (url) => {
      reached.push(String(url));
      return new Response('{}', { status: 500 });
    },
    log: quiet,
  });
  const ask = async (action, init) => {
    const response = await live.handle(action, new Request(`https://www.lilloop.app/api/live/${action}`, init));
    return { status: response.status, body: await response.json() };
  };
  const auth = { Authorization: `Bearer ${key}` };
  // Live sales are off unless switched on, whatever the sandbox switch says.
  assert.equal((await ask('config')).body.enabled, false);
  assert.equal((await ask('checkout', { method: 'POST', headers: auth, body: '{"offer":"all"}' })).body.error, 'sales_disabled');
  assert.deepEqual(reached, []);
  // What the sandbox sold is not owned in live.
  assert.deepEqual((await ask('entitlements', { headers: auth })).body, { environment: 'live', actors: [], orders: [], pending: [], characters: [] });
  // A sandbox notification does not pass the live signature check.
  assert.equal((await ask('webhook', { method: 'POST', headers: paid.headers, body: paid.body })).status, 401);
  // The simulator's events are refused in live even when signed with the live secret.
  const simulated = sandbox.paddle.notification('transaction.completed', JSON.parse(paid.body).data, {
    secret: liveEnv.PADDLE_LIVE_WEBHOOK_SECRET,
    eventId: paddleId('ntfsimevt'),
  });
  assert.deepEqual(await ask('webhook', { method: 'POST', headers: simulated.headers, body: simulated.body }), { status: 400, body: { error: 'invalid_event' } });

  // Switched on, live talks to the live API and opens on the approved domain only.
  const on = createService({
    environment: 'live',
    db: local.db,
    env: { ...liveEnv, PADDLE_LIVE_SALES_ENABLED: 'true', PADDLE_LIVE_ORIGIN: 'https://elsewhere.example.com' },
    fetcher: async (url, init) => {
      reached.push(String(url));
      const body = JSON.parse(init.body);
      const id = paddleId('txn');
      return new Response(
        JSON.stringify({ data: { id, status: 'draft', items: [{ price: { id: body.items[0].price_id }, quantity: 1 }], checkout: { url: `${body.checkout.url}?_ptxn=${id}` } } }),
        { status: 201 },
      );
    },
    log: quiet,
  });
  const response = await on.handle('checkout', new Request('https://www.lilloop.app/api/live/checkout', { method: 'POST', headers: auth, body: '{"offer":"all"}' }));
  const made = await response.json();
  assert.deepEqual(reached, ['https://api.paddle.com/transactions']);
  assert.ok(made.url.startsWith('https://www.lilloop.app/pay/?_ptxn=txn_'));
  // And the live order is not a sandbox one.
  assert.ok(!(await sandbox.have(key)).orders.some((entry) => entry.id === made.transaction));
});

test('a failure while writing leaves nothing half done, and the retry succeeds', async () => {
  const shop = store();
  const key = install();
  const { transaction } = (await shop.checkout(key, 'single', ['chick'])).body;
  const sent = shop.paddle.pay(transaction);

  // The same database, failing at the moment the order would be marked paid.
  let broken = true;
  const flaky = {
    query: (text, values) => local.db.query(text, values),
    transaction: (work) =>
      local.db.transaction((run) =>
        work({
          query(text, values) {
            if (broken && /update lilloop_orders/.test(text)) throw new Error('connection lost');
            return run.query(text, values);
          },
        }),
      ),
  };
  const service = createService({ environment: 'sandbox', db: flaky, env: shop.env, fetcher: shop.paddle.fetcher, log: quiet });
  const post = async () => {
    const response = await service.handle('webhook', new Request('https://store.test/api/sandbox/webhook', { method: 'POST', headers: sent.headers, body: sent.body }));
    return { status: response.status, body: await response.json() };
  };
  // Paddle sends again after a 5xx.
  assert.deepEqual(await post(), { status: 500, body: { error: 'server_error' } });
  assert.deepEqual((await shop.have(key)).actors, []);
  const receipts = await local.db.query(`select count(*)::int as n from lilloop_events where id = $1`, [sent.eventId]);
  assert.equal(receipts.rows[0].n, 0);
  broken = false;
  assert.deepEqual(await post(), { status: 200, body: { ok: true, outcome: 'paid' } });
  assert.deepEqual((await shop.have(key)).actors, ['chick']);
});
