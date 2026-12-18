// A whole store on this machine, for tests and for trying the flow by hand:
// a real Postgres (in process, reached over a socket by the same driver the
// deployed functions use) and, when asked, a stand-in for Paddle's API that
// signs its notifications the way Paddle does.

import { createHmac, randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { PGLiteSocketServer } from '@electric-sql/pglite-socket';
import { openDatabase } from '../_lib/database.js';

export async function localDatabase(dataDir) {
  const engine = await PGlite.create(dataDir);
  const server = new PGLiteSocketServer({ db: engine, port: 0, host: '127.0.0.1' });
  await server.start();
  const port = server.server?.address?.()?.port ?? server.port;
  const db = openDatabase(`postgres://postgres@127.0.0.1:${port}/postgres?sslmode=disable`);
  await db.query(await readFile(new URL('../_lib/schema.sql', import.meta.url), 'utf8'));
  return {
    db,
    async close() {
      await db.close();
      await server.stop();
      await engine.close();
    },
  };
}

const base32 = () => {
  const letters = '0123456789abcdefghjkmnpqrstvwxyz';
  return Array.from(randomBytes(26), (byte) => letters[byte % 32]).join('');
};
export const paddleId = (prefix) => `${prefix}_${base32()}`;

/// Settings for a sandbox that is entirely made up.
export function fakeEnv(origin = 'https://store.test') {
  return {
    PADDLE_SANDBOX_API_KEY: `pdl_sdbx_apikey_${base32()}_local`,
    PADDLE_SANDBOX_CLIENT_TOKEN: `test_${randomBytes(14).toString('hex')}`,
    PADDLE_SANDBOX_WEBHOOK_SECRET: `pdl_ntfset_${base32()}_${randomBytes(18).toString('base64url')}`,
    PADDLE_SANDBOX_PRICE_SINGLE: paddleId('pri'),
    PADDLE_SANDBOX_PRICE_FIVE: paddleId('pri'),
    PADDLE_SANDBOX_PRICE_ALL: paddleId('pri'),
    PADDLE_SANDBOX_ORIGIN: origin,
    PADDLE_SANDBOX_SALES_ENABLED: 'true',
  };
}

/// Paddle's API as far as the store uses it, and the notifications it would
/// send. Transactions live in memory; `pay`, `refund` and the rest return the
/// signed request Paddle would make, for the caller to deliver or to hold
/// back, repeat or reorder.
export function fakePaddle(env, { amounts = { SINGLE: '1100', FIVE: '4900', ALL: '13000' }, currency = 'KRW' } = {}) {
  const prices = Object.fromEntries(
    Object.entries(amounts).map(([name, amount]) => [env[`PADDLE_SANDBOX_PRICE_${name}`], { amount, currency }]),
  );
  const transactions = new Map();
  const adjustments = new Map();
  const calls = [];
  let down = false;
  let clock = Date.parse('2026-12-19T03:00:00Z');
  const tick = () => new Date((clock += 1000)).toISOString();

  const price = (id) => ({
    id,
    status: 'active',
    billing_cycle: null,
    trial_period: null,
    tax_mode: 'internal',
    unit_price: { amount: prices[id].amount, currency_code: prices[id].currency },
  });

  async function fetcher(url, init = {}) {
    const { pathname, searchParams } = new URL(url);
    calls.push({ method: init.method ?? 'GET', path: pathname });
    const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
    if (down) return json(503, { error: { code: 'service_unavailable' } });
    if (init.headers?.Authorization !== `Bearer ${env.PADDLE_SANDBOX_API_KEY}`) return json(403, { error: { code: 'forbidden' } });
    if (pathname === '/prices' && (init.method ?? 'GET') === 'GET') {
      return json(200, { data: searchParams.get('id').split(',').filter((id) => prices[id]).map(price) });
    }
    if (pathname === '/transactions' && init.method === 'POST') {
      const body = JSON.parse(init.body);
      const item = body.items[0];
      if (!prices[item.price_id]) return json(400, { error: { code: 'invalid_field' } });
      const id = paddleId('txn');
      const transaction = {
        id,
        status: 'draft',
        customer_id: null,
        currency_code: prices[item.price_id].currency,
        collection_mode: body.collection_mode,
        custom_data: body.custom_data ?? null,
        items: [{ price: price(item.price_id), quantity: item.quantity }],
        details: { totals: { grand_total: prices[item.price_id].amount, total: prices[item.price_id].amount, currency_code: prices[item.price_id].currency } },
        payments: [],
        checkout: { url: `${body.checkout.url}?_ptxn=${id}` },
        billed_at: null,
        created_at: tick(),
      };
      transactions.set(id, transaction);
      return json(201, { data: transaction });
    }
    return json(404, { error: { code: 'not_found' } });
  }

  function notification(type, data, { secret = env.PADDLE_SANDBOX_WEBHOOK_SECRET, at = Date.now(), eventId = paddleId('evt'), occurredAt = tick() } = {}) {
    const body = JSON.stringify({ event_id: eventId, event_type: type, occurred_at: occurredAt, notification_id: paddleId('ntf'), data });
    const stamp = Math.floor(at / 1000);
    const signature = createHmac('sha256', secret).update(`${stamp}:${body}`).digest('hex');
    return { body, headers: { 'Content-Type': 'application/json', 'Paddle-Signature': `ts=${stamp};h1=${signature}` }, eventId, occurredAt };
  }
  /// The same event sent again: a new notification id, a new signature.
  function resend(sent, options = {}) {
    const event = JSON.parse(sent.body);
    return notification(event.event_type, event.data, { ...options, eventId: event.event_id, occurredAt: event.occurred_at });
  }

  function pay(id, options) {
    const transaction = transactions.get(id);
    Object.assign(transaction, { status: 'completed', customer_id: transaction.customer_id ?? paddleId('ctm'), billed_at: tick() });
    transaction.payments = [{ status: 'captured', amount: transaction.details.totals.grand_total }];
    return notification('transaction.completed', structuredClone(transaction), options);
  }
  /// A card that is declined leaves the transaction as it was. Paddle says so
  /// in an event the store does not ask for; it is here to show it is ignored.
  function decline(id, options) {
    const transaction = transactions.get(id);
    transaction.payments = [{ status: 'error', error_code: 'declined', amount: transaction.details.totals.grand_total }];
    return notification('transaction.payment_failed', structuredClone(transaction), options);
  }
  function adjust(id, action, { status = 'pending_approval', total, event = 'adjustment.created', ...options } = {}) {
    const transaction = transactions.get(id);
    const now = tick();
    const adjustment = {
      id: paddleId('adj'),
      action,
      type: total == null ? 'full' : 'partial',
      transaction_id: id,
      subscription_id: null,
      customer_id: transaction.customer_id,
      reason: 'requested',
      currency_code: transaction.currency_code,
      status,
      totals: { total: total ?? transaction.details.totals.grand_total, currency_code: transaction.currency_code },
      created_at: now,
      updated_at: now,
    };
    adjustments.set(adjustment.id, adjustment);
    return { adjustment: adjustment.id, ...notification(event, structuredClone(adjustment), options) };
  }
  function settle(adjustmentId, status, options) {
    const adjustment = adjustments.get(adjustmentId);
    Object.assign(adjustment, { status, updated_at: tick() });
    return notification('adjustment.updated', structuredClone(adjustment), options);
  }

  return {
    fetcher, calls, transactions, notification, resend, pay, decline, adjust, settle,
    outage(on) { down = on; },
  };
}
