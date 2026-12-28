-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4930 (1187): the French till journal's signing keys and what an archive carries to verify a period alone. Two first
-- provisionings at once store one key; a replacement is asked for and keeps the old public key; the signer reads the
-- active key id with its private key, and a signature made with a replaced key is refused, the entry left to sign
-- again. An archive exported after a key replacement carries every public key with its rank and each entry the key that
-- signed it; one exported while its close waits for its signature says so; a close sealed before its bounds were stated
-- still archives a whole chain, and says it states none. Rolled back.
begin;
select plan(17);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.raised(p_sql text) returns text language plpgsql as $f$
declare d text;
begin
  execute p_sql;
  return 'none';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return sqlstate || coalesce(' ' || nullif(d, ''), '');
end
$f$;
create or replace function pg_temp.put(p_stream text, p_kind text, p_body jsonb, p_at timestamptz) returns bigint language plpgsql as $f$
declare v_last public.counter_journal_entries; v_pos bigint; v_prev text;
begin
  select * into v_last from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.stream = p_stream
   order by e.position desc limit 1;
  v_pos := coalesce(v_last.position, 0) + 1;
  v_prev := coalesce(v_last.hash, repeat('0', 64));
  insert into public.counter_journal_entries (workspace_id, stream, position, kind, body, previous_hash, hash, occurred_at)
  values (pg_temp.u(101), p_stream, v_pos, p_kind, p_body::text, v_prev, public.counter_journal_hash(v_pos, v_prev, p_kind, p_body::text), p_at);
  return v_pos;
end
$f$;
create or replace function pg_temp.sign_all(p_key uuid) returns void language plpgsql as $f$
begin
  perform public.counter_journal_sign_v1(e.id, repeat('A', 86) || '==', p_key) from public.counter_journal_entries e
   where e.workspace_id = pg_temp.u(101) and e.signature = '';
end
$f$;
create or replace function pg_temp.arch(p_close text) returns jsonb language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_journal_archive_v1(%L, %L)::text', pg_temp.u(101), p_close))::jsonb
$f$;
create or replace function pg_temp.faults(p_archive jsonb) returns bigint language sql immutable as $f$
  select count(*) from (
    select (e ->> 'position')::bigint pos, e ->> 'previous_hash' prev_hash, e ->> 'hash' hash, e ->> 'kind' kind, e ->> 'body' body,
           coalesce(lag((e ->> 'position')::bigint) over w, (p_archive #>> array['starts_at', e ->> 'stream', 'position'])::bigint, 0) want_pos,
           coalesce(lag(e ->> 'hash') over w, p_archive #>> array['starts_at', e ->> 'stream', 'hash'], repeat('0', 64)) want_hash
      from jsonb_array_elements(p_archive -> 'entries') with ordinality a(e, n)
    window w as (partition by e ->> 'stream' order by n)) x
   where x.pos <> x.want_pos + 1 or x.prev_hash <> x.want_hash
      or x.hash <> public.counter_journal_hash(x.pos, x.prev_hash, x.kind, x.body)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ckey-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Clés', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}',
   '{"admin": ["viewFinances"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
select set_config('t.t', 'till:' || pg_temp.u(901), false);
select set_config('t.k1pub', 'BC3LUNTLpzOrGzdbLxfR6f4eGMDzPx8F+86jSAJfn4p6ZluKzoHbep1nkyMP+ySGpSRttF7Au0al4Jg4QFGjTiU=', false);
select set_config('t.k2pub', 'BAAAUNTLpzOrGzdbLxfR6f4eGMDzPx8F+86jSAJfn4p6ZluKzoHbep1nkyMP+ySGpSRttF7Au0al4Jg4QFGjTiU=', false);
select set_config('t.k3pub', 'BBBBUNTLpzOrGzdbLxfR6f4eGMDzPx8F+86jSAJfn4p6ZluKzoHbep1nkyMP+ySGpSRttF7Au0al4Jg4QFGjTiU=', false);

-- ── the first key, stored once ──
select set_config('t.k1', public.counter_journal_key_store_v1(pg_temp.u(101), current_setting('t.k1pub'), 'private-1')::text, false);
select is(public.counter_journal_key_store_v1(pg_temp.u(101), current_setting('t.k2pub'), 'private-2')::text, current_setting('t.k1'),
  'a second first provisioning is answered with the key stored first');
select is((select count(*) from public.counter_journal_keys k where k.workspace_id = pg_temp.u(101)), 1::bigint, 'and stores no second key');
select is(public.counter_journal_signing_key_v1(pg_temp.u(101)),
  jsonb_build_object('key_id', current_setting('t.k1')::uuid, 'private_key', 'private-1'),
  'the signer reads the active key id with the private key that goes with it');

-- ── entries signed under the first key, then a replacement ──
do $d$ begin
  perform pg_temp.put(current_setting('t.t'), 'till_opened', '{}', '2025-03-02 08:00+01');
  perform pg_temp.put(current_setting('t.t'), 'receipt', '{"currency": "EUR", "total_minor": 1000}', '2025-03-03 10:00+01');
  perform pg_temp.sign_all(current_setting('t.k1')::uuid);
end $d$;
select set_config('t.k3', public.counter_journal_key_store_v1(pg_temp.u(101), current_setting('t.k3pub'), 'private-3', true)::text, false);
select is((select string_agg(case when k.retired_at is null then 'active' else 'retired' end, ',' order by k.created_at, k.id)
             from public.counter_journal_keys k where k.workspace_id = pg_temp.u(101)),
  'retired,active', 'a replacement is asked for: the old key retires and stays');
select is(public.counter_journal_private_key_v1(pg_temp.u(101)), 'private-3', 'the private key is the new one');
do $d$ begin perform pg_temp.put(current_setting('t.t'), 'receipt', '{"currency": "EUR", "total_minor": 500}', '2025-03-04 10:00+01'); end $d$;
select is(pg_temp.raised(format('select public.counter_journal_sign_v1(%L, %L, %L)',
    (select e.id from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.signature = ''), repeat('A', 86) || '==',
    current_setting('t.k1'))),
  'DKL17 {"reason": "key_replaced"}', 'a signature made with the replaced key is refused');
select is((select count(*) from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.signature = ''), 1::bigint,
  'and the entry still waits for its signature');
select pg_temp.sign_all(current_setting('t.k3')::uuid);

-- ── a close waiting for its signature, then signed: the archive after the replacement ──
select set_config('t.mar', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_period_close_v1(%L, %L, %L, %L)::text',
  pg_temp.u(101), pg_temp.u(7001), 'month', '2025-03')), 'entry_id'), false);
select is((select e ->> 'signature' from jsonb_array_elements(pg_temp.arch(current_setting('t.mar')) -> 'entries') e where e ->> 'kind' = 'month_close'),
  '', 'an archive exported while its close waits for its signature carries the close unsigned');
select pg_temp.sign_all(current_setting('t.k3')::uuid);
select set_config('t.a', pg_temp.arch(current_setting('t.mar'))::text, false);
select is((select string_agg((k ->> 'version') || ':' || (k ->> 'public_key' = current_setting('t.k1pub') or k ->> 'public_key' = current_setting('t.k3pub'))::text
                             || ':' || (k ->> 'retired_at' is null)::text, ',' order by (k ->> 'version')::int)
             from jsonb_array_elements(current_setting('t.a')::jsonb -> 'keys') k),
  '1:true:false,2:true:true', 'after a replacement the archive carries every public key with its rank');
select is((select string_agg(k ->> 'fingerprint', ',' order by (k ->> 'version')::int) from jsonb_array_elements(current_setting('t.a')::jsonb -> 'keys') k),
  (select string_agg(encode(extensions.digest(decode(p, 'base64'), 'sha256'), 'hex'), ',' order by o) from unnest(array[current_setting('t.k1pub'), current_setting('t.k3pub')]) with ordinality u(p, o)),
  'each with the fingerprint of its bytes');
select is((select string_agg(case e ->> 'key_id' when current_setting('t.k1') then 'k1' when current_setting('t.k3') then 'k3' else '?' end, ',' order by n)
             from jsonb_array_elements(current_setting('t.a')::jsonb -> 'entries') with ordinality a(e, n)),
  'k3,k1,k1,k3', 'each entry names the key that signed it: the old one before the replacement, the new one after');
select is((current_setting('t.a')::jsonb ->> 'states_bounds') || ':' || (current_setting('t.a')::jsonb ->> 'format') || ':'
          || (current_setting('t.a')::jsonb #>> '{close,position}'),
  'true:2:1', 'a new close states its bounds, and the archive names the close it ends with');
select is(pg_temp.faults(current_setting('t.a')::jsonb), 0::bigint, 'and its chain is whole');

-- ── a close sealed before the bounds were stated ──
do $d$
declare v_pos bigint;
begin
  perform pg_temp.put(current_setting('t.t'), 'receipt', '{"currency": "EUR", "total_minor": 300}', '2025-04-03 10:00+02');
  perform pg_temp.put('business', 'parameter_changed', '{"setting": "counter.blind_count"}', '2025-05-02 10:00+02');
  v_pos := pg_temp.put('business', 'month_close',
    '{"period": "2025-04", "from": "2025-04-01", "to": "2025-05-01", "period_totals": [], "grand_totals": [], "heads": {}}', '2025-05-05 10:00+02');
  perform set_config('t.old', (select e.id::text from public.counter_journal_entries e
                                where e.workspace_id = pg_temp.u(101) and e.stream = 'business' and e.position = v_pos), false);
end $d$;
select set_config('t.o', pg_temp.arch(current_setting('t.old'))::text, false);
select is((current_setting('t.o')::jsonb ->> 'states_bounds') || ':'
          || (select string_agg((e ->> 'position') || case when (e ->> 'proof')::boolean then '*' else '' end, ',' order by n)
                from jsonb_array_elements(current_setting('t.o')::jsonb -> 'entries') with ordinality a(e, n)),
  'false:1*,2*,3,4', 'an earlier close is read from its dates: it states no bounds, and its archive still reaches it through the proof');
select is(pg_temp.faults(current_setting('t.o')::jsonb), 0::bigint, 'with a whole chain, nothing re-signed');

-- ── a setting that is changed in place is journalled as one that is set (1485) ──
create or replace function pg_temp.settings_entries() returns bigint language sql as $f$
  select count(*) from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.kind = 'parameter_changed'
$f$;
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.blind_count', 'true'::jsonb);
select set_config('t.n', pg_temp.settings_entries()::text, false);
update public.setting_values set value = 'false'::jsonb where workspace_id = pg_temp.u(101) and key = 'counter.blind_count';
select is(pg_temp.settings_entries(), current_setting('t.n')::bigint + 1, 'another value writes one entry');
update public.setting_values set value = 'false'::jsonb where workspace_id = pg_temp.u(101) and key = 'counter.blind_count';
select is(pg_temp.settings_entries(), current_setting('t.n')::bigint + 1, 'the same value again writes none');

select * from finish();
rollback;
