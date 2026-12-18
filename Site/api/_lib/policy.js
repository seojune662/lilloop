// The rules of the store, with no network and no database in them: what may
// be ordered, what a Paddle notification says, and what an order is worth
// once every fact about it is known. Everything here is pure so that it can
// be tested as it is.

import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import catalog from './catalog.js';

export class StoreError extends Error {
  constructor(code, status = 400) {
    super(code);
    this.code = code;
    this.status = status;
  }
}

export const PAID = Object.freeze([...catalog.paid]);
export const OFFERS = Object.freeze(['single', 'five', 'all']);
const SELLABLE = new Set(PAID);

/// The characters an order is for, in the store's order. `all` is every
/// character on sale at the moment of the order, written out, so that what
/// was bought does not change when the catalog does.
export function orderActors(offer, actors) {
  if (offer === 'all') return [...PAID];
  const count = offer === 'single' ? 1 : offer === 'five' ? 5 : 0;
  if (!count || !Array.isArray(actors) || actors.length !== count) throw new StoreError('invalid_request');
  if (!actors.every((name) => typeof name === 'string' && SELLABLE.has(name))) throw new StoreError('invalid_request');
  if (new Set(actors).size !== actors.length) throw new StoreError('invalid_request');
  return PAID.filter((name) => actors.includes(name));
}

/// The app proves which install it is with a secret only it holds: 32 random
/// bytes as base64url. The server keeps and compares the hash alone.
export function ownerOf(authorization) {
  const match = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(authorization ?? '');
  if (!match) throw new StoreError('unauthorized', 401);
  return createHash('sha256').update(match[1]).digest('hex');
}

const ID = {
  txn: /^txn_[a-z0-9]{26}$/,
  adj: /^adj_[a-z0-9]{26}$/,
  ctm: /^ctm_[a-z0-9]{26}$/,
  pri: /^pri_[a-z0-9]{26}$/,
};
export const isId = (kind, value) => typeof value === 'string' && ID[kind].test(value);

function object(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new StoreError('invalid_event', 400);
  return value;
}

function instant(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T/.test(value) || !Number.isFinite(Date.parse(value))) {
    throw new StoreError('invalid_event', 400);
  }
  return new Date(value).toISOString();
}

function amount(value) {
  if (typeof value !== 'string' || !/^\d{1,15}$/.test(value)) throw new StoreError('invalid_event', 400);
  return Number(value);
}

/// Paddle signs "ts:body" with the destination's secret. The body is the
/// bytes as they arrived; nothing is parsed before this passes. A header may
/// carry more than one h1 while a secret is being replaced.
export function verifySignature(raw, header, secret, now = Date.now(), toleranceSeconds = 30) {
  if (!secret || typeof header !== 'string' || header.length > 1024) throw new StoreError('invalid_signature', 401);
  const parts = header.split(';').map((part) => part.trim());
  const stamps = parts.filter((part) => part.startsWith('ts='));
  const hashes = parts.filter((part) => part.startsWith('h1=')).map((part) => part.slice(3));
  if (stamps.length !== 1 || !/^ts=\d{10,11}$/.test(stamps[0])) throw new StoreError('invalid_signature', 401);
  if (hashes.length < 1 || hashes.length > 8 || hashes.some((hash) => !/^[a-f0-9]{64}$/.test(hash))) {
    throw new StoreError('invalid_signature', 401);
  }
  const stamp = stamps[0].slice(3);
  if (Math.abs(now - Number(stamp) * 1000) > toleranceSeconds * 1000) throw new StoreError('invalid_signature', 401);
  const expected = createHmac('sha256', secret).update(`${stamp}:`).update(raw).digest();
  let valid = false;
  for (const hash of hashes) valid = timingSafeEqual(expected, Buffer.from(hash, 'hex')) || valid;
  if (!valid) throw new StoreError('invalid_signature', 401);
}

function canonical(value) {
  if (value === null) return 'null';
  if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
  if (typeof value === 'object') {
    return `{${Object.keys(value).sort().map((key) => `${JSON.stringify(key)}:${canonical(value[key])}`).join(',')}}`;
  }
  if (typeof value === 'string' || typeof value === 'boolean' || (typeof value === 'number' && Number.isFinite(value))) {
    return JSON.stringify(value);
  }
  throw new StoreError('invalid_event', 400);
}

/// What a notification says, reduced to the facts the store keeps. A resend
/// of the same event has a new notification id and the same digest.
export function readEvent(raw, { simulated = false } = {}) {
  let event;
  try {
    event = object(JSON.parse(Buffer.from(raw).toString('utf8')));
  } catch {
    throw new StoreError('invalid_event', 400);
  }
  const id = event.event_id;
  const pattern = simulated ? /^(?:evt|ntfsimevt)_[a-z0-9]{26}$/ : /^evt_[a-z0-9]{26}$/;
  if (typeof id !== 'string' || !pattern.test(id) || typeof event.event_type !== 'string') throw new StoreError('invalid_event', 400);
  const occurred = instant(event.occurred_at);
  const digest = createHash('sha256')
    .update(canonical({ event_id: id, event_type: event.event_type, occurred_at: event.occurred_at, data: event.data ?? null }))
    .digest('hex');
  const base = { id, type: event.event_type, occurred, digest };
  if (event.event_type === 'transaction.completed') return { ...base, fact: completed(object(event.data), occurred) };
  if (event.event_type === 'adjustment.created' || event.event_type === 'adjustment.updated') {
    return { ...base, fact: adjusted(object(event.data)) };
  }
  return { ...base, fact: null };
}

function completed(data, occurred) {
  if (!isId('txn', data.id) || data.status !== 'completed') throw new StoreError('invalid_event', 400);
  const items = Array.isArray(data.items) ? data.items : [];
  const prices = items.map((item) => ({ id: object(object(item).price).id, quantity: item.quantity }));
  const totals = object(object(data.details).totals);
  return {
    kind: 'completed',
    transaction: data.id,
    prices,
    customer: isId('ctm', data.customer_id) ? data.customer_id : null,
    currency: typeof data.currency_code === 'string' ? data.currency_code.slice(0, 3) : null,
    total: amount(totals.grand_total),
    at: data.billed_at ? instant(data.billed_at) : occurred,
  };
}

const ACTIONS = ['credit', 'credit_reverse', 'refund', 'chargeback', 'chargeback_reverse', 'chargeback_warning', 'chargeback_warning_reverse'];
const STATUSES = ['pending_approval', 'approved', 'rejected', 'reversed'];

function adjusted(data) {
  if (!isId('adj', data.id) || !isId('txn', data.transaction_id)) throw new StoreError('invalid_event', 400);
  if (!ACTIONS.includes(data.action) || !STATUSES.includes(data.status)) throw new StoreError('invalid_event', 400);
  const totals = object(data.totals);
  return {
    kind: 'adjusted',
    id: data.id,
    transaction: data.transaction_id,
    action: data.action,
    status: data.status,
    total: amount(totals.total),
    currency: typeof data.currency_code === 'string' ? data.currency_code.slice(0, 3) : null,
    updated: instant(data.updated_at ?? data.created_at),
  };
}

/// Whether a completed transaction is the one the server asked for: one item,
/// the order's own price, once. The amount is not compared, because Paddle
/// charges in the buyer's currency and a discount may apply; that it was paid
/// is what `completed` means.
export function matches(order, fact) {
  return fact.prices.length === 1 && fact.prices[0].id === order.price && fact.prices[0].quantity === 1;
}

/// An order's standing, from every fact about it at once, so that the order
/// in which the facts arrived cannot matter.
///   pending   created, not paid
///   paid      paid, and not taken back
///   refunded  approved refunds add up to all that was paid
///   disputed  a chargeback stands against it
export function standing(order, adjustments = []) {
  if (!order.paidAt) return 'pending';
  const approved = adjustments.filter((entry) => entry.status === 'approved');
  const open =
    approved.filter((entry) => entry.action === 'chargeback').length -
    approved.filter((entry) => entry.action === 'chargeback_reverse').length;
  if (open > 0) return 'disputed';
  const refunded = approved.filter((entry) => entry.action === 'refund').reduce((sum, entry) => sum + entry.total, 0);
  if (order.total > 0 && refunded >= order.total) return 'refunded';
  return 'paid';
}

/// What an install may use: every character of every order that stands paid.
export function entitled(orders) {
  const have = new Set();
  for (const order of orders) if (order.status === 'paid') for (const name of order.actors) have.add(name);
  return PAID.filter((name) => have.has(name));
}

/// A price as the store window shows it, from Paddle's smallest-unit amount.
export function priceLabel(minor, currency) {
  const digits = new Intl.NumberFormat('en', { style: 'currency', currency }).resolvedOptions().maximumFractionDigits;
  return new Intl.NumberFormat('ko-KR', { style: 'currency', currency }).format(Number(minor) / 10 ** digits);
}
