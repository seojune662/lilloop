// What a Paddle account holds that the store cares about, read with GET
// requests only. Prints ids, names, amounts, addresses and switches; never a
// key, a token or a secret.
//
//   node --env-file=<store.env outside the repo> api/_dev/inspect.js sandbox|live

const environment = process.argv[2];
const kinds = {
  sandbox: { api: 'https://sandbox-api.paddle.com', key: process.env.PADDLE_SANDBOX_API_KEY ?? '', prefix: 'pdl_sdbx_apikey_' },
  live: { api: 'https://api.paddle.com', key: process.env.PADDLE_LIVE_API_KEY ?? '', prefix: 'pdl_live_apikey_' },
};
const kind = kinds[environment];
if (!kind || !kind.key.startsWith(kind.prefix)) {
  console.error('Usage: inspect.js sandbox|live, with that environment’s API key in the env file.');
  process.exit(2);
}

async function read(path) {
  const response = await fetch(`${kind.api}${path}`, {
    method: 'GET',
    headers: { Authorization: `Bearer ${kind.key}`, 'Paddle-Version': '1' },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) return { error: `${response.status} ${body?.error?.code ?? ''}`.trim() };
  return { data: body.data };
}

function show(title, result, line) {
  console.log(`\n## ${title}`);
  if (result.error) return console.log(`  (cannot read: ${result.error})`);
  const rows = Array.isArray(result.data) ? result.data : [result.data];
  if (!rows.length) return console.log('  (none)');
  for (const row of rows) console.log(`  ${line(row)}`);
}

console.log(`# Paddle ${environment}`);
show('Products (active)', await read('/products?status=active&per_page=100'), (p) =>
  [p.id, JSON.stringify(p.name), `tax_category=${p.tax_category}`, p.custom_data ? `custom=${JSON.stringify(p.custom_data)}` : ''].join('  '),
);
show('Prices (active)', await read('/prices?status=active&per_page=100'), (p) =>
  [
    p.id,
    p.product_id,
    `${p.unit_price?.amount} ${p.unit_price?.currency_code}`,
    p.billing_cycle ? `every ${p.billing_cycle.frequency} ${p.billing_cycle.interval}` : 'one-time',
    p.trial_period ? `trial ${p.trial_period.frequency} ${p.trial_period.interval}` : '',
    `tax_mode=${p.tax_mode}`,
    `qty ${p.quantity?.minimum}-${p.quantity?.maximum}`,
    JSON.stringify(p.name ?? p.description ?? ''),
  ].filter(Boolean).join('  '),
);
show('Client-side tokens', await read('/client-tokens?per_page=100'), (t) =>
  [t.id, t.status, JSON.stringify(t.name), `created ${t.created_at?.slice(0, 10)}`].join('  '),
);
show('Notification destinations', await read('/notification-settings?per_page=100'), (n) =>
  [
    n.id,
    n.active ? 'active' : 'inactive',
    n.type,
    n.destination,
    `traffic=${n.traffic_source}`,
    `events=${(n.subscribed_events ?? []).map((e) => e.name ?? e).join(',')}`,
    JSON.stringify(n.description ?? ''),
  ].join('  '),
);
show('Recent transactions (5)', await read('/transactions?per_page=5&order_by=created_at[DESC]'), (t) =>
  [t.id, t.status, t.origin, t.created_at?.slice(0, 19), (t.items ?? []).map((i) => i.price?.id).join(',')].join('  '),
);
