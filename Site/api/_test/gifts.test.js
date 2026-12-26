// Characters handed over with a code, end to end on this machine: the
// owner's desk writes to a real (in-process) Postgres, and the deployed
// service answers from it as it would answer the app.

import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { after, before, test } from 'node:test';
import { DeskError, createDesk, spelled } from '../_dev/gifts.js';
import { fakeEnv, fakePaddle, localDatabase } from '../_dev/local.js';
import { BODIES, checkModel } from '../_dev/model.js';
import { PART, codeOf } from '../_lib/gifts.js';
import { createService } from '../_lib/service.js';

let local;
before(async () => {
  local = await localDatabase();
});
after(async () => {
  await local.close();
});

const install = () => randomBytes(32).toString('base64url');
const file = (name, size = 1000) => ({ name, bytes: randomBytes(size) });
const said = [];
const log = { error: (text) => said.push(text) };

/// The deployed service for one side of the store, and the desk for it.
function shop({ environment = 'sandbox', db = local.db } = {}) {
  const env = fakeEnv();
  const service = createService({ environment, db, env, fetcher: fakePaddle(env).fetcher, log });
  const ask = (action, { method = 'GET', key, body, query = '', from = '203.0.113.7' } = {}) =>
    service.handle(
      action,
      new Request(`https://store.test/api/${environment}/${action}${query}`, {
        method,
        headers: { 'x-real-ip': from, ...(key ? { Authorization: `Bearer ${key}` } : {}) },
        ...(body === undefined ? {} : { body: typeof body === 'string' ? body : JSON.stringify(body) }),
      }),
    );
  const call = async (...all) => {
    const answer = await ask(...all);
    return { status: answer.status, body: await answer.json() };
  };
  return {
    desk: createDesk(local.db, environment),
    ask,
    call,
    redeem: (key, code, from) => call('redeem', { method: 'POST', key, body: { code }, from }),
    have: async (key) => (await call('entitlements', { key })).body,
    /// A file put together from its parts, as the app does.
    async fetch({ sha256, bytes }, part = PART) {
      const parts = [];
      for (let index = 0; index * part < bytes; index++) {
        const answer = await ask('file', { query: `?h=${sha256}&p=${index}` });
        assert.equal(answer.status, 200);
        parts.push(Buffer.from(await answer.arrayBuffer()));
      }
      return Buffer.concat(parts);
    },
  };
}

test('a code gives the character to the install it is used on, and to no other', async () => {
  const { desk, redeem, have, fetch } = shop();
  const files = [file('model.glb', 2 * PART + 17), file('hello.m4a')];
  const made = await desk.publish({ title: '  초코  ', body: 'corgi', files });
  const { spelled: code } = await desk.issue({ character: made.id, note: '인스타 DM 1번' });
  assert.match(code, /^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/);

  const key = install();
  assert.deepEqual((await have(key)).characters, []);
  const answer = await redeem(key, code);
  assert.equal(answer.status, 200);
  assert.equal(answer.body.environment, 'sandbox');
  const { character } = answer.body;
  assert.deepEqual(
    { ...character, files: character.files.map(({ name, bytes }) => ({ name, bytes })) },
    { id: made.id, version: 1, title: '초코', body: 'corgi', needs: 1, part: PART, files: files.map(({ name, bytes }) => ({ name, bytes: bytes.length })) },
  );
  // The files come whole, under the hash the app was told.
  for (const [index, listed] of character.files.entries()) {
    const bytes = await fetch(listed);
    assert.ok(bytes.equals(files[index].bytes));
    assert.equal(createHash('sha256').update(bytes).digest('hex'), listed.sha256);
  }
  // It is there at every later check, and is not one of the things sold.
  const later = await have(key);
  assert.deepEqual(later.characters, [character]);
  assert.deepEqual(later.actors, []);
  assert.deepEqual((await have(install())).characters, []);
  // Who it was made for is for the owner alone.
  assert.ok(!JSON.stringify([answer.body, later]).includes('인스타'));
});

test('a code may be typed any way a person types it', async () => {
  const { desk, redeem } = shop();
  const { id } = await desk.publish({ title: '초코', body: 'corgi', files: [file('model.glb')] });
  const { code, spelled: written } = await desk.issue({ character: id, installs: null });
  for (const typed of [written.toLowerCase(), ` ${written} `, code, written.replaceAll('-', ' '), written.replaceAll('-', '—'), [...code].map((c) => String.fromCodePoint(c.codePointAt(0) + 0xfee0)).join('')]) {
    assert.equal((await redeem(install(), typed)).status, 200, typed);
  }
  // The owner's own word, in Korean, however the keyboard put it together.
  const own = await desk.issue({ character: id, code: '초코 특급-2026' });
  assert.equal(own.spelled, '초코특급2026');
  assert.equal((await redeem(install(), '초코특급 2026'.normalize('NFD'))).status, 200);
  await assert.rejects(desk.issue({ character: id, code: '초코특급2026' }), DeskError);
  await assert.rejects(desk.issue({ character: id, code: '초코칩' }), DeskError);
  // The code of a character that is in the app is never asked about.
  await assert.rejects(desk.issue({ character: id, code: 'gam-st' }), /앱에 들어 있는/);
  await assert.rejects(desk.issue({ character: 'nobody' }), DeskError);

  for (const nothing of ['', 'abc', '!!!!!!!!', 'x'.repeat(201), '💥💥💥💥💥']) assert.equal(codeOf(nothing), null, nothing);
  assert.equal(spelled('AAAACCCCDDDD'), 'AAAA-CCCC-DDDD');
});

test('a code is good for as many Macs as the owner said', async () => {
  const { desk, redeem, have } = shop();
  const { id } = await desk.publish({ title: '초코', body: 'corgi', files: [file('model.glb')] });
  const { code } = await desk.issue({ character: id, installs: 2 });
  const [first, second, third] = [install(), install(), install()];
  assert.equal((await redeem(first, code)).status, 200);
  // The same Mac again is the same Mac.
  assert.equal((await redeem(first, code)).status, 200);
  // The last place, asked for by two at once.
  const both = await Promise.all([redeem(second, code), redeem(third, code)]);
  assert.deepEqual(both.map((answer) => answer.status).sort(), [200, 409]);
  assert.equal(both.find((answer) => answer.status === 409).body.error, 'code_used');
  const [entry] = await desk.list().then((all) => all.filter((character) => character.id === id));
  assert.equal(entry.codes[0].used, 2);

  await desk.setInstalls(code, null);
  const late = both[0].status === 409 ? second : third;
  assert.equal((await redeem(late, code)).status, 200);
  assert.equal((await have(late)).characters.length, 1);
  await assert.rejects(desk.setInstalls(code, 0), DeskError);
});

test('a stopped code keeps what it gave, and a revoked one takes it back', async () => {
  const { desk, redeem, have } = shop();
  const { id } = await desk.publish({ title: '초코', body: 'corgi', files: [file('model.glb')] });
  const { code } = await desk.issue({ character: id });
  const key = install();
  await redeem(key, code);

  await desk.stop(code);
  assert.deepEqual((await redeem(install(), code)).body, { error: 'code_closed' });
  assert.equal((await redeem(key, code)).status, 200);
  assert.equal((await have(key)).characters.length, 1);

  await desk.revoke(code);
  // An empty list, said outright: the app takes it back on that alone.
  assert.deepEqual((await have(key)).characters, []);
  assert.equal((await redeem(key, code)).status, 410);

  // Another code for the same character still gives it.
  const other = await desk.issue({ character: id });
  await redeem(key, other.code);
  assert.equal((await have(key)).characters.length, 1);
  await desk.revoke(other.code);
  await desk.revoke(code, false);
  await desk.stop(code, false);
  assert.equal((await have(key)).characters.length, 1);
  assert.equal((await redeem(install(), code)).status, 200);
  await assert.rejects(desk.stop('NOSUCHCODE12'), DeskError);
});

test('a discarded code takes the record of who used it along, and no other', async () => {
  const { desk, redeem, have } = shop();
  const { id } = await desk.publish({ title: '초코', body: 'corgi', files: [file('model.glb')] });
  const [gone, kept] = [await desk.issue({ character: id }), await desk.issue({ character: id })];
  const [one, two] = [install(), install()];
  await redeem(one, gone.code);
  await redeem(two, kept.code);

  await desk.discard(gone.spelled);
  assert.deepEqual((await have(one)).characters, []);
  assert.equal((await have(two)).characters.length, 1);
  assert.deepEqual((await redeem(one, gone.code)).body, { error: 'code_unknown' });
  assert.equal((await local.db.query(`select count(*)::int as n from lilloop_grants where code = $1`, [gone.code])).rows[0].n, 0);
  assert.deepEqual((await desk.list()).find((character) => character.id === id).codes.map((code) => code.code), [kept.code]);
  await assert.rejects(desk.discard(gone.code), DeskError);
});

test('codes cannot be tried one after another, and good ones are not counted', async () => {
  const { desk, redeem, call } = shop();
  const { id } = await desk.publish({ title: '초코', body: 'corgi', files: [file('model.glb')] });
  const { code } = await desk.issue({ character: id, installs: null });

  const patient = install();
  for (let i = 0; i < 25; i++) assert.equal((await redeem(patient, code, '198.51.100.1')).status, 200);

  const guesser = install();
  for (let i = 0; i < 10; i++) {
    assert.deepEqual(await redeem(guesser, `WRONGCODE${i}XX`, '198.51.100.2'), { status: 404, body: { error: 'code_unknown' } });
  }
  // From then on not even the right one is answered.
  assert.deepEqual(await redeem(guesser, code, '198.51.100.2'), { status: 429, body: { error: 'too_many_requests' } });
  // A new key each time does not help from the same address…
  const answers = [];
  for (let i = 0; i < 25; i++) answers.push((await redeem(install(), 'NOTACODE', '198.51.100.2')).status);
  assert.equal(answers.at(-1), 429);
  // …and someone elsewhere is not held up.
  assert.equal((await redeem(install(), code, '198.51.100.3')).status, 200);

  const key = install();
  assert.equal((await call('redeem', { method: 'POST', body: { code } })).status, 401);
  assert.equal((await call('redeem', { key })).status, 405);
  for (const body of ['not json', [], {}, { code: 12 }]) {
    assert.deepEqual(await call('redeem', { method: 'POST', key, body }), { status: 400, body: { error: 'invalid_request' } });
  }
  assert.equal((await call('redeem', { method: 'POST', key, body: { code: 'x'.repeat(3000) } })).status, 413);
});

test('a file has one address, which the CDN may keep', async () => {
  const { desk, ask, call } = shop();
  const { bytes, name } = file('model.glb');
  await desk.publish({ title: '초코', body: 'corgi', files: [{ name, bytes }] });
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  const answer = await ask('file', { query: `?h=${sha256}&p=0` });
  assert.equal(answer.status, 200);
  assert.equal(answer.headers.get('content-type'), 'application/octet-stream');
  assert.equal(answer.headers.get('cache-control'), 'public, max-age=0, s-maxage=86400');
  assert.ok(Buffer.from(await answer.arrayBuffer()).equals(bytes));

  assert.deepEqual(await call('file', { query: `?h=${sha256}&p=1` }), { status: 404, body: { error: 'not_found' } });
  assert.equal((await call('file', { query: `?h=${'0'.repeat(64)}&p=0` })).status, 404);
  // Anything that would be the same file under another address is refused,
  // and so is a request that brings a key, which no CDN would keep.
  for (const query of ['', `?h=${sha256}`, `?p=0&h=${sha256}`, `?h=${sha256}&p=0&x=1`, `?h=${sha256}&p=00`, `?h=${sha256.toUpperCase()}&p=0`, `?h=${sha256}&p=-1`, `?h=../../etc&p=0`]) {
    assert.equal((await call('file', { query })).status, 400, query);
  }
  assert.equal((await call('file', { query: `?h=${sha256}&p=0`, key: install() })).status, 400);
  assert.equal((await call('file', { method: 'POST', query: `?h=${sha256}&p=0` })).status, 405);
});

test('a new version reaches those who have it, and nothing is kept twice or for nobody', async () => {
  const { desk, redeem, have } = shop();
  const kept = file('hello.m4a');
  const old = file('model.glb');
  const { id } = await desk.publish({ title: '초코', body: 'corgi', files: [old, kept] });
  const { code } = await desk.issue({ character: id });
  const key = install();
  await redeem(key, code);
  const before = (await have(key)).characters[0];

  // Put up again as it is, it is the same version. A new name is not one either.
  assert.equal((await desk.publish({ id, title: '초코', body: 'corgi', files: [kept, old] })).version, 1);
  await desk.rename(id, '초코 2세');
  assert.deepEqual((await have(key)).characters[0].version, 1);
  assert.equal((await have(key)).characters[0].title, '초코 2세');

  const other = await desk.publish({ title: '다른 아이', body: 'fox', files: [kept] });
  const next = file('model.glb');
  assert.equal((await desk.publish({ id, title: '초코', body: 'corgi', files: [next, kept] })).version, 2);
  const now = (await have(key)).characters[0];
  assert.equal(now.version, 2);
  assert.notEqual(now.files[0].sha256, before.files[0].sha256);
  assert.equal(now.files[1].sha256, before.files[1].sha256);
  const there = async ({ sha256 }) => (await local.db.query(`select 1 from lilloop_files where sha256 = $1`, [sha256])).rows.length;
  assert.equal(await there(before.files[0]), 0);
  assert.equal(await there(now.files[0]), 1);
  assert.equal(await there(now.files[1]), 1);

  await desk.remove(id);
  assert.deepEqual((await have(key)).characters, []);
  assert.equal((await redeem(key, code)).status, 404);
  assert.equal(await there(now.files[0]), 0);
  // The other character has the same greeting, and keeps it.
  assert.equal(await there(now.files[1]), 1);
  await desk.remove(other.id);
  assert.equal(await there(now.files[1]), 0);
});

test('what cannot be given is refused before it is put up', async () => {
  const { desk } = shop();
  const count = async () => (await desk.list()).length;
  const before = await count();
  const refused = (what) => assert.rejects(desk.publish({ title: '초코', body: 'corgi', files: [file('model.glb')], ...what }), DeskError);
  await refused({ title: '' });
  await refused({ title: 'ㄱ'.repeat(25) });
  await refused({ files: [] });
  await refused({ files: [file('../model.glb')] });
  await refused({ files: [file('.hidden')] });
  await refused({ files: [file('a.glb'), file('A.glb')] });
  await refused({ files: [{ name: 'model.glb', bytes: Buffer.alloc(0) }] });
  await refused({ files: [{ name: 'model.glb', bytes: Buffer.alloc(24 * 1024 * 1024 + 1) }] });
  await assert.rejects(desk.publishModel({ title: '초코', body: 'corgi', bytes: randomBytes(5000) }), /GLB/);
  assert.equal(await count(), before);
});

test('sandbox and live hand out their own characters', async () => {
  const sandbox = shop();
  const live = shop({ environment: 'live' });
  const { id } = await sandbox.desk.publish({ title: '초코', body: 'corgi', files: [file('model.glb')] });
  const { code } = await sandbox.desk.issue({ character: id });
  const key = install();
  assert.equal((await live.redeem(key, code)).status, 404);
  assert.equal((await sandbox.redeem(key, code)).status, 200);
  assert.deepEqual((await live.have(key)).characters, []);
  assert.ok(!(await live.desk.list()).some((character) => character.id === id));
});

test('trouble with characters does not keep anyone from what they bought', async () => {
  // The same database before the tables for characters were made.
  const older = {
    query: (text, values) => {
      if (/lilloop_(characters|codes|grants|files)/.test(text)) return Promise.reject(Object.assign(new Error('missing'), { code: '42P01' }));
      return local.db.query(text, values);
    },
    transaction: (work) => local.db.transaction(work),
  };
  said.length = 0;
  const { call } = shop({ db: older });
  const answer = await call('entitlements', { key: install() });
  assert.equal(answer.status, 200);
  // No list at all, which the app takes as nothing said.
  assert.deepEqual(answer.body, { environment: 'sandbox', actors: [], orders: [], pending: [] });
  assert.deepEqual(said, ['store sandbox characters: 42P01']);
});

test('the model of every body the desk offers would itself be accepted for it', async () => {
  const media = new URL('../../../Artwork/Media/Cast/', import.meta.url);
  for (const body of Object.keys(BODIES)) {
    const bytes = await readFile(new URL(`${body}.glb`, media));
    assert.deepEqual(checkModel(bytes, body).problems, [], body);
    // Not on a body of another shape, and not when part of it is missing.
    const other = BODIES[body].family === 'person' ? 'corgi' : 'ninja';
    assert.notDeepEqual(checkModel(bytes, other).problems, [], `${body} as ${other}`);
    assert.notDeepEqual(checkModel(bytes.subarray(0, bytes.length / 2), body).problems, [], `half of ${body}`);
  }
  assert.notDeepEqual(checkModel(randomBytes(100), 'corgi').problems, []);
  assert.notDeepEqual(checkModel(randomBytes(100), 'tabby').problems, []);
});

test('a name the app would refuse is refused at the desk', async () => {
  const { db, close } = await localDatabase();
  try {
    const desk = createDesk(db, 'live');
    const files = [file('model.glb')];
    for (const title of ['까미 🐈\u200d⬛', '우주 👩\u200d🚀', '초\u0007코', '']) {
      await assert.rejects(desk.publish({ title, body: 'corgi', files }), DeskError);
    }
    const { id } = await desk.publish({ title: '초코 🐶', body: 'corgi', files });
    await assert.rejects(desk.rename(id, '까미 🐈\u200d⬛'), DeskError);
  } finally {
    await close();
  }
});
