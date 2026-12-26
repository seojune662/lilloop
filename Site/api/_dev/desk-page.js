// The owner's page: desk.html and what its buttons do. It answers only the
// browser window that was opened with the key of this run, on this Mac.

import { readFile } from 'node:fs/promises';
import { DeskError } from './gifts.js';
import { BODIES, FAMILIES } from './model.js';

const html = new URL('./desk.html', import.meta.url);
/// The largest model, and a little room.
const LIMIT = 25 * 1024 * 1024;

async function body(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > LIMIT) throw new DeskError('파일이 너무 큽니다.');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

/// `hosts` are the names this server goes by: a page elsewhere that points
/// its own name at this Mac is not one of them.
export function createDeskPage({ desk, environment, key, hosts, ready, prepare }) {
  const deeds = {
    list: async () => ({ ready: await ready(), environment, bodies: BODIES, families: FAMILIES, characters: (await ready()) ? await desk.list() : [] }),
    prepare: async () => prepare(),
    code: async ({ character, note, installs, code }) => desk.issue({ character, note, installs, code }),
    stop: async ({ code, on }) => desk.stop(code, on),
    revoke: async ({ code, on }) => desk.revoke(code, on),
    installs: async ({ code, installs }) => desk.setInstalls(code, installs),
    discard: async ({ code }) => desk.discard(code),
    rename: async ({ character, title }) => desk.rename(character, title),
    remove: async ({ character }) => desk.remove(character),
  };

  return async function answer(request, response, path, query) {
    const send = (status, value) => {
      response.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
      response.end(JSON.stringify(value ?? {}));
    };
    if (!hosts().includes(request.headers.host)) return send(403, { error: '이 주소로는 열 수 없습니다.' });
    if (path === '' && request.method === 'GET') {
      response.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
        'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'",
        'X-Content-Type-Options': 'nosniff',
      });
      return response.end(await readFile(html));
    }
    if (request.method !== 'POST') return send(404, { error: '없는 주소입니다.' });
    if (request.headers['x-desk-key'] !== key) return send(403, { error: '이 창은 오래된 창입니다. 캐릭터 코드를 다시 여십시오.' });
    try {
      if (path === 'model') {
        const bytes = await body(request);
        return send(200, await desk.publishModel({ id: query.get('id') || undefined, title: query.get('title'), body: query.get('body'), bytes }));
      }
      if (!Object.hasOwn(deeds, path)) return send(404, { error: '없는 주소입니다.' });
      const text = (await body(request)).toString('utf8');
      return send(200, await deeds[path](text ? JSON.parse(text) : {}));
    } catch (error) {
      if (error instanceof DeskError) return send(400, { error: error.message });
      console.error(path, error?.code ?? '', error?.message ?? error);
      return send(500, { error: `하지 못했습니다 (${error?.code ?? error?.name ?? '오류'}).` });
    }
  };
}
