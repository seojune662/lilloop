// Characters made for particular people, handed over with a code.
//
// The owner uploads a character and makes codes for it on their own Mac
// (api/_dev/gifts.js, which is never deployed). What is deployed can do
// three things: look a code up and note which install used it, say which
// characters an install has that way, and hand out the files.

import { StoreError } from './policy.js';

/// A function may answer with 4.5 MB at most. A larger file is fetched in
/// parts of this size, each under an address of its own.
export const PART = 3 * 1024 * 1024;

/// A code as it is kept: letters and digits in one case. However it was
/// typed or pasted, spaces, hyphens and small letters make no difference.
/// Nil when no code could look like that.
export function codeOf(text) {
  if (typeof text !== 'string' || text.length > 200) return null;
  const code = text.normalize('NFKC').toUpperCase().replace(/[\s\p{Pd}_.·]/gu, '').normalize('NFC');
  return /^[\p{L}\p{N}]{4,40}$/u.test(code) ? code : null;
}

/// A character as the app is told of it.
const manifest = (row) => ({
  id: row.id,
  version: row.version,
  title: row.title,
  body: row.body,
  needs: row.needs,
  part: PART,
  files: typeof row.files === 'string' ? JSON.parse(row.files) : row.files,
});

export function createGifts(db, environment) {
  /// Use a code on this install and say which character it gives. The same
  /// install may use it again: that changes nothing and counts for nothing.
  async function redeem(owner, code) {
    return db.transaction(async (run) => {
      // The row is held until the end, so that two Macs cannot both take
      // the last place.
      const row = (
        await run.query(
          `select character, installs, stopped_at, revoked_at from lilloop_codes
            where environment = $1 and code = $2 for update`,
          [environment, code],
        )
      ).rows[0];
      if (!row) throw new StoreError('code_unknown', 404);
      if (row.revoked_at) throw new StoreError('code_closed', 410);
      const used = (
        await run.query(
          `select count(*)::int as installs, coalesce(bool_or(owner = $3), false) as here
             from lilloop_grants where environment = $1 and code = $2`,
          [environment, code, owner],
        )
      ).rows[0];
      if (!used.here) {
        if (row.stopped_at) throw new StoreError('code_closed', 410);
        if (row.installs != null && used.installs >= row.installs) throw new StoreError('code_used', 409);
        await run.query(`insert into lilloop_grants (environment, code, owner) values ($1, $2, $3)`, [environment, code, owner]);
      }
      return manifest(
        (
          await run.query(
            `select id, version, title, body, needs, files from lilloop_characters where environment = $1 and id = $2`,
            [environment, row.character],
          )
        ).rows[0],
      );
    });
  }

  /// Every character an install has by a code that was not taken back.
  async function heldBy(owner) {
    return (
      await db.query(
        `select id, version, title, body, needs, files from lilloop_characters
          where environment = $1 and id in (
            select k.character from lilloop_grants g
              join lilloop_codes k on k.environment = g.environment and k.code = g.code
             where g.environment = $1 and g.owner = $2 and k.revoked_at is null)
          order by id`,
        [environment, owner],
      )
    ).rows.map(manifest);
  }

  /// One part of a file, or nil. Who asks is not checked: the address is the
  /// hash of the contents, which only those who used a code were told.
  async function part(sha256, index) {
    return (await db.query(`select bytes from lilloop_files where sha256 = $1 and part = $2`, [sha256, index])).rows[0]?.bytes ?? null;
  }

  return { redeem, heldBy, part };
}
