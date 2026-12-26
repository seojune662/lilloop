// What the owner does with characters made for particular people: puts one
// up, makes codes for it, stops a code, takes a character back. It writes to
// the database directly, so that nothing which can change a character can be
// reached from outside this Mac. Never part of a deployment.

import { createHash, randomBytes, randomInt } from 'node:crypto';
import { PART, codeOf } from '../_lib/gifts.js';
import { APP_CODES, checkModel } from './model.js';

/// Something the owner has to be told, in their words.
export class DeskError extends Error {}

/// What a version of the app must understand to show a character. Raised in
/// step with `Guest.understood` in the app when a pack needs something new.
export const NEEDS = 1;

/// None of these is taken for another when read aloud or copied by hand.
const LETTERS = 'ACDEFGHJKMNPQRTUVWXY34679';
const makeCode = () => Array.from({ length: 12 }, () => LETTERS[randomInt(LETTERS.length)]).join('');
/// A code as it is written down: made ones in fours, the owner's own as is.
export const spelled = (code) => (/^[A-Z0-9]{12}$/.test(code) ? code.match(/.{4}/g).join('-') : code);

const hash = (bytes) => createHash('sha256').update(bytes).digest('hex');
/// Names of files as the app will accept them: no folders, nothing hidden.
const FILE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const MEGABYTE = 1024 * 1024;
/// The app refuses more (`Gift.limit`).
const LIMIT = { file: 24 * MEGABYTE, all: 64 * MEGABYTE, files: 64 };

export function createDesk(db, environment) {
  /// Puts a character up, or a new version of one already up. The files
  /// people have already are not sent again: only their hashes changed.
  async function publish({ id = `c${randomBytes(5).toString('hex')}`, title, body, needs = NEEDS, files }) {
    const name = cleanTitle(title);
    if (!/^[a-z0-9]{1,32}$/.test(id)) throw new DeskError('캐릭터 번호가 잘못되었습니다.');
    if (!files.length || files.length > LIMIT.files) throw new DeskError('올릴 파일이 없거나 너무 많습니다.');
    if (new Set(files.map((file) => file.name.toLowerCase())).size !== files.length || files.some((file) => !FILE.test(file.name))) {
      throw new DeskError('파일 이름은 영문, 숫자, ‘.’, ‘-’, ‘_’만 쓸 수 있고 겹치면 안 됩니다.');
    }
    const total = files.reduce((sum, file) => sum + file.bytes.length, 0);
    if (total > LIMIT.all || files.some((file) => !file.bytes.length || file.bytes.length > LIMIT.file)) {
      throw new DeskError(`파일 하나는 ${LIMIT.file / MEGABYTE}MB, 모두 합쳐 ${LIMIT.all / MEGABYTE}MB까지 올릴 수 있습니다.`);
    }
    const listed = files.map(({ name, bytes }) => ({ name, sha256: hash(bytes), bytes: bytes.length }));
    return db.transaction(async (run) => {
      const before = (
        await run.query(`select version, body, needs, files from lilloop_characters where environment = $1 and id = $2 for update`, [environment, id])
      ).rows[0];
      for (const [index, file] of files.entries()) {
        const there = new Set(
          (await run.query(`select part from lilloop_files where sha256 = $1`, [listed[index].sha256])).rows.map((row) => row.part),
        );
        for (let part = 0; part * PART < file.bytes.length; part++) {
          if (there.has(part)) continue;
          await run.query(`insert into lilloop_files (sha256, part, bytes) values ($1, $2, $3) on conflict do nothing`, [
            listed[index].sha256, part, file.bytes.subarray(part * PART, (part + 1) * PART),
          ]);
        }
      }
      const same = before && before.body === body && before.needs === needs && key(before.files) === key(listed);
      const version = before ? before.version + (same ? 0 : 1) : 1;
      await run.query(
        `insert into lilloop_characters (environment, id, version, title, body, needs, files) values ($1, $2, $3, $4, $5, $6, $7::jsonb)
         on conflict (environment, id) do update set version = excluded.version, title = excluded.title, body = excluded.body,
           needs = excluded.needs, files = excluded.files, updated_at = now()`,
        [environment, id, version, name, body, needs, JSON.stringify(listed)],
      );
      await sweep(run);
      return { id, version, title: name };
    });
  }

  /// One model of the owner's, worn on a body the app already has.
  async function publishModel({ id, title, body, bytes }) {
    const { problems } = checkModel(bytes, body);
    if (problems.length) throw new DeskError(problems.join('\n'));
    return publish({ id, title, body, files: [{ name: 'model.glb', bytes }] });
  }

  /// Makes a code for a character: a random one, or the owner's own word.
  async function issue({ character, note = '', installs = 3, code: wanted = '' }) {
    checkInstalls(installs);
    if (!(await db.query(`select 1 from lilloop_characters where environment = $1 and id = $2`, [environment, character])).rows.length) {
      throw new DeskError('없는 캐릭터입니다.');
    }
    const own = String(wanted).trim();
    const code = own ? codeOf(own) : null;
    if (own && !code) throw new DeskError('코드는 글자와 숫자 4–40자여야 합니다.');
    // The app answers these itself and would never ask about one.
    if (APP_CODES.includes(code)) throw new DeskError('앱에 들어 있는 캐릭터의 코드입니다. 다른 코드를 쓰십시오.');
    for (let tries = 0; tries < (own ? 1 : 5); tries++) {
      const made = code ?? makeCode();
      const rows = (
        await db.query(
          `insert into lilloop_codes (environment, code, character, note, installs) values ($1, $2, $3, $4, $5) on conflict do nothing returning code`,
          [environment, made, character, String(note).trim().slice(0, 200), installs],
        )
      ).rows;
      if (rows.length) return { code: made, spelled: spelled(made) };
    }
    throw new DeskError('이미 있는 코드입니다. 다른 코드를 쓰십시오.');
  }

  async function change(code, set, values = []) {
    const rows = (
      await db.query(`update lilloop_codes set ${set} where environment = $1 and code = $2 returning code`, [environment, codeOf(code) ?? '', ...values])
    ).rows;
    if (!rows.length) throw new DeskError('없는 코드입니다.');
  }
  /// Nobody new may use the code. Those who did keep the character.
  const stop = (code, on = true) => change(code, `stopped_at = ${on ? 'coalesce(stopped_at, now())' : 'null'}`);
  /// Takes the character back from everyone who used the code, at their
  /// app's next check, or gives it back to them.
  const revoke = (code, on = true) => change(code, `revoked_at = ${on ? 'coalesce(revoked_at, now())' : 'null'}`);
  async function setInstalls(code, installs) {
    checkInstalls(installs);
    await change(code, 'installs = $3', [installs]);
  }
  /// The code goes, and with it the record of who used it. They lose the
  /// character as when it is revoked, but for good.
  async function discard(code) {
    const values = [environment, codeOf(code) ?? ''];
    await db.transaction(async (run) => {
      // Held first, so that nobody uses it in between.
      if (!(await run.query(`select 1 from lilloop_codes where environment = $1 and code = $2 for update`, values)).rows.length) {
        throw new DeskError('없는 코드입니다.');
      }
      await run.query(`delete from lilloop_grants where environment = $1 and code = $2`, values);
      await run.query(`delete from lilloop_codes where environment = $1 and code = $2`, values);
    });
  }

  async function rename(character, title) {
    const rows = (
      await db.query(`update lilloop_characters set title = $3, updated_at = now() where environment = $1 and id = $2 returning id`, [environment, character, cleanTitle(title)])
    ).rows;
    if (!rows.length) throw new DeskError('없는 캐릭터입니다.');
  }

  /// Everything about a character goes: its codes, who used them, and its
  /// files. Those who have it lose it at their app's next check.
  async function remove(character) {
    await db.transaction(async (run) => {
      await run.query(
        `delete from lilloop_grants where environment = $1 and code in (select code from lilloop_codes where environment = $1 and character = $2)`,
        [environment, character],
      );
      await run.query(`delete from lilloop_codes where environment = $1 and character = $2`, [environment, character]);
      await run.query(`delete from lilloop_characters where environment = $1 and id = $2`, [environment, character]);
      await sweep(run);
    });
  }

  /// Files no character has any more, on either side.
  const sweep = (run) =>
    run.query(
      `delete from lilloop_files where sha256 not in (
         select file->>'sha256' from lilloop_characters, jsonb_array_elements(files) as file)`,
    );

  /// Every character with its codes, and how often each was used.
  async function list() {
    const characters = (
      await db.query(
        `select id, version, title, body, files, created_at, updated_at from lilloop_characters where environment = $1 order by created_at desc, id`,
        [environment],
      )
    ).rows;
    const codes = (
      await db.query(
        `select k.code, k.character, k.note, k.installs, k.created_at, k.stopped_at, k.revoked_at,
                count(g.owner)::int as used, max(g.created_at) as last_used
           from lilloop_codes k left join lilloop_grants g on g.environment = k.environment and g.code = k.code
          where k.environment = $1 group by k.environment, k.code order by k.created_at desc, k.code`,
        [environment],
      )
    ).rows;
    return characters.map((row) => ({
      id: row.id,
      version: row.version,
      title: row.title,
      body: row.body,
      bytes: row.files.reduce((sum, file) => sum + file.bytes, 0),
      updated: row.updated_at,
      codes: codes
        .filter((code) => code.character === row.id)
        .map((code) => ({
          code: code.code,
          spelled: spelled(code.code),
          note: code.note,
          installs: code.installs,
          used: code.used,
          lastUsed: code.last_used,
          created: code.created_at,
          stopped: code.stopped_at != null,
          revoked: code.revoked_at != null,
        })),
    }));
  }

  return { publish, publishModel, issue, stop, revoke, setInstalls, discard, rename, remove, list };
}

/// How many Macs a code is good for: a whole number, or null for any.
function checkInstalls(installs) {
  if (installs !== null && !(Number.isInteger(installs) && installs > 0 && installs <= 100_000)) {
    throw new DeskError('쓸 수 있는 Mac 수가 잘못되었습니다.');
  }
}

function cleanTitle(title) {
  const name = String(title ?? '').normalize('NFC').replace(/\s+/g, ' ').trim();
  if (!name || [...name].length > 24) throw new DeskError('이름은 1–24자여야 합니다.');
  // What the app refuses in a name (Gift.isSound), such as the joiner inside
  // some emoji. A name it refuses would make the code fail for everyone.
  if (/[\p{Cc}\p{Cf}\u{E0000}-\u{EFFFF}]/u.test(name)) throw new DeskError('이름에 쓸 수 없는 글자가 있습니다. 여러 그림을 합친 이모지는 쓸 수 없습니다.');
  return name;
}

/// A list of files as one string. The database keeps the fields of each in
/// an order of its own.
const key = (files) => files.map((file) => `${file.name}\t${file.sha256}\t${file.bytes}`).sort().join('\n');
