// SPDX-License-Identifier: AGPL-3.0-or-later
// The three jobs of db.py inside the local database (PGlite, a complete Postgres 17 without Docker).
//   build <out dir> <migrations dir> <list file> [platform] [<after.sql>]   applies the listed files in order, on an empty
//                                                             database with "platform" (else ''), and after them one file more
//   snap <data dir> <contract.sql> <functions.sql> <out> [<grants.sql>]      writes contract, policies, rights and function bodies as the CI job does
//   test <data dir> <result.json> <files...>                  runs pgTAP files; each is one transaction that rolls back
//   hours <data dir> <result.json> <moments> <files...>       the same, once with every call the first of its connection ("fresh"), then once
//                                                             for each moment (UTC, comma separated) it believes in
import { readFileSync, writeFileSync } from 'node:fs';
import { open, statements } from './db.mjs';
// PGlite starts with sequential scans switched off, which no server does: a plan or a time measured so says nothing about one.
// A statement may keep this much on disk for its sorts and joins, then it ends with an error: one without an end wrote 25 GB in
// eight minutes on 1 Jan 2027. It stands here because "discard all" before each test file takes every setting back.
const TEMP = process.env.DB_TEMP_LIMIT || '4GB';
const PATH = `set enable_seqscan = on; set search_path = "$user", public, extensions; set temp_file_limit = '${TEMP}';`;
const [, , job, dir, ...rest] = process.argv;
const db = await open(dir);
const lineAt = (text, position) => text.slice(0, Number(position) - 1).split('\n').length;
// 53400 is the limit on temporary files: its message names neither the statement nor what to do.
const tooMuch = (e, sql) => e.code === '53400' ? ` | the statement keeps more than ${TEMP} on disk, look for a join or a sort over far too many rows: ` + sql.replace(/--.*$/gm, '').trim().replace(/\s+/g, ' ').slice(0, 200) : '';
const where = (e) => (e.where ? ' | ' + String(e.where).split('\n').slice(0, 3).join(' | ').slice(0, 500) : '') + (e.hint ? ' | hint: ' + e.hint : '');
if (job === 'build') {
  const [tree, list, platform, after] = rest;
  if (platform) { await db.exec(readFileSync(new URL('./platform.sql', import.meta.url), 'utf8')); }
  else { await db.exec('drop extension if exists pgtap'); }
  await db.exec(PATH);
  for (const f of readFileSync(list, 'utf8').split('\n').filter(Boolean)) {
    const text = readFileSync(tree + '/' + f, 'utf8');
    try { await db.exec(text); } catch (e) {
      console.log('RED ' + f + (e.position ? ':' + lineAt(text, e.position) : '') + ': ' + e.code + ' ' + e.message + where(e)); process.exit(1);
    }
    await db.exec('rollback; reset role;' + PATH);
    try { await db.query('insert into supabase_migrations.schema_migrations (version, name) values ($1, $2)', [f.split('_')[0], f.replace(/^\d+_|\.sql$/g, '')]); }
    catch { console.log('RED ' + f + ': another migration has the number ' + f.split('_')[0] + '; take the lowest free one'); process.exit(1); }
  }
  if (after) await db.exec(readFileSync(after, 'utf8'));
  await db.exec('create extension if not exists pgtap with schema extensions; grant execute on all functions in schema extensions to anon, authenticated, service_role; ' +
    'grant select, insert, update, delete on all tables in schema extensions to anon, authenticated, service_role');
}
if (job === 'snap') {
  const [contractSql, functionsSql, out, grantsSql] = rest;
  await db.exec('drop extension if exists pgtap;' + PATH);
  const text = async (sql) => { const rows = []; for (const r of await db.exec(sql)) if (r.fields.length) for (const x of r.rows) rows.push(Object.values(x).map((v) => v === null ? '' : typeof v === 'object' ? JSON.stringify(v) : String(v)).join('|')); return rows.join('\n') + '\n'; };
  writeFileSync(out + '/contract', await text(readFileSync(contractSql, 'utf8')));
  writeFileSync(out + '/functions.json', await text(readFileSync(functionsSql, 'utf8')));
  writeFileSync(out + '/policies', await text("select schemaname || '.' || tablename || '.' || policyname from pg_policies where schemaname in ('public', 'storage') order by 1"));
  if (grantsSql) writeFileSync(out + '/grants', await text(readFileSync(grantsSql, 'utf8')));
}
// One pgTAP file: how many checks ran, how many it announced, which were red and what stopped it.
async function runFile(f, fresh = false) {
    const t0 = Date.now(); const said = []; const bare = []; let error = null;
    await db.exec('discard all').catch(() => {});
    await db.exec(PATH);
    const text = readFileSync(f, 'utf8');
    for (const s of statements(text)) {
      // The plan an earlier call left answers for a later one that would fail on a connection of its own.
      if (fresh) await db.exec('discard plans').catch(() => {});
      try {
        for (const r of await db.exec(s.sql)) for (const row of r.rows) {
          // pg_prove counts every line that begins with ok as a check, also the answer of a preparing step.
          const first = Object.values(row)[0];
          if (typeof first === 'string' && /^(not )?ok\b(?! \d)/m.test(first)) bare.push(s.line);
          for (const v of Object.values(row)) if (typeof v === 'string' && /^(ok |not ok |#|\d+\.\.\d+)/m.test(v)) said.push(v);
        }
      } catch (e) { error = 'line ' + (s.line + (e.position ? lineAt(s.sql.trimStart(), e.position) - 1 : 0)) + ': ' + e.code + ' ' + e.message + tooMuch(e, s.sql) + where(e); break; }
    }
    await db.exec('rollback').catch(() => {});
    const all = said.join('\n'); const plan = /^1\.\.(\d+)/m.exec(all);
    const bad = all.split(/^(?=ok |not ok )/m).filter((x) => x.startsWith('not ok') && !/# TODO/i.test(x)).map((x) => x.trim());
    for (const l of bare) bad.push(`line ${l}: answers with a bare ok, which CI counts as a check of its own: let the step say another word, or make it a check`);
    return { ran: (all.match(/^(not )?ok \d+/gm) ?? []).length, plan: plan ? Number(plan[1]) : null, bad, error, ms: Date.now() - t0 };
}
if (job === 'test') {
  const [out, ...files] = rest; const result = {};
  for (const f of files) { result[f] = await runFile(f); writeFileSync(out, JSON.stringify(result)); }
}
if (job === 'hours') {
  // Postgres asks Date.now() for its clock, so moving that one function moves now() and everything counted from it.
  const [out, moments, ...files] = rest; const result = {}; const now = Date.now;
  const said = () => writeFileSync(out, JSON.stringify(result));
  for (const f of files) { result[f] = { fresh: await runFile(f, true) }; said(); }
  for (const m of moments.split(',')) {
    const ahead = Date.parse(m) - now(); Date.now = () => now() + ahead;
    for (const f of files) { (result[f] ??= {})[m] = await runFile(f); said(); }
  }
}
await db.close(); process.exit(0);
