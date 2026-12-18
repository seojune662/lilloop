// The two things the server asks Paddle: make a transaction for a price, and
// say what the three prices cost. Nothing Paddle answers is echoed to a
// caller or a log; a failure is a code and no more.

import { StoreError, isId } from './policy.js';

export function createPaddle(config, fetcher = fetch) {
  async function call(path, body) {
    let response;
    try {
      response = await fetcher(`${config.api}${path}`, {
        method: body ? 'POST' : 'GET',
        headers: { Authorization: `Bearer ${config.apiKey}`, 'Content-Type': 'application/json', 'Paddle-Version': '1' },
        ...(body ? { body: JSON.stringify(body) } : {}),
        signal: AbortSignal.timeout(15_000),
      });
    } catch {
      throw new StoreError('provider_unavailable', 503);
    }
    if (!response.ok) throw new StoreError('provider_unavailable', 503);
    try {
      const data = (await response.json()).data;
      if (!data || typeof data !== 'object') throw new Error();
      return data;
    } catch {
      throw new StoreError('provider_unavailable', 503);
    }
  }

  /// A transaction for one price, once, to be paid on our own page. Who it is
  /// for is kept by the server against the id Paddle returns; the note sent
  /// along is for whoever reads the dashboard, and is never read back.
  async function createTransaction(price, note) {
    const data = await call('/transactions', {
      items: [{ price_id: price, quantity: 1 }],
      collection_mode: 'automatic',
      custom_data: note,
      checkout: { url: config.page },
    });
    const items = Array.isArray(data.items) ? data.items : [];
    const url = data.checkout?.url;
    const ok =
      isId('txn', data.id) &&
      ['draft', 'ready'].includes(data.status) &&
      items.length === 1 &&
      items[0]?.price?.id === price &&
      items[0]?.quantity === 1 &&
      typeof url === 'string' &&
      url.startsWith(config.page) &&
      new URL(url).searchParams.get('_ptxn') === data.id;
    if (!ok) throw new StoreError('provider_unavailable', 503);
    return { id: data.id, url };
  }

  /// The three prices as Paddle holds them. Anything that is not a plain
  /// one-time price is a setup mistake, and the store stays shut over it.
  async function prices() {
    const ids = Object.values(config.prices);
    const data = await call(`/prices?id=${ids.join(',')}&per_page=10`);
    const found = {};
    for (const [offer, id] of Object.entries(config.prices)) {
      const entry = Array.isArray(data) ? data.find((item) => item?.id === id) : null;
      const unit = entry?.unit_price;
      const plain =
        entry?.status === 'active' &&
        entry.billing_cycle == null &&
        entry.trial_period == null &&
        typeof unit?.amount === 'string' &&
        /^\d{1,15}$/.test(unit.amount) &&
        /^[A-Z]{3}$/.test(unit?.currency_code ?? '');
      if (!plain) throw new StoreError('provider_unavailable', 503);
      found[offer] = { amount: unit.amount, currency: unit.currency_code };
    }
    return found;
  }

  return { createTransaction, prices };
}
