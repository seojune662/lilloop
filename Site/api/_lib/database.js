// Postgres as the ledger needs it: a query, and a transaction that either
// commits everything or nothing.

import pg from 'pg';
import { SUPABASE_ROOT_2021 } from './supabase-ca.js';

/// Encryption for the connection. A Supabase database is checked against
/// Supabase's own root, name included; anything else follows its URL.
export function tlsFor(connectionString) {
  let host;
  try {
    host = new URL(connectionString).hostname;
  } catch {
    return undefined; // no database named yet: nothing to connect to
  }
  if (/\.supabase\.(com|co)$/.test(host)) return { ca: SUPABASE_ROOT_2021, rejectUnauthorized: true };
  return undefined;
}

export function openDatabase(connectionString) {
  // A pooled connection string is expected (Neon's pooler, Supabase's
  // transaction pooler). One connection is enough for a function instance.
  const pool = new pg.Pool({ connectionString, ssl: tlsFor(connectionString), max: 1, idleTimeoutMillis: 10_000, connectionTimeoutMillis: 8_000 });
  pool.on('error', () => {});
  return {
    query: (text, values) => pool.query(text, values),
    async transaction(work) {
      const client = await pool.connect();
      try {
        await client.query('begin');
        const result = await work({ query: (text, values) => client.query(text, values) });
        await client.query('commit');
        return result;
      } catch (error) {
        await client.query('rollback').catch(() => {});
        throw error;
      } finally {
        client.release();
      }
    },
    close: () => pool.end(),
  };
}
