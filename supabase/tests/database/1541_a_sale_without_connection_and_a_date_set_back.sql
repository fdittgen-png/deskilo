-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1541: a sale made at the till without a connection comes in after the date of its test business was set back. It keeps the moment it
-- was made at and belongs to the session it was made in. A business that never had a chosen date refuses a moment that cannot be. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15420000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- one call as the owner of both
create function pg_temp.says(p_sql text) returns jsonb language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin execute p_sql into v; exception when others then v := to_jsonb('ERR ' || sqlstate || ' ' || sqlerrm)::text; end;
  perform set_config('request.jwt.claims', '', true);
  return v::jsonb;
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'offline-back@example.test', '', now(), now(), now());
-- 1 stands on a chosen date, 2 never had one
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
select pg_temp.u(100 + w), 'Offline ' || w, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
  '{"systemDate": true, "services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterOfflineCash": true}' from generate_series(1, 2) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) select pg_temp.u(200 + w), pg_temp.u(100 + w), pg_temp.u(1), true, true, 'active' from generate_series(1, 2) w;
insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key) select pg_temp.u(100 + w), 'Standard', 20, 'S', true, 'standard' from generate_series(1, 2) w;
insert into public.services (id, workspace_id, name, price_cents, active) select pg_temp.u(900 + w), pg_temp.u(100 + w), 'Synthetic bread', 120, true from generate_series(1, 2) w;
insert into public.setting_values (scope, workspace_id, key, value, valid_from) select 'workspace', pg_temp.u(100 + w), 'counter.fiscal_obligation', '"none"', '2020-01-01' from generate_series(1, 2) w;
create function pg_temp.stands(p_local timestamp) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  insert into public.workspace_clocks as c (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(101), p_local at time zone 'Europe/Paris', p_local at time zone 'Europe/Paris', pg_temp.u(1))
    on conflict (workspace_id) do update set chosen_at = excluded.chosen_at, stands_at = excluded.stands_at, set_at = clock_timestamp();
  perform set_config('deskilo.clock', '', true), set_config('request.jwt.claims', '', true);
end $f$;
create function pg_temp.opens(w int) returns void language sql as $f$
  select set_config('t.till' || w, pg_temp.says(format('select public.counter_till_save_v1(%L, gen_random_uuid(), null, ''Till'', null, true)::text', pg_temp.u(100 + w))) ->> 'till_id', true);
  select set_config('t.s' || w, pg_temp.says(format('select public.counter_session_open_v1(%L, gen_random_uuid(), %L, 5000, null)::text', pg_temp.u(100 + w), current_setting('t.till' || w))) ->> 'session_id', true);
$f$;
-- the packet of one sale: its number in the session, since when there was no connection, and when it was made
create function pg_temp.sends(w int, p_seq int, p_since timestamptz, p_at timestamptz) returns jsonb language sql as $f$
  select coalesce(v #> '{results,0}', v) from pg_temp.says(format('select public.counter_offline_sync_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(100 + w), current_setting('t.s' || w), p_since,
    jsonb_build_array(jsonb_build_object('seq', p_seq, 'request_id', pg_temp.u(1000 * w + p_seq), 'occurred_at', p_at, 'cash_given_minor', 200, 'change_minor', 80,
      'body', jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(900 + w), 'quantity', '1', 'unit_price', '1.20'))))))) v
$f$;

select pg_temp.stands('2031-03-10T14:00');
select pg_temp.opens(w) from generate_series(1, 2) w;
-- ── the date goes three days back, then the sale of 14:10 comes in ──
select pg_temp.stands('2031-03-07T15:00');
select is(pg_temp.sends(1, 1, '2031-03-10 14:05+01', '2031-03-10 14:10+01') - 'receipt_id' - 'request_id' - 'number', '{"seq": 1, "state": "accepted", "reason": null, "replayed": false}', 'the sale is taken although the date of the business was set back');
select is(pg_temp.sends(1, 1, '2031-03-10 14:05+01', '2031-03-10 14:10+01') ->> 'replayed', 'true', 'the same packet again answers what it answered');
select is((select string_agg(o.state || ' ' || (o.occurred_at at time zone 'Europe/Paris') || ' ' || (r.till_session_id = current_setting('t.s1')::uuid), ', ') from public.counter_offline_sales o join public.counter_receipts r on r.id = o.receipt_id where o.workspace_id = pg_temp.u(101)),
  'accepted 2031-03-10 14:10:00 true', 'it is there once, with its own moment, in the session it was made in');
select is(pg_temp.sends(1, 2, '2031-03-06 09:00+01', '2031-03-06 09:10+01') ->> 'state', 'accepted', 'nor is it held against a sale that its session was opened on a later day');
-- ── a business that never had a chosen date ──
select is(pg_temp.sends(2, 1, now(), now() + interval '10 minutes') ->> 'reason', 'clock', 'in real time a sale of the time to come is refused as before');
select is(pg_temp.sends(2, 2, now() - interval '3 days', now() - interval '3 days') ->> 'reason', 'before_session', 'and one from before its session');
-- ── the day of the till ──
select pg_temp.stands('2031-03-10T18:00');
select ok(jsonb_typeof(pg_temp.says(format('select public.counter_session_close_v1(%L, gen_random_uuid(), %L, %s, null, null, 0)::text', pg_temp.u(100 + w), current_setting('t.s' || w), 5240))) = 'object', 'the drawer of business ' || w || ' is counted') from generate_series(1, 2) w;
select is((select expected_minor::text || ' ' || counted_minor from public.counter_till_sessions where id = current_setting('t.s1')::uuid), '5240 5240', 'the money of both sales is in the drawer of their session');
select is(jsonb_typeof(pg_temp.says(format('select public.counter_day_close_v1(%L, gen_random_uuid(), null, ''2031-03-10'')::text', pg_temp.u(101)))), 'object', 'the day of the session is closed');
select is((select d.report #>> '{receipts,count}' from public.counter_day_closes d where d.workspace_id = pg_temp.u(101)), '2', 'and counts both sales: a day of the till takes its sales by their sessions');
-- ── a day that was closed in between ──
select is(pg_temp.sends(1, 3, '2031-03-10 14:05+01', '2031-03-10 14:20+01') #>> '{}', 'ERR DKL12 open the till first', 'after its session was closed a sale is not taken any more, on a chosen date');
select is(pg_temp.sends(2, 3, now(), now()) #>> '{}', 'ERR DKL12 open the till first', 'as in real time');
select is((select count(*)::int from public.counter_receipts where workspace_id = pg_temp.u(101)), 2, 'and the closed day stays as it was counted');
select * from finish();
rollback;
