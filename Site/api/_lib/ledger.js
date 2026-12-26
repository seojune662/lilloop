// The ledger: orders, adjustments and the notifications already acted on.
// It speaks plain SQL through `db.query(text, values)` and `db.transaction`,
// which a Postgres pool and the in-process test database both provide.

import { matches, standing } from './policy.js';

const iso = (value) => (value == null ? null : new Date(value).toISOString());

function order(row) {
  return {
    id: row.id,
    owner: row.owner,
    offer: row.offer,
    actors: typeof row.actors === 'string' ? JSON.parse(row.actors) : row.actors,
    price: row.price,
    createdAt: iso(row.created_at),
    paidAt: iso(row.paid_at),
    total: row.total == null ? null : Number(row.total),
    currency: row.currency ?? null,
  };
}

const adjustment = (row) => ({
  id: row.id,
  transaction: row.transaction,
  action: row.action,
  status: row.status,
  total: Number(row.total),
});

export function createLedger(db, environment) {
  /// Every order of an install, newest first, each with its standing.
  async function ordersOf(owner, run = db) {
    const orders = (
      await run.query(
        `select id, owner, offer, actors, price, created_at, paid_at, total::text as total, currency
           from lilloop_orders where environment = $1 and owner = $2 order by created_at desc, id limit 200`,
        [environment, owner],
      )
    ).rows.map(order);
    if (!orders.length) return [];
    const rows = (
      await run.query(
        `select id, transaction, action, status, total::text as total from lilloop_adjustments
          where environment = $1 and transaction = any($2::text[])`,
        [environment, orders.map((entry) => entry.id)],
      )
    ).rows.map(adjustment);
    return orders.map((entry) => ({
      ...entry,
      status: standing(entry, rows.filter((row) => row.transaction === entry.id)),
    }));
  }

  async function record(entry) {
    await db.query(
      `insert into lilloop_orders (environment, id, owner, offer, actors, price) values ($1, $2, $3, $4, $5::jsonb, $6)`,
      [environment, entry.id, entry.owner, entry.offer, JSON.stringify(entry.actors), entry.price],
    );
  }

  /// One more try against a limit for this hour. False once it is past.
  async function allow(subject, limit, now = Date.now()) {
    const hour = Math.floor(now / 3_600_000);
    const rows = (
      await db.query(
        `insert into lilloop_rate (bucket, count, expires_at) values ($1, 1, $2)
         on conflict (bucket) do update set count = lilloop_rate.count + 1 returning count`,
        [`${environment}:${subject}:${hour}`, new Date((hour + 2) * 3_600_000).toISOString()],
      )
    ).rows;
    await db.query(`delete from lilloop_rate where expires_at < $1`, [new Date(now).toISOString()]);
    return Number(rows[0].count) <= limit;
  }

  /// Take back one that `allow` counted, where only failures should count.
  async function forgive(subject, now = Date.now()) {
    const hour = Math.floor(now / 3_600_000);
    await db.query(`update lilloop_rate set count = count - 1 where bucket = $1 and count > 0`, [`${environment}:${subject}:${hour}`]);
  }

  /// Act on a verified notification exactly once. The receipt and what it
  /// changes are written together or not at all, so a failure leaves nothing
  /// behind and Paddle's retry starts clean.
  async function apply(event) {
    return db.transaction(async (run) => {
      const seen = (
        await run.query(
          `insert into lilloop_events (environment, id, type, digest, occurred_at, outcome)
           values ($1, $2, $3, $4, $5, 'received') on conflict (environment, id) do nothing returning id`,
          [environment, event.id, event.type, event.digest, event.occurred],
        )
      ).rows;
      if (!seen.length) {
        const before = (
          await run.query(`select digest, outcome from lilloop_events where environment = $1 and id = $2`, [environment, event.id])
        ).rows[0];
        // The same id with other contents is not a repeat. Refuse it.
        return before.digest === event.digest ? { outcome: 'duplicate', first: before.outcome } : { outcome: 'conflict' };
      }
      const outcome = await act(run, event.fact);
      await run.query(`update lilloop_events set outcome = $3 where environment = $1 and id = $2`, [environment, event.id, outcome]);
      return { outcome };
    });
  }

  async function act(run, fact) {
    if (!fact) return 'ignored';
    if (fact.kind === 'completed') {
      const row = (
        await run.query(
          `select id, owner, offer, actors, price, created_at, paid_at, total::text as total, currency
             from lilloop_orders where environment = $1 and id = $2 for update`,
          [environment, fact.transaction],
        )
      ).rows[0];
      // Another product of the same seller, or a transaction nobody here
      // created. Not ours to grant.
      if (!row) return 'foreign';
      if (!matches(order(row), fact)) return 'mismatch';
      // Paid is said once. A later notice about the same transaction changes nothing.
      await run.query(
        `update lilloop_orders set paid_at = $3, customer = $4, currency = $5, total = $6
          where environment = $1 and id = $2 and paid_at is null`,
        [environment, fact.transaction, fact.at, fact.customer, fact.currency, fact.total],
      );
      return row.paid_at ? 'already_paid' : 'paid';
    }
    if (fact.kind === 'adjusted') {
      const ours = (
        await run.query(`select 1 from lilloop_orders where environment = $1 and id = $2`, [environment, fact.transaction])
      ).rows.length;
      if (!ours) return 'foreign';
      // Keep whichever description is newer by Paddle's own clock, so an
      // approval that arrives before the request it approves still stands.
      const kept = (
        await run.query(
          `insert into lilloop_adjustments (environment, id, transaction, action, status, total, currency, updated_at)
           values ($1, $2, $3, $4, $5, $6, $7, $8)
           on conflict (environment, id) do update
             set action = excluded.action, status = excluded.status, total = excluded.total,
                 currency = excluded.currency, updated_at = excluded.updated_at
           where excluded.updated_at > lilloop_adjustments.updated_at
              or (excluded.updated_at = lilloop_adjustments.updated_at and lilloop_adjustments.status = 'pending_approval')
           returning id`,
          [environment, fact.id, fact.transaction, fact.action, fact.status, fact.total, fact.currency, fact.updated],
        )
      ).rows;
      return kept.length ? `adjusted:${fact.action}:${fact.status}` : 'stale';
    }
    return 'ignored';
  }

  return { ordersOf, record, allow, forgive, apply };
}
