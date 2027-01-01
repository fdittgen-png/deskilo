-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3633 (1077, studio S4.B2): a session product sold at the counter. A counter line of the service a product names holds
-- that product for the receipt's customer, once per unit, active once the sale is final; a finalize asked again holds
-- nothing more; a sale of one to nobody, or a part of a pass, is refused; a correction of the line revokes what it takes
-- back, the unused first, and the uses already made stay. Rolled back.
begin;
select plan(18);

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
-- a draft of one of an item (p_item: 301 Brot at 2.38, 302 Brötchen at 1.19, 303 Brezel at 0.95)
create or replace function pg_temp.draft(p_req int, p_item int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    jsonb_build_object('source_ref', 'tse-' || p_req, 'till_id', current_setting('t.till'),
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', '1')))::text))
$f$;
create or replace function pg_temp.fin(p_req int, p_receipt text, p_cents bigint, p_kind text default 'cash') returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_finalize_v1(%L, %L, %L, 1, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_receipt, format('[{"kind": "%s", "amount_minor": %s}]', p_kind, p_cents)))
$f$;
create or replace function pg_temp.begin_tx(p_receipt text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_begin_v1(%L, %L, 1, %L::jsonb)::text', pg_temp.u(101),
    p_receipt, format('[{"kind": "cash", "amount_minor": %s}]', p_cents)))
$f$;
-- what the TSE answered, recorded as the edge function records it (the service role)
create or replace function pg_temp.record(p_tx text, p_state text, p_answer jsonb) returns text language plpgsql as $f$
declare v text;
begin
  begin
    v := public.counter_tse_record_v1(pg_temp.u(101), p_tx::uuid, p_state, p_answer)::text;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  return v;
end
$f$;
create or replace function pg_temp.signed(n int) returns jsonb language sql immutable as $f$
  select jsonb_build_object('number', n, 'time_start', 1764770000 + n, 'time_end', 1764770002 + n,
    'signature', jsonb_build_object('value', 'c2lnbmF0dXJl' || n, 'algorithm', 'ecdsa-plain-SHA256', 'counter', 100 + n, 'public_key', 'cHVibGlj'),
    'tss_serial_number', 'tss-serial-1', 'client_serial_number', 'client-serial-1', 'qr_code_data', 'V0;till-1;Kassenbeleg-V1;' || n)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ctse-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Sud', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true, "counterOfflineCash": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true}',
   '{"member": ["issueInvoices"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Regelsatz', 19, 'S', true, 'standard');
insert into public.services (id, workspace_id, name, price_cents, active) values
  (pg_temp.u(301), pg_temp.u(101), 'Brot', 238, true),
  (pg_temp.u(302), pg_temp.u(101), 'Brötchen', 119, true),
  (pg_temp.u(303), pg_temp.u(101), 'Brezel', 95, true);
do $d$ begin
  perform set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(7001), 'Kasse 1')), 'till_id'), false);
  perform pg_temp.run_as(pg_temp.u(2), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
    pg_temp.u(101), pg_temp.u(7002), current_setting('t.till')));
end $d$;


insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency,
                                                 catalogue_item_id) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Dix cours', 10, 180, 238, 'EUR', pg_temp.u(301));
-- a draft of [p_qty] of [p_item] to [p_subject] (null: to nobody)
create function pg_temp.sale(p_req int, p_item int, p_qty text, p_subject uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_strip_nulls(jsonb_build_object('source_ref', 'pass-' || p_req,
      'till_id', current_setting('t.till'), 'financial_subject_id', p_subject,
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty))))::text))
$f$;
create function pg_temp.held(p_receipt text) returns int language sql as $f$
  select count(*)::int from public.session_entitlements e
    join public.counter_receipt_lines l on l.id = e.source_line_id
   where l.receipt_id = p_receipt::uuid and e.source_kind = 'counter' and e.state = 'active'
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── sold to a customer: two passes, each held ──
do $d$ begin perform set_config('t.r1', pg_temp.f(pg_temp.sale(5100, 301, '2', pg_temp.u(203)), 'receipt_id'), false); end $d$;
select is(pg_temp.held(current_setting('t.r1')), 0, 'a draft holds nothing');
select ok(pg_temp.fin(5101, current_setting('t.r1'), 476) like '{%', 'the sale is final');
select is(pg_temp.held(current_setting('t.r1')), 2, 'two passes sold: two held, active');
select is((select string_agg(distinct (e.member_id = pg_temp.u(203))::text || ' ' || e.sessions_left::text, ',')
             from public.session_entitlements e join public.counter_receipt_lines l on l.id = e.source_line_id
            where l.receipt_id = current_setting('t.r1')::uuid), 'true 10', 'by the customer, ten sessions each');
select ok(pg_temp.fin(5101, current_setting('t.r1'), 476) like '{%', 'finalized again: the same answer');
select is(pg_temp.held(current_setting('t.r1')), 2, 'and nothing more held');

-- ── to nobody, or a part of one ──
do $d$ begin perform set_config('t.r2', pg_temp.f(pg_temp.sale(5200, 301, '1', null), 'receipt_id'), false); end $d$;
select is(pg_temp.fin(5201, current_setting('t.r2'), 238), 'ERR DKO07 {"reason": "holder_required"}', 'a pass sold to nobody is refused');

-- ── sold to somebody who left (1586): a customer still, but no pass; the same sale without it goes through ──
insert into public.members (id, workspace_id, status) values (pg_temp.u(204), pg_temp.u(101), 'exited');
insert into public.billing_parties (workspace_id, member_id, first_name, last_name, country_code) values (pg_temp.u(101), pg_temp.u(204), 'Lea', 'Roux', 'FR');
-- a draft of two lines, goods and a pass, to somebody
create function pg_temp.basket(p_req int, p_subject uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_build_object('source_ref', 'basket-' || p_req, 'till_id', current_setting('t.till'), 'financial_subject_id', p_subject,
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(303), 'quantity', '1'), jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '1')))::text))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $d$ begin
  perform set_config('t.l1', pg_temp.f(pg_temp.basket(5600, pg_temp.u(204)), 'receipt_id'), false);
  perform set_config('t.l2', pg_temp.f(pg_temp.sale(5610, 303, '1', pg_temp.u(204)), 'receipt_id'), false);
end $d$;
select is(pg_temp.fin(5601, current_setting('t.l1'), 333), 'ERR DKO07 {"reason": "holder_left"}', 'a class pass is not sold to a customer who left');
select is((select state || ' ' || (number is null)::text from public.counter_receipts where id = current_setting('t.l1')::uuid), 'draft true', 'the basket stays open, and no number is taken');
select ok(pg_temp.fin(5611, current_setting('t.l2'), 95) like '{%', 'the same sale without the pass goes through');

-- ── sold without a connection: the sale keeps its basket and its cash, and the ones after it are taken ──
create function pg_temp.offline_sale(p_seq int, p_items int[]) returns jsonb language sql as $f$
  select jsonb_build_object('seq', p_seq, 'request_id', pg_temp.u(5700 + p_seq), 'occurred_at', current_setting('t.now')::timestamptz,
    'cash_given_minor', sum(s.price_cents), 'change_minor', 0, 'body', jsonb_build_object('lines', jsonb_agg(jsonb_build_object(
      'item_id', s.id, 'quantity', '1', 'unit_price', (s.price_cents / 100.0)::numeric(12, 2)::text) order by s.id)))
    from public.services s where s.id in (select pg_temp.u(i) from unnest(p_items) i)
$f$;
create function pg_temp.handover() returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(pg_temp.u(2), format('select public.counter_offline_sync_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
    (select id from public.counter_till_sessions where workspace_id = pg_temp.u(101) and state = 'open'), current_setting('t.now')::timestamptz,
    jsonb_build_array(pg_temp.offline_sale(1, array[303, 301]), pg_temp.offline_sale(2, array[303]))));
  return case when v like '{%' then (select string_agg(concat_ws(' ', x ->> 'seq', x ->> 'state', x ->> 'reason', case when (x ->> 'replayed')::boolean then 'again' end), ', ' order by o)
                                       from jsonb_array_elements(v::jsonb -> 'results') with ordinality r (x, o)) else v end;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $d$ begin perform set_config('t.now', now()::text, false); end $d$;
select is(pg_temp.handover(), '1 refused refused:DKO07, 2 accepted', 'goods and a pass sold offline to nobody: refused and kept, and the next sale is taken');
select is(pg_temp.handover(), '1 refused refused:DKO07 again, 2 accepted again', 'handed over again, nothing changes');
select is((select (o.cash_given_minor - o.change_minor) || ' ' || jsonb_array_length(o.body -> 'lines') || ' ' || (o.receipt_id is null)::text
             from public.counter_offline_sales o where o.workspace_id = pg_temp.u(101) and o.seq = 1), '333 2 true', 'its cash and its whole basket stay traceable');
select is((select public.counter_session_cash(s.id) ->> 'offline_refused_cash_minor' from public.counter_till_sessions s
            where s.workspace_id = pg_temp.u(101) and s.state = 'open'), '333', 'and the count of the drawer expects it');

-- ── corrected: one taken back, the unused first ──
select is(pg_temp.run_as(pg_temp.u(2), format('select (public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb) ->> ''number'') is not null',
  pg_temp.u(101), pg_temp.u(5300), current_setting('t.r1'), jsonb_build_object('reason', 'returned', 'lines', jsonb_build_array(
    jsonb_build_object('corrects_line_id', (select l.id from public.counter_receipt_lines l where l.receipt_id = current_setting('t.r1')::uuid),
                       'quantity', '1'))))), 'true', 'one pass taken back');
select is(pg_temp.held(current_setting('t.r1')), 1, 'one of the two is revoked, the other still held');
-- ── corrected with the passes switched off: still revoked ──
do $d$ begin perform set_config('t.r3', pg_temp.f(pg_temp.sale(5400, 301, '1', pg_temp.u(203)), 'receipt_id'), false); end $d$;
select ok(pg_temp.fin(5401, current_setting('t.r3'), 238) like '{%', 'a pass sold with the feature on');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": false}' where id = pg_temp.u(101);
do $d$ begin perform pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(5500), current_setting('t.r3'), jsonb_build_object('reason', 'refunded', 'lines', jsonb_build_array(
    jsonb_build_object('corrects_line_id', (select l.id from public.counter_receipt_lines l where l.receipt_id = current_setting('t.r3')::uuid),
                       'quantity', '1'))))); end $d$;
select is((select string_agg(e.state, ',') from public.session_entitlements e join public.counter_receipt_lines l on l.id = e.source_line_id
            where l.receipt_id = current_setting('t.r3')::uuid), 'revoked',
  'a corrected counter sale revokes its passes whether or not session passes are on');
select * from finish();
rollback;
