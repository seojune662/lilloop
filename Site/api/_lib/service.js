// The things the store's server does, for one environment:
//
//   config        what is on sale and whether the checkout is open
//   checkout      start an order for this install and say where to pay
//   entitlements  what this install may use, as the ledger has it
//   webhook       Paddle's signed word that something was paid or taken back
//   redeem        a code the owner gave someone, used on this install
//   file          a part of a character that came with a code
//
// A character on sale is granted in one place only: the webhook, after its
// signature holds. Nothing a browser or the app says opens one. A character
// made for someone is not on sale, and is granted by its code alone.

import { createHash } from 'node:crypto';
import { codeOf, createGifts } from './gifts.js';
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
/// Codes tried in vain within an hour, by one install and from one address.
/// A code that works is not counted.
const TRIES = { owner: 10, from: 30 };
/// How long the CDN may answer for a file without asking the database. It is
/// also how long a file lives on after the owner removes it.
const FILE_TTL = 86_400;

export function createService({ environment, db, env = process.env, fetcher = fetch, now = () => Date.now(), log = console }) {
  const config = settings(environment, env);
  const ledger = createLedger(db, environment);
  const gifts = createGifts(db, environment);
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

  /// The internet address a request came from, as a hash.
  function sender(request) {
    const address = (request.headers.get('x-real-ip') ?? request.headers.get('x-forwarded-for')?.split(',')[0] ?? '').trim();
    return createHash('sha256').update(address || 'unknown').digest('hex').slice(0, 24);
  }

  async function posted(request) {
    let body;
    try {
      body = JSON.parse((await bounded(request, 2_000)).toString('utf8'));
    } catch (error) {
      throw error instanceof StoreError ? error : new StoreError('invalid_request');
    }
    if (!body || typeof body !== 'object') throw new StoreError('invalid_request');
    return body;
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
    const body = await posted(request);
    if (!OFFERS.includes(body.offer)) throw new StoreError('invalid_request');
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

    if (!(await ledger.allow(`owner:${owner}`, 12, now())) || !(await ledger.allow(`from:${sender(request)}`, 40, now()))) {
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
    // What was paid for is told even when this part fails. The app takes a
    // missing list to mean nothing was said, not that nothing is held.
    const characters = await gifts.heldBy(owner).catch((error) => {
      log.error(`store ${environment} characters: ${error?.code ?? error?.name ?? 'error'}`);
      return undefined;
    });
    return reply(200, {
      environment,
      actors: entitled(orders),
      orders: orders
        .filter((entry) => entry.status !== 'pending' || recent(entry))
        .map((entry) => ({ id: entry.id, offer: entry.offer, actors: entry.actors, status: entry.status, paidAt: entry.paidAt })),
      pending: orders.filter((entry) => entry.status === 'pending' && recent(entry)).map((entry) => entry.id),
      characters,
    });
  }

  async function redeem(request) {
    const owner = ownerOf(request.headers.get('authorization'));
    const { code: typed } = await posted(request);
    if (typeof typed !== 'string') throw new StoreError('invalid_request');
    // Counted before the code is looked at, and given back if it was good:
    // however many are tried at once, only so many are answered.
    const subjects = [[`code-owner:${owner}`, TRIES.owner], [`code-from:${sender(request)}`, TRIES.from]];
    for (const [subject, limit] of subjects) {
      if (!(await ledger.allow(subject, limit, now()))) throw new StoreError('too_many_requests', 429);
    }
    const code = codeOf(typed);
    if (!code) throw new StoreError('code_unknown', 404);
    const character = await gifts.redeem(owner, code);
    for (const [subject] of subjects) await ledger.forgive(subject, now());
    return reply(200, { environment, character });
  }

  async function file(request) {
    // One spelling of each address, and no key with it, so that the CDN
    // answers all but the first request for a part.
    const match = /^\?h=([a-f0-9]{64})&p=(0|[1-9]\d{0,2})$/.exec(new URL(request.url).search);
    if (!match || request.headers.has('authorization')) throw new StoreError('invalid_request');
    const bytes = await gifts.part(match[1], Number(match[2]));
    if (!bytes) throw new StoreError('not_found', 404);
    return new Response(bytes, {
      status: 200,
      headers: {
        'Content-Type': 'application/octet-stream',
        'Cache-Control': `public, max-age=0, s-maxage=${FILE_TTL}`,
        'X-Robots-Tag': 'noindex',
      },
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
    redeem: { POST: redeem },
    file: { GET: file },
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
