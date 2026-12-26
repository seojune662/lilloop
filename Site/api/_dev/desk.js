// The owner's desk for characters made for particular people: a page on this
// Mac to put characters up and make codes for them, and the same things as
// commands. Never part of a deployment.
//
//   node --env-file=<store.env outside the repo> api/_dev/desk.js [options] [command]
//
//   (no command)                 opens the page; Scripts/character-codes.command does this
//   list                         every character, its codes and how often each was used
//   put <model.glb> --title <name> --body <body> [--id <character>]
//   code <character> [--note <who for>] [--macs <number>|any] [--code <own word>]
//   macs <code> <number>|any     how many Macs may use it
//   stop <code> | resume <code>  no new Mac may use it, or again
//   revoke <code> | restore <code>  takes the character back from those who used it, or gives it back
//   discard <code>               the code and the record of who used it, for good
//   rename <character> <name>
//   remove <character>           the character, its codes and its files
//   prepare                      makes the tables (schema.sql), which can be done again without harm
//
//   --sandbox   the sandbox side instead of the live one
//   --local     a database of its own, in memory, for a look at the page

import { execFile } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { parseArgs } from 'node:util';
import { openDatabase } from '../_lib/database.js';
import { createDeskPage } from './desk-page.js';
import { DeskError, createDesk } from './gifts.js';

const text = { type: 'string' };
const flag = { type: 'boolean', default: false };
const { values: options, positionals } = parseArgs({
  allowPositionals: true,
  options: { sandbox: flag, local: flag, 'no-open': flag, port: text, title: text, body: text, id: text, note: text, macs: text, code: text },
});
const [command = 'page', ...rest] = positionals;
const environment = options.sandbox || options.local ? 'sandbox' : 'live';

let db;
let close = async () => {};
if (options.local) {
  const { localDatabase } = await import('./local.js');
  ({ db, close } = await localDatabase());
} else {
  if (!process.env.DATABASE_URL) {
    console.error('DATABASE_URL이 없습니다. --env-file=<store.env> 로 실행하십시오.');
    process.exit(2);
  }
  db = openDatabase(process.env.DATABASE_URL);
  close = () => db.close();
}
const desk = createDesk(db, environment);
const ready = async () =>
  (await db.query(`select to_regclass('lilloop_files') is not null and to_regclass('lilloop_grants') is not null as there`)).rows[0].there;
const prepare = async () => {
  await db.query(await readFile(new URL('../_lib/schema.sql', import.meta.url), 'utf8'));
};
const macs = (value) => (value == null ? 3 : value === 'any' ? null : Number(value));

const commands = {
  async list() {
    for (const character of await desk.list()) {
      console.log(`${character.id}  ${character.title}  몸 ${character.body}  버전 ${character.version}  ${(character.bytes / 1048576).toFixed(1)} MB`);
      for (const code of character.codes) {
        const state = code.revoked ? '회수됨' : code.stopped ? '중지됨' : '사용 가능';
        console.log(`  ${code.spelled}  ${code.used}/${code.installs ?? '제한 없음'}대  ${state}  ${code.note}`);
      }
    }
  },
  async put(path) {
    if (!path) throw new DeskError('올릴 GLB 파일을 적으십시오.');
    const bytes = await readFile(path).catch(() => { throw new DeskError(`파일을 읽을 수 없습니다: ${path}`); });
    const made = await desk.publishModel({ id: options.id, title: options.title, body: options.body, bytes });
    console.log(`${made.id}  ${made.title}  버전 ${made.version}`);
  },
  async code(character) {
    console.log((await desk.issue({ character, note: options.note, installs: macs(options.macs), code: options.code })).spelled);
  },
  macs: (code, value) => desk.setInstalls(code, macs(value)),
  stop: (code) => desk.stop(code),
  resume: (code) => desk.stop(code, false),
  revoke: (code) => desk.revoke(code),
  restore: (code) => desk.revoke(code, false),
  discard: (code) => desk.discard(code),
  rename: (character, title) => desk.rename(character, title),
  remove: (character) => desk.remove(character),
  prepare,
};

if (command === 'page') {
  const key = randomBytes(24).toString('base64url');
  let port;
  const page = createDeskPage({ desk, environment, key, hosts: () => [`127.0.0.1:${port}`, `localhost:${port}`], ready, prepare });
  const server = createServer((request, response) => {
    const url = new URL(request.url, 'http://127.0.0.1');
    page(request, response, url.pathname.slice(1), url.searchParams).catch(() => response.writeHead(500).end());
  });
  server.listen(Number(options.port ?? 0), '127.0.0.1', () => {
    port = server.address().port;
    // The key goes in the part of the address that is sent nowhere.
    const address = `http://127.0.0.1:${port}/#${key}`;
    console.log(`${environment === 'live' ? '실서비스' : '시험용'} 캐릭터 코드: ${address}`);
    console.log('닫으려면 이 창에서 Control-C를 누르십시오.');
    if (!options['no-open']) execFile('/usr/bin/open', [address]);
  });
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
    process.on(signal, async () => {
      server.close();
      await close().catch(() => {});
      process.exit(0);
    });
  }
} else {
  try {
    if (!Object.hasOwn(commands, command)) throw new DeskError(`모르는 명령입니다: ${command}`);
    await commands[command](...rest);
  } catch (error) {
    console.error(error instanceof DeskError ? error.message : error);
    process.exitCode = 1;
  } finally {
    await close().catch(() => {});
  }
}
