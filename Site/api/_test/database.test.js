import { test } from 'node:test';
import assert from 'node:assert/strict';
import { X509Certificate } from 'node:crypto';
import { tlsFor } from '../_lib/database.js';

test('a Supabase database is reached over verified TLS, a local one as its URL says', () => {
  const pooled = tlsFor('postgresql://postgres.ref:secret@aws-1-ap-northeast-2.pooler.supabase.com:6543/postgres');
  assert.equal(pooled.rejectUnauthorized, true);
  const root = new X509Certificate(pooled.ca);
  assert.match(root.subject, /CN=Supabase Root 2021 CA/);
  assert.equal(root.fingerprint256, '80:70:25:AD:50:D4:ED:21:9D:2C:9C:7D:29:9C:00:4F:82:4E:B0:0C:F7:F6:5A:FE:F6:07:D0:7B:72:E6:CA:FA');
  assert.ok(tlsFor('postgresql://postgres:secret@db.ref.supabase.co:5432/postgres'));
  assert.equal(tlsFor('postgresql://postgres:secret@127.0.0.1:5432/postgres'), undefined);
  assert.equal(tlsFor('postgresql://u:p@supabase.com.attacker.example/db'), undefined);
  assert.equal(tlsFor(undefined), undefined);
  assert.equal(tlsFor('not a url'), undefined);
});

test('a deployed entry point with nothing configured answers instead of crashing', async () => {
  const saved = { ...process.env };
  for (const name of Object.keys(process.env)) if (name.startsWith('PADDLE_') || name === 'DATABASE_URL') delete process.env[name];
  try {
    const { GET } = await import('../live/config.js');
    const config = await GET(new Request('https://www.lilloop.app/api/live/config'));
    assert.equal(config.status, 200);
    assert.equal((await config.json()).enabled, false);
    const { POST } = await import('../live/webhook.js');
    const hook = await POST(new Request('https://www.lilloop.app/api/live/webhook', { method: 'POST', body: '{}' }));
    assert.equal(hook.status, 503);
  } finally {
    Object.assign(process.env, saved);
  }
});
