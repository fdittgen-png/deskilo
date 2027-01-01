-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order, a quote, a draft of an invoice, a member, a reminder, a request and a notice, each pressed again after a lost
-- answer: one for one request id, two for two. The same id with other content, or of another person, is refused; whoever may
-- not is refused before the id is looked up; an app that sends no id goes on as before, and where the same request still waits
-- for a decision it is told so. What is compared is every table of the business, not the answer alone. Rolled back.
begin;
select plan(34);
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00005848' || lpad(n::text, 4, '0'))::uuid; $$;
-- p_sql as user n: its answer as text, or 'ERR <sqlstate>' and the detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- how many rows of the business each table holds: what any act leaves behind, a notice as well as a posting
create function pg_temp.rows() returns jsonb language plpgsql as $f$
declare t text; n bigint; v jsonb := '{}';
begin
  for t in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' order by 1 loop
    execute format('select count(*) from public.%I where workspace_id = $1', t) into n using pg_temp.u(100);
    if n > 0 then v := v || jsonb_build_object(t, n); end if;
  end loop;
  return v;
end $f$;
-- the tables of [p_after] that hold another number of rows than in [p_before], with the difference
create function pg_temp.added(p_before jsonb, p_after jsonb) returns text language sql immutable as $f$
  select coalesce(string_agg(k || ' ' || to_char(coalesce((p_after ->> k)::int, 0) - coalesce((p_before ->> k)::int, 0), 'SGFM990'), ', ' order by k collate "C"), 'nothing')
    from (select jsonb_object_keys(p_before || p_after) as k) t where p_after ->> k is distinct from p_before ->> k
$f$;
-- one command as user n, kept with what it added under [p_key]
create function pg_temp.act(p_key text, n int, p_call text) returns void language plpgsql as $f$
declare b jsonb := pg_temp.rows();
begin
  perform set_config('t.' || p_key, pg_temp.run_as(n, 'select (' || p_call || ')::text'), true);
  perform set_config('t.' || p_key || '_added', pg_temp.added(b, pg_temp.rows()), true);
end $f$;
create function pg_temp.got(p_key text) returns text language sql stable as $f$ select current_setting('t.' || p_key) $f$;
create function pg_temp.added_by(p_key text) returns text language sql stable as $f$ select current_setting('t.' || p_key || '_added') $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'press' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
values (pg_temp.u(100), 'Second press', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
 '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "placeBooking": true, "customerQuotes": true, "salesOrders": true, "billingCustomers": true, "managedProfiles": true, "usageRecords": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at, overage_policy) values
 (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, '2026-01-01', 'package'), (pg_temp.u(203), pg_temp.u(100), pg_temp.u(3), true, true, '2026-01-01', 'package');
insert into public.members (id, workspace_id, user_id, subscription_pct, joined_at, customer_capacity) values
 (pg_temp.u(202), pg_temp.u(100), pg_temp.u(2), 50, '2026-01-01', 'consumer'), (pg_temp.u(204), pg_temp.u(100), pg_temp.u(4), 50, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
delete from public.validation_policies where workspace_id = pg_temp.u(100);
-- [p_call] with %s where the request id goes: pressed twice under one id, sent with another content, by somebody else and by
-- somebody who may not, and then once more under an id of its own; each kept under [p_key]
create function pg_temp.pressed(p_key text, p_id int, p_call text, p_other text, p_again text default null) returns void language plpgsql as $f$
declare v_id text := quote_literal(pg_temp.u(p_id)); v_next text := quote_literal(pg_temp.u(p_id + 1));
begin
  perform pg_temp.act(p_key || '1', 1, replace(p_call, '$id', v_id));
  perform pg_temp.act(p_key || '2', 1, replace(p_call, '$id', v_id));
  perform pg_temp.act(p_key || '3', 1, replace(p_other, '$id', v_id));
  perform pg_temp.act(p_key || '4', 3, replace(p_call, '$id', v_id));
  perform pg_temp.act(p_key || '5', 2, replace(p_call, '$id', v_id));
  perform pg_temp.act(p_key || '6', 1, replace(coalesce(p_again, p_call), '$id', v_next));
end $f$;
-- what became of them, in one line: what the first added, the second, the third to the fifth refused, and the sixth
create function pg_temp.story(p_key text) returns text language sql as $f$
  select concat_ws(' | ',
    case when left(pg_temp.got(p_key || '1'), 3) = 'ERR' then pg_temp.got(p_key || '1') when pg_temp.added_by(p_key || '1') = 'nothing' then 'the first did nothing' else 'once' end,
    case when pg_temp.got(p_key || '2') like '{%' and (pg_temp.got(p_key || '2')::jsonb - 'replayed') = pg_temp.got(p_key || '1')::jsonb then 'same answer'
         when pg_temp.got(p_key || '2') = pg_temp.got(p_key || '1') then 'same answer' else pg_temp.got(p_key || '2') end || ', adds ' || pg_temp.added_by(p_key || '2'),
    left(pg_temp.got(p_key || '3'), 9) || ' ' || left(pg_temp.got(p_key || '4'), 9) || ', adding ' || pg_temp.added_by(p_key || '3') || ' and ' || pg_temp.added_by(p_key || '4'),
    case when left(pg_temp.got(p_key || '5'), 3) = 'ERR' and pg_temp.added_by(p_key || '5') = 'nothing' then 'not for a member' else pg_temp.got(p_key || '5') end,
    case when left(pg_temp.got(p_key || '6'), 3) = 'ERR' then pg_temp.got(p_key || '6') when pg_temp.added_by(p_key || '6') = pg_temp.added_by(p_key || '1') then 'a second as the first' else pg_temp.added_by(p_key || '6') || ' instead of ' || pg_temp.added_by(p_key || '1') end)
$f$;
create function pg_temp.as_wanted() returns text language sql immutable as $f$
  select 'once | same answer, adds nothing | ERR DKG30 ERR DKG30, adding nothing and nothing | not for a member | a second as the first'::text $f$;
create function pg_temp.lines(p_price text) returns text language sql immutable as $f$
  select quote_literal(jsonb_build_array(jsonb_build_object('description', 'Consulting', 'quantity', '1', 'unit_price', p_price, 'basis', 'net', 'supply', 'general',
    'base_quantity', '1', 'unit', jsonb_build_object('code', 'hour', 'label', 'h', 'un_ece_code', 'HUR')))::text) $f$;
-- the numbering of a new kind comes with the first one, so each kind has one before it is counted
create function pg_temp.order_of(p_price text, p_id text, p_order text default 'null', p_version text default 'null') returns text language sql immutable as $f$
  select format('public.save_customer_order_draft_v1(%L, %s, %s, %L, null, null, ''PO 1'', '''', %s, p_request_id => %s)', pg_temp.u(100), p_order, p_version, pg_temp.u(202), pg_temp.lines(p_price), p_id) $f$;
create function pg_temp.quote_of(p_price text, p_id text, p_quote text default 'null', p_version text default 'null') returns text language sql immutable as $f$
  select format('public.save_customer_quote_draft_v1(%L, %s, %s, %L, null, null, '''', '''', '''', %s, p_request_id => %s)', pg_temp.u(100), p_quote, p_version, pg_temp.u(202), pg_temp.lines(p_price), p_id) $f$;
create function pg_temp.draft_of(p_price text, p_id text, p_draft text default 'null', p_revision text default 'null') returns text language sql immutable as $f$
  select format('public.save_standalone_invoice_draft_v1(%L, %s, %s, %L, ''2026-12-01'', ''2026-12-31'', '''', '''', %s, p_request_id => %s)', pg_temp.u(100), p_draft, p_revision, pg_temp.u(202), pg_temp.lines(p_price), p_id) $f$;
do $d$ begin perform pg_temp.act('o0', 1, pg_temp.order_of('10', 'null')); perform pg_temp.act('k0', 1, pg_temp.quote_of('10', 'null'));
 perform pg_temp.act('m0', 1, format('public.create_managed_member(%L, ''{"first_name": "Zoe"}'')', pg_temp.u(100))); end $d$;

-- ── an order ──
do $d$ begin perform pg_temp.pressed('o', 910, pg_temp.order_of('100', '$id'), pg_temp.order_of('200', '$id')); end $d$;
select is(pg_temp.story('o'), pg_temp.as_wanted(), 'a new order');
do $d$ begin
 perform pg_temp.act('o7', 1, pg_temp.order_of('120', quote_literal(pg_temp.u(910)), quote_literal(pg_temp.got('o1')::jsonb ->> 'order_id'), '1'));
 perform pg_temp.act('o8', 1, pg_temp.order_of('100', 'null')); perform pg_temp.act('o9', 1, pg_temp.order_of('100', 'null')); end $d$;
select is(pg_temp.got('o7')::jsonb ->> 'version', '2', 'an order that has its own id is saved by its version, whatever request id comes with it');
select is(array[pg_temp.added_by('o8'), pg_temp.added_by('o9')], array[replace(pg_temp.added_by('o1'), 'command_request +1, ', ''), replace(pg_temp.added_by('o1'), 'command_request +1, ', '')], 'without an id each save without an order is a new order, as before');

-- ── a quote ──
do $d$ begin perform pg_temp.pressed('k', 920, pg_temp.quote_of('100', '$id'), pg_temp.quote_of('200', '$id')); end $d$;
select is(pg_temp.story('k'), pg_temp.as_wanted(), 'a new quote');
do $d$ begin perform pg_temp.act('k7', 1, pg_temp.quote_of('120', quote_literal(pg_temp.u(920)), quote_literal(pg_temp.got('k1')::jsonb ->> 'quote_id'), '1')); end $d$;
select is(pg_temp.got('k7')::jsonb ->> 'version', '2', 'a saved quote goes by its version');

-- ── a draft of an invoice ──
do $d$ begin perform pg_temp.pressed('d', 930, pg_temp.draft_of('100', '$id'), pg_temp.draft_of('200', '$id')); end $d$;
select is(pg_temp.story('d'), pg_temp.as_wanted(), 'a new draft of an invoice');
do $d$ begin
 perform pg_temp.act('d7', 1, pg_temp.draft_of('120', quote_literal(pg_temp.u(930)), quote_literal(pg_temp.got('d1')::jsonb ->> 'draft_id'), pg_temp.got('d1')::jsonb ->> 'revision'));
 perform pg_temp.act('d8', 1, pg_temp.draft_of('100', quote_literal(pg_temp.u(930)))); end $d$;
select is((pg_temp.got('d7')::jsonb ->> 'revision')::int, (pg_temp.got('d1')::jsonb ->> 'revision')::int + 1, 'a saved draft goes by its revision');
select is(array[pg_temp.got('d8')::jsonb ->> 'draft_id', pg_temp.got('d8')::jsonb ->> 'revision'], array[pg_temp.got('d1')::jsonb ->> 'draft_id', pg_temp.got('d7')::jsonb ->> 'revision'],
  'the lost answer asked for after the draft was changed names it as it stands now');

-- ── a member ──
create function pg_temp.member_of(p_name text, p_id text) returns text language sql immutable as $f$
  select format('public.create_managed_member(%L, %L, ''{}'', 50, p_request_id => %s)', pg_temp.u(100), jsonb_build_object('first_name', p_name), p_id) $f$;
do $d$ begin perform pg_temp.pressed('m', 940, pg_temp.member_of('Ada', '$id'), pg_temp.member_of('Bea', '$id')); end $d$;
select is(pg_temp.story('m'), pg_temp.as_wanted(), 'a member');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(100) and managed_name = 'Ada'), 2, 'two ids are two members of the same name');

-- ── a reminder ──
create function pg_temp.inv(p_n int) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on, issued_at)
  select pg_temp.u(p_n), w.id, pg_temp.u(202), pg_temp.u(201), 'N-' || p_n, 'Course', '[]'::jsonb, 20000, 'EUR', 'Payer', 'Second press', 'Owner', 'sig', null, 'full', 'standalone',
   public.workspace_today(w.id) - 60, public.workspace_today(w.id) - 40, now() - interval '60 days' from public.workspaces w where w.id = pg_temp.u(100)
$f$;
do $d$ begin perform pg_temp.inv(n) from generate_series(401, 406) n; end $d$;
create function pg_temp.remind(p_n int, p_id text) returns text language sql immutable as $f$ select format('public.record_invoice_reminder(%L, p_request_id => %s)', pg_temp.u(p_n), p_id) $f$;
do $d$ begin perform pg_temp.pressed('r', 950, pg_temp.remind(401, '$id'), pg_temp.remind(402, '$id')); end $d$;
select is(pg_temp.story('r'), pg_temp.as_wanted(), 'a reminder');
select is((select string_agg(level::text, ', ' order by level) from public.invoice_reminders where invoice_id = pg_temp.u(401)), '1, 2', 'the second one on purpose is the second level; the repeat is none');

-- ── an invoice taken back, and a month invoiced, where nobody else is asked ──
create function pg_temp.void_of(p_n int, p_id text, p_why text default 'wrong') returns text language sql immutable as $f$ select format('public.request_invoice_void(%L, %L, p_request_id => %s)', pg_temp.u(p_n), p_why, p_id) $f$;
do $d$ begin
 perform pg_temp.act('v1', 1, pg_temp.void_of(403, quote_literal(pg_temp.u(960)))); perform pg_temp.act('v2', 1, pg_temp.void_of(403, quote_literal(pg_temp.u(960))));
 perform pg_temp.act('v3', 1, pg_temp.void_of(404, quote_literal(pg_temp.u(960)))); perform pg_temp.act('v4', 1, format('public.request_invoice_void_v1(%L, %L, ''wrong'')', pg_temp.u(403), pg_temp.u(960)));
 perform pg_temp.act('v5', 2, pg_temp.void_of(403, quote_literal(pg_temp.u(960)))); end $d$;
select is(array[pg_temp.got('v1')::jsonb ->> 'pending', pg_temp.got('v2')::jsonb ->> 'pending', pg_temp.added_by('v2')], array['false', 'false', 'nothing'], 'an invoice is voided once and the repeat is told so');
select is(array[pg_temp.got('v3'), pg_temp.added_by('v3')], array['ERR DKG30', 'nothing'], 'the id of another invoice is refused');
select is(array[pg_temp.got('v4')::jsonb ->> 'replayed', pg_temp.added_by('v4'), pg_temp.got('v5')], array['true', 'nothing', 'ERR DKN01'], 'the id is one request by whichever of the two functions it is sent, and not for a member');

-- ── what waits for a second person ──
insert into public.validation_policies (workspace_id, event_type)
select pg_temp.u(100), t from unnest(array['invoice_void', 'invoice_issue', 'subscription_change', 'role_change', 'usage_record_delete']) t;
insert into public.usage_records (id, workspace_id, member_id, counted_minutes, reserved_minutes, period, reserved_from, reserved_to)
select pg_temp.u(n), pg_temp.u(100), pg_temp.u(202), 60, 60, '2026-12', '2026-12-10 09:00+01', '2026-12-10 10:00+01' from generate_series(611, 613) n;
create function pg_temp.role_of(p_admin boolean, p_id text, p_who int default 202) returns text language sql immutable as $f$
  select format('public.request_role_change(%L, %L, %L, p_request_id => %s)', pg_temp.u(100), pg_temp.u(p_who), p_admin, p_id) $f$;
create function pg_temp.share_of(p_pct int, p_id text) returns text language sql immutable as $f$ select format('public.request_subscription_change(%L, %s, p_request_id => %s)', pg_temp.u(204), p_pct, p_id) $f$;
create function pg_temp.use_out(p_n int, p_id text) returns text language sql immutable as $f$ select format('public.request_usage_record_delete(%L, ''twice'', p_request_id => %s)', pg_temp.u(p_n), p_id) $f$;
create function pg_temp.month_of(p_month text, p_id text) returns text language sql immutable as $f$
  select format('public.request_invoice_issue(%L, %L, %L, p_allow_zero => true, p_request_id => %s)', pg_temp.u(100), pg_temp.u(202), p_month, p_id) $f$;
do $d$ begin
 perform pg_temp.pressed('w', 970, pg_temp.void_of(405, '$id'), pg_temp.void_of(406, '$id'));
 perform pg_temp.pressed('i', 972, pg_temp.month_of('2026-11', '$id'), pg_temp.month_of('2026-10', '$id'));
 perform pg_temp.pressed('x', 974, pg_temp.role_of(true, '$id'), pg_temp.role_of(true, '$id', 204));
 perform pg_temp.pressed('s', 976, pg_temp.share_of(80, '$id'), pg_temp.share_of(90, '$id'));
 perform pg_temp.pressed('u', 978, pg_temp.use_out(611, '$id'), pg_temp.use_out(612, '$id'));
end $d$;
-- the two that are kept with the money are kept for each person: another one's same id is another request, as it was
select is(pg_temp.added_by('w2') || ', ' || pg_temp.got('w3') || ', ' || left(pg_temp.got('w5'), 9), 'nothing, ERR DKG30, ERR DKN01', 'an invoice to be voided waits once for one id');
select is(pg_temp.added_by('i2') || ', ' || pg_temp.got('i3') || ', ' || left(pg_temp.got('i5'), 9), 'nothing, ERR DKG30, ERR DKN01', 'and a month to be invoiced too');
select is(array[pg_temp.got('w2')::jsonb ->> 'event_id', pg_temp.got('i2')::jsonb ->> 'event_id'], array[pg_temp.got('w1')::jsonb ->> 'event_id', pg_temp.got('i1')::jsonb ->> 'event_id'], 'both name the request of the first press');
select is(pg_temp.story('x'), pg_temp.as_wanted(), 'another role');
select is(pg_temp.story('s'), pg_temp.as_wanted(), 'another subscription');
select is(pg_temp.story('u'), pg_temp.as_wanted(), 'a record of use to be taken out');
-- an app that sends no id: the request that waits tells the repeat
do $d$ begin
 perform pg_temp.act('n1', 1, pg_temp.void_of(405, 'null')); perform pg_temp.act('n2', 1, pg_temp.month_of('2026-11', 'null')); perform pg_temp.act('n3', 1, pg_temp.role_of(true, 'null'));
 perform pg_temp.act('n4', 1, pg_temp.share_of(80, 'null')); perform pg_temp.act('n5', 1, pg_temp.use_out(611, 'null'));
 perform pg_temp.act('n6', 1, pg_temp.void_of(405, 'null', 'another reason')); perform pg_temp.act('n7', 1, pg_temp.month_of('2026-09', 'null')); perform pg_temp.act('n8', 1, pg_temp.role_of(true, 'null', 204));
 perform pg_temp.act('n9', 1, pg_temp.share_of(70, 'null')); perform pg_temp.act('n10', 1, pg_temp.use_out(613, 'null')); end $d$;
select is((select string_agg(left(pg_temp.got('n' || n), 38), ', ' order by n) from generate_series(1, 5) n), repeat('ERR DK409 {"reason": "already_waiting", ', 4) || 'ERR DK409 {"reason": "already_waiting"',
  'without an id the same request is refused while it waits, and the refusal names it');
select is((select string_agg(pg_temp.added_by('n' || n), ', ') from generate_series(1, 5) n), 'nothing, nothing, nothing, nothing, nothing', 'and nothing is filed');
select is((select count(*)::int from generate_series(6, 10) n where left(pg_temp.got('n' || n), 3) <> 'ERR' and pg_temp.added_by('n' || n) <> 'nothing'), 5, 'another content, member, month or record is another request');
-- decided, and asked for again after that
do $d$ declare v text; begin
 v := pg_temp.run_as(3, format('select public.respond_to_event(%L, true)::text', pg_temp.got('x1')));
 if v like 'ERR%' then raise exception 'the role is not decided: %', v; end if;
 perform pg_temp.act('x7', 1, pg_temp.role_of(true, quote_literal(pg_temp.u(974)))); end $d$;
select is(array[pg_temp.got('x7'), pg_temp.added_by('x7'), (select is_admin::text from public.members where id = pg_temp.u(202))], array[pg_temp.got('x1'), 'nothing', 'true'],
  'the lost answer asked for after the decision is still the first one, and the role is given once');

-- ── a record of use taken out at once ──
delete from public.validation_policies where workspace_id = pg_temp.u(100);
do $d$ begin perform pg_temp.act('z1', 1, pg_temp.use_out(612, quote_literal(pg_temp.u(980)))); perform pg_temp.act('z2', 1, pg_temp.use_out(612, quote_literal(pg_temp.u(980))));
 perform pg_temp.act('z3', 3, pg_temp.use_out(612, quote_literal(pg_temp.u(980)))); perform pg_temp.act('z4', 1, pg_temp.use_out(612, quote_literal(pg_temp.u(981)))); end $d$;
select is((select count(*)::int from public.usage_records where id = pg_temp.u(612)), 0, 'the record is gone');
select is(array[pg_temp.got('z2'), pg_temp.added_by('z2')], array[pg_temp.got('z1'), 'nothing'], 'and the repeat gets the answer of the first press, although the record is gone');
select is(array[pg_temp.got('z3'), pg_temp.got('z4')], array['ERR DKN02 record', 'ERR DKN02 record'], 'another person, or another id, finds no record');

-- ── a notice of an incident ──
create function pg_temp.notice_of(p_note text, p_id text) returns text language sql immutable as $f$ select format('public.record_privacy_incident(%L, ''data_breach'', %L, p_request_id => %s)', pg_temp.u(100), p_note, p_id) $f$;
do $d$ begin perform pg_temp.pressed('e', 990, pg_temp.notice_of('a laptop was lost', '$id'), pg_temp.notice_of('two were', '$id')); end $d$;
select is(pg_temp.story('e'), pg_temp.as_wanted(), 'a notice of an incident');
select is(pg_temp.got('e1'), '2', 'it says how many were told');

-- ── who keeps the ids ──
select is((select count(*)::int from public.command_request where workspace_id = pg_temp.u(100) and outcome is null), 0, 'each id that is kept has its answer');
select is((select string_agg(command || ' ' || n, ', ' order by command) from (select command, count(*) as n from public.command_request where workspace_id = pg_temp.u(100) group by command) t),
  'create_managed_member 2, customer_order_draft 2, customer_quote_draft 2, record_invoice_reminder 2, record_privacy_incident 2, request_role_change 2, request_subscription_change 2, request_usage_record_delete 3, standalone_invoice_draft 2',
  'an id that was refused is not kept');
select is((select string_agg(p.proname || ' ' || p.pronargs, ', ' order by p.proname collate "C") from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in
  ('save_customer_quote_draft_v1', 'save_standalone_invoice_draft_v1', 'create_managed_member', 'record_invoice_reminder', 'request_invoice_void', 'request_invoice_issue', 'request_role_change', 'request_subscription_change', 'request_usage_record_delete', 'record_privacy_incident')),
  'create_managed_member 5, record_invoice_reminder 2, record_privacy_incident 4, request_invoice_issue 9, request_invoice_void 4, request_role_change 4, request_subscription_change 3, request_usage_record_delete 3, save_customer_quote_draft_v1 12, save_standalone_invoice_draft_v1 10',
  'each function stands once');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('request_not_waiting', 'invoice_issue_asked', 'invoice_void_asked')
  and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), 0, 'the inner ones are for no person');
select * from finish();
rollback;
