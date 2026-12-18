// The four things the store's server does, for one environment:
//
//   config        what is on sale and whether the checkout is open
//   checkout      start an order for this install and say where to pay
//   entitlements  what this install may use, as the ledger has it
//   webhook       Paddle's signed word that something was paid or taken back
//
// A character is granted in one place only: the webhook, after its signature
// holds. Nothing a browser or the app says opens anything.

import { createHash } from 'node:crypto';
import { createLedger } from './ledger.js';
import { createPaddle } from './paddle.js';
import { PAID, OFFERS, StoreError, entitled, orderActors, ownerOf, priceLabel, readEvent, verifySignature } from './policy.js';
import { settings } from './settings.js';

const reply = (status, body) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex' },
  });

/// The body as bytes, and never more than the limit.
async function bounded(request, limit) {
  if (Number(request.headers.get('content-length') ?? 0) > limit) throw new StoreError('too_large', 413);
  const bytes = Buffer.from(await request.arrayBuffer());
  if (bytes.length > limit) throw new StoreError('too_large', 413);
  return bytes;
}

const PRICE_TTL = 10 * 60_000;
const REUSE = 30 * 60_000;
const PENDING = 24 * 3_600_000;

export function createService({ environment, db, env = process.env, fetcher = fetch, now = () => Date.now(), log = console }) {
  const config = settings(environment, env);
  const ledger = createLedger(db, environment);
  const paddle = createPaddle(config, fetcher);
  let priced = null;

  /// Paddle's prices, asked for at most every ten minutes. An older answer
  /// is better than none while Paddle cannot be reached.
  async function offers() {
    if (priced && now() - priced.at < PRICE_TTL) return priced.value;
    try {
      const found = await paddle.prices();
      const value = {};
      for (const offer of OFFERS) value[offer] = { ...found[offer], label: priceLabel(found[offer].amount, found[offer].currency) };
      priced = { at: now(), value };
    } catch (error) {
      if (!priced) throw error;
    }
    return priced.value;
  }

  async function configuration() {
    const closed = { environment, enabled: false, clientToken: '', offers: null, actors: PAID };
    if (!config.sales) return reply(200, closed);
    try {
      return reply(200, { environment, enabled: true, clientToken: config.clientToken, offers: await offers(), actors: PAID });
    } catch {
      return reply(200, closed);
    }
  }

  async function checkout(request) {
    const owner = ownerOf(request.headers.get('authorization'));
    if (!config.sales) throw new StoreError('sales_disabled', 503);
    let body;
    try {
      body = JSON.parse((await bounded(request, 2_000)).toString('utf8'));
    } catch (error) {
      throw error instanceof StoreError ? error : new StoreError('invalid_request');
    }
    if (!body || typeof body !== 'object' || !OFFERS.includes(body.offer)) throw new StoreError('invalid_request');
    const actors = orderActors(body.offer, body.actors);

    const orders = await ledger.ordersOf(owner);
    const have = new Set(entitled(orders));
    // Nobody pays twice for what they have. `all` is refused only when
    // there is nothing left in it to get.
    const refused = body.offer === 'all' ? actors.every((name) => have.has(name)) : actors.some((name) => have.has(name));
    if (refused) throw new StoreError('already_owned', 409);

    // Asking again for the same thing returns the checkout already open.
    const same = orders.find(
      (entry) =>
        entry.status === 'pending' &&
        entry.offer === body.offer &&
        entry.actors.join() === actors.join() &&
        entry.price === config.prices[body.offer] &&
        now() - Date.parse(entry.createdAt) < REUSE,
    );
    if (same) return reply(200, { transaction: same.id, url: `${config.page}?_ptxn=${same.id}` });

    const address = (request.headers.get('x-real-ip') ?? request.headers.get('x-forwarded-for')?.split(',')[0] ?? '').trim();
    const from = createHash('sha256').update(address || 'unknown').digest('hex').slice(0, 24);
    if (!(await ledger.allow(`owner:${owner}`, 12, now())) || !(await ledger.allow(`from:${from}`, 40, now()))) {
      throw new StoreError('too_many_requests', 429);
    }

    const price = config.prices[body.offer];
    const made = await paddle.createTransaction(price, { product: 'lilloop', offer: body.offer, actors: actors.join(','), install: owner });
    await ledger.record({ id: made.id, owner, offer: body.offer, actors, price });
    return reply(200, { transaction: made.id, url: made.url });
  }

  async function entitlements(request) {
    const owner = ownerOf(request.headers.get('authorization'));
    const orders = await ledger.ordersOf(owner);
    const recent = (entry) => now() - Date.parse(entry.createdAt) < PENDING;
    return reply(200, {
      environment,
      actors: entitled(orders),
      orders: orders
        .filter((entry) => entry.status !== 'pending' || recent(entry))
        .map((entry) => ({ id: entry.id, offer: entry.offer, actors: entry.actors, status: entry.status, paidAt: entry.paidAt })),
      pending: orders.filter((entry) => entry.status === 'pending' && recent(entry)).map((entry) => entry.id),
    });
  }

  async function webhook(request) {
    if (!config.webhookSecret) throw new StoreError('not_configured', 503);
    const raw = await bounded(request, 200_000);
    verifySignature(raw, request.headers.get('paddle-signature'), config.webhookSecret, now());
    // The simulator's made-up events are for the sandbox only.
    const event = readEvent(raw, { simulated: !config.live });
    const result = await ledger.apply(event);
    if (result.outcome === 'conflict') throw new StoreError('event_conflict', 409);
    if (result.outcome === 'mismatch') log.error(`store ${environment}: completed transaction does not match its order (${event.id})`);
    return reply(200, { ok: true, outcome: result.outcome });
  }

  const routes = {
    config: { GET: configuration },
    checkout: { POST: checkout },
    entitlements: { GET: entitlements },
    webhook: { POST: webhook },
  };

  async function handle(action, request) {
    const route = routes[action];
    if (!route) return reply(404, { error: 'not_found' });
    const run = route[request.method];
    if (!run) return reply(405, { error: 'method_not_allowed' });
    try {
      return await run(request);
    } catch (error) {
      if (error instanceof StoreError) return reply(error.status, { error: error.code });
      // A fault of ours. Paddle sends a notification again after a 5xx.
      log.error(`store ${environment} ${action}: ${error?.code ?? error?.name ?? 'error'}`);
      return reply(500, { error: 'server_error' });
    }
  }

  return { handle, config };
}
