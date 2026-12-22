// SPDX-License-Identifier: AGPL-3.0-or-later
// Shared parts: opens the local database and cuts a SQL file into statements.
import { pathToFileURL } from 'node:url';
import { PGlite } from './pglite/dist/index.js';
import { pgcrypto } from './pglite/dist/contrib/pgcrypto.js';
import { btree_gist } from './pglite/dist/contrib/btree_gist.js';
import { uuid_ossp } from './pglite/dist/contrib/uuid_ossp.js';
import { pgtap } from './pglite/dist/pgtap/index.js';
// pg_cron and pg_net are not in PGlite; db.py packs the stand-ins of pg/extension into this archive.
const platform = { name: 'platform', setup: async () => ({ bundlePath: pathToFileURL(process.env.PLATFORM_EXT) }) };
export const open = (dataDir) => PGlite.create({ dataDir, relaxedDurability: true, extensions: { pgcrypto, btree_gist, uuid_ossp, pgtap, platform } });
/** The statements of [text] with the line each one starts on: quotes, comments and dollar bodies stay whole. */
export function statements(text) {
  const out = []; let from = 0, i = 0, line = 1, start = 1, seen = false;
  const n = text.length;
  while (i < n) {
    const c = text[i];
    if (c === '\n') { line++; i++; continue; }
    if (text.startsWith('--', i)) { const j = text.indexOf('\n', i); i = j < 0 ? n : j; continue; }
    if (text.startsWith('/*', i)) { const j = text.indexOf('*/', i); const e = j < 0 ? n : j + 2; line += text.slice(i, e).split('\n').length - 1; i = e; continue; }
    if (!seen && !/\s/.test(c)) { seen = true; start = line; }
    if (c === "'" || c === '"') {
      const esc = c === "'" && /[eE]/.test(text[i - 1] ?? '') && !/[A-Za-z0-9_]/.test(text[i - 2] ?? ' ');
      let j = i + 1;
      for (;;) { if (j >= n) break; if (esc && text[j] === '\\') { j += 2; continue; } if (text[j] === c) { if (text[j + 1] === c) { j += 2; continue; } break; } if (text[j] === '\n') line++; j++; }
      i = j + 1; continue;
    }
    if (c === '$' && !/[A-Za-z0-9_]/.test(text[i - 1] ?? ' ')) {
      const m = /^\$([A-Za-z_][A-Za-z0-9_]*)?\$/.exec(text.slice(i, i + 80));
      if (m) { const j = text.indexOf(m[0], i + m[0].length); const e = j < 0 ? n : j + m[0].length; line += text.slice(i, e).split('\n').length - 1; i = e; continue; }
    }
    if (c === ';') { if (seen) out.push({ sql: text.slice(from, i + 1), line: start }); from = i + 1; seen = false; }
    i++;
  }
  if (seen) out.push({ sql: text.slice(from), line: start });
  return out;
}
