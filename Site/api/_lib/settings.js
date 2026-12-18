// One environment's settings. The entry point names the environment, so no
// shared variable can turn the sandbox endpoints into ones that charge, and a
// key of the wrong kind in the wrong place counts as no key at all.

const KINDS = {
  live: { prefix: 'PADDLE_LIVE_', api: 'https://api.paddle.com', key: /^pdl_live_apikey_[A-Za-z0-9_]+$/, token: /^live_[a-f0-9]+$/ },
  sandbox: { prefix: 'PADDLE_SANDBOX_', api: 'https://sandbox-api.paddle.com', key: /^pdl_sdbx_apikey_[A-Za-z0-9_]+$/, token: /^test_[a-f0-9]+$/ },
};

const price = (value) => (/^pri_[a-z0-9]{26}$/.test(value ?? '') ? value : '');

export function settings(environment, env = process.env) {
  const kind = KINDS[environment];
  if (!kind) throw new Error('Unknown environment');
  const read = (name) => (env[kind.prefix + name] ?? '').trim();
  const live = environment === 'live';
  // Where the checkout page lives. Live is the approved domain and nothing
  // else; the sandbox page may be served from a preview or a tunnel.
  let origin = live ? 'https://www.lilloop.app' : read('ORIGIN');
  try {
    const url = new URL(origin);
    if (url.protocol !== 'https:' || url.origin !== origin) origin = '';
  } catch {
    origin = '';
  }
  const apiKey = kind.key.test(read('API_KEY')) ? read('API_KEY') : '';
  const clientToken = kind.token.test(read('CLIENT_TOKEN')) ? read('CLIENT_TOKEN') : '';
  const webhookSecret = /^pdl_ntfset_[A-Za-z0-9_+/=-]+$/.test(read('WEBHOOK_SECRET')) ? read('WEBHOOK_SECRET') : '';
  const prices = { single: price(read('PRICE_SINGLE')), five: price(read('PRICE_FIVE')), all: price(read('PRICE_ALL')) };
  const distinct = new Set(Object.values(prices)).size === 3;
  const complete = Boolean(apiKey && clientToken && webhookSecret && origin && distinct && Object.values(prices).every(Boolean));
  return {
    environment,
    live,
    api: kind.api,
    apiKey,
    clientToken,
    webhookSecret,
    prices,
    origin,
    page: origin ? `${origin}${live ? '/pay/' : '/pay/sandbox/'}` : '',
    // New checkouts. Off unless said otherwise; what was already bought, and
    // refunds of it, go on working while this is off.
    sales: read('SALES_ENABLED') === 'true' && complete,
    complete,
  };
}
