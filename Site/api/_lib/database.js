// Postgres as the ledger needs it: a query, and a transaction that either
// commits everything or nothing.

import pg from 'pg';

export function openDatabase(connectionString) {
  // A pooled connection string is expected (Neon's pooler, Supabase's
  // transaction pooler). One connection is enough for a function instance.
  const pool = new pg.Pool({ connectionString, max: 1, idleTimeoutMillis: 10_000, connectionTimeoutMillis: 8_000 });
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
