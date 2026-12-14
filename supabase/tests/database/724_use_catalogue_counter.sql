-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4718 P4 (1123): with the one catalogue on, every pass is a till key and an appointment is paid by its length.
-- Who manages billing names the till item of a carnet or a day package, once per item; a member does not, and a studio
-- product is named on its own sheet. A finalized sale of a carnet writes the carnets (no second charge: the receipt is the
-- sale), held in the catalogue; a day package writes the month's extension; a correction takes them back. Off, a till key of
-- a carnet sells nothing more. An appointment of two hours spends two hours of a pass counted in hours, and a cancellation
-- gives them back; off, such a pass pays for nothing. Rolled back.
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
-- a draft of [p_qty] of [p_item] to [p_subject]
create function pg_temp.sale(p_req int, p_item int, p_qty text, p_subject uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_strip_nulls(jsonb_build_object('source_ref', 'pass-' || p_req,
      'till_id', current_setting('t.till'), 'financial_subject_id', p_subject,
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty))))::text))
$f$;
create or replace function pg_temp.fin(p_req int, p_receipt text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_finalize_v1(%L, %L, %L, 1, %L::jsonb)::text', pg_temp.u(101),
    pg_temp.u(p_req), p_receipt, format('[{"kind": "cash", "amount_minor": %s}]', p_cents)))
$f$;
create function pg_temp.correct(p_req int, p_receipt text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, jsonb_build_object('reason', 'returned', 'lines', jsonb_build_array(
      jsonb_build_object('corrects_line_id', (select l.id from public.counter_receipt_lines l where l.receipt_id = p_receipt::uuid),
                         'quantity', '1')))))
$f$;
-- the catalogue row that mirrors [p_table]/[p_id]
create function pg_temp.mirror(p_table text, n int) returns uuid language sql as $f$
  select p.id from public.session_entitlement_products p
   where p.workspace_id = pg_temp.u(101) and p.legacy ->> 'table' = p_table and p.legacy ->> 'id' = pg_temp.u(n)::text
$f$;
create function pg_temp.till_key(p_user int, p_product uuid, p_item int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.use_catalogue_set_till_item_v1(%L, %L, %L)::text',
    pg_temp.u(101), p_product, pg_temp.u(p_item)))
$f$;
create function pg_temp.carnets(p_receipt text) returns int language sql as $f$
  select count(*)::int from public.member_credits c join public.counter_receipt_lines l on l.id = c.counter_line_id
   where l.receipt_id = p_receipt::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'uc4718-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Atelier Un', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true, "sessions": true, "sessionPasses": true, "carnets": true, "useCatalogue": true}',
   '{"member": ["issueInvoices"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
-- #4932 (1183): this business's tills are commissioned outside this test: an owner's exemption stands for the evidence
insert into public.counter_exemptions (workspace_id, country_code, basis, expires_at, granted_by_member_id)
select w.id, w.country_code, 'fixture: the commissioning is proved in 777', now() + make_interval(days => 1), pg_temp.u(201)
  from public.workspaces w where w.id = pg_temp.u(101);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Normal', 20, 'S', true, 'standard');
insert into public.services (id, workspace_id, name, price_cents, active) values
  (pg_temp.u(301), pg_temp.u(101), 'Carnet 10 au comptoir', 15000, true),
  (pg_temp.u(302), pg_temp.u(101), 'Forfait 5 jours au comptoir', 9000, true);
do $d$ begin
  perform set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(7001), 'Caisse 1')), 'till_id'), false);
  perform pg_temp.run_as(pg_temp.u(2), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
    pg_temp.u(101), pg_temp.u(7002), current_setting('t.till')));
end $d$;
-- a carnet and a day package, mirrored into the catalogue (1116); a studio product of its own
insert into public.credit_products (id, workspace_id, name, half_days, price_cents) values (pg_temp.u(401), pg_temp.u(101), 'Carnet 10', 10, 15000);
insert into public.packages (id, workspace_id, name, days, price_cents, active) values (pg_temp.u(402), pg_temp.u(101), 'Cinq jours', 5, 9000, true);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Dix cours', 10, 180, 12000, 'EUR');

-- 1-4. who names a till key, and which
select ok(pg_temp.f(pg_temp.till_key(1, pg_temp.mirror('credit_products', 401), 301), 'catalogue_item_id') = pg_temp.u(301)::text,
  'the owner names the carnet''s till key');
select is(pg_temp.till_key(2, pg_temp.mirror('packages', 402), 302), 'ERR DKO16 {"reason": "not_allowed"}',
  'a member who sells at the till does not name one');
select is(pg_temp.till_key(1, pg_temp.u(901), 302), 'ERR DKO16 {"reason": "not_a_pass"}',
  'a studio product is named on its own sheet');
select is(pg_temp.till_key(1, pg_temp.mirror('packages', 402), 301), 'ERR DKO16 {"reason": "item_taken"}',
  'one till item sells one pass');
do $d$ begin perform pg_temp.till_key(1, pg_temp.mirror('packages', 402), 302); end $d$;

-- 5-8. two carnets sold at the till
do $d$ begin perform set_config('t.r1', pg_temp.f(pg_temp.sale(5100, 301, '2', pg_temp.u(203)), 'receipt_id'), false); end $d$;
select ok(pg_temp.fin(5101, current_setting('t.r1'), 30000) like '{%', 'the sale is final');
select is(pg_temp.carnets(current_setting('t.r1')), 2, 'two carnets written, each naming its receipt line');
select is((select count(*)::int from public.ledger_entries where member_id = pg_temp.u(203)), 0,
  'and no second charge: the receipt is the sale');
select is((select string_agg(e.sessions_left::text, ',') from public.session_entitlements e
            where e.member_id = pg_temp.u(203) and e.legacy ->> 'table' = 'member_credits'), '10,10',
  'held in the catalogue, ten half days each');

-- 9-10. a day package sold at the till
do $d$ begin perform set_config('t.r2', pg_temp.f(pg_temp.sale(5200, 302, '1', pg_temp.u(203)), 'receipt_id'), false); end $d$;
select ok(pg_temp.fin(5201, current_setting('t.r2'), 9000) like '{%', 'the package sale is final');
select is((select string_agg(q.half_days::text || ' ' || (q.period = to_char(public.workspace_today(pg_temp.u(101)), 'YYYY-MM'))::text, ',')
             from public.quota_extensions q join public.counter_receipt_lines l on l.id = q.counter_line_id
            where l.receipt_id = current_setting('t.r2')::uuid), '10 true', 'the month''s extension: ten half days, this month');

-- 11-12. corrected: what was sold goes back
select ok(pg_temp.correct(5300, current_setting('t.r1')) like '{%', 'one carnet taken back');
select is(pg_temp.carnets(current_setting('t.r1')), 1, 'the unused one is removed, the other still held');
do $d$ begin perform pg_temp.correct(5400, current_setting('t.r2')); end $d$;

-- 13. off: the till key of a carnet sells nothing more
update public.workspaces set feature_flags = feature_flags || '{"useCatalogue": false}' where id = pg_temp.u(101);
do $d$ begin
  perform set_config('t.r3', pg_temp.f(pg_temp.sale(5500, 301, '1', pg_temp.u(203)), 'receipt_id'), false);
  perform pg_temp.fin(5501, current_setting('t.r3'), 15000);
end $d$;
select is(pg_temp.carnets(current_setting('t.r3')), 0, 'with the catalogue off a carnet''s till key writes no carnet');
select is((select count(*)::int from public.quota_extensions q join public.counter_receipt_lines l on l.id = q.counter_line_id
            where l.receipt_id = current_setting('t.r2')::uuid), 0, 'the corrected package''s extension is gone');

-- 15-17. an appointment of two hours, paid by a pass counted in hours
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(303), pg_temp.u(101), 'Massage', 9000, 120, 'appointment', 1, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(501), pg_temp.u(101), 'Cabine', 'care', 1);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(502), pg_temp.u(101), 'Léa');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(502), pg_temp.u(303));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(303), pg_temp.u(502), pg_temp.u(501), '2030-02-04 09:00Z', '2030-02-04 11:00Z', 1, 'appointment', 'scheduled');
insert into public.session_bookings (id, workspace_id, session_id, member_id) values (pg_temp.u(602), pg_temp.u(101), pg_temp.u(601), pg_temp.u(203));
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency, unit) values
  (pg_temp.u(902), pg_temp.u(101), 'session_pass', 'Dix heures de soin', 10, 365, 60000, 'EUR', 'hour');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason, unit)
values (pg_temp.u(903), pg_temp.u(101), pg_temp.u(203), pg_temp.u(902), '{"kind": "session_pass", "name": "Dix heures de soin"}',
        10, '2026-01-01', null, 'active', 'grant', pg_temp.u(201), 'probe', 'hour');
create function pg_temp.call(p_fn text) returns text language plpgsql as $f$
declare v text; d text;
begin
  execute format('select public.%I(%L, %L)::text', p_fn, pg_temp.u(101), pg_temp.u(602)) into v;
  return v;
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
end $f$;
select ok(pg_temp.call('session_entitlement_take') like 'ERR DKO03%', 'with the catalogue off a pass counted in hours pays for nothing');
update public.workspaces set feature_flags = feature_flags || '{"useCatalogue": true}' where id = pg_temp.u(101);
do $d$ begin perform pg_temp.call('session_entitlement_take'); end $d$;
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(903)), 8, 'on, the two-hour appointment spends two hours');
do $d$ begin perform pg_temp.call('session_entitlement_give_back'); end $d$;
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(903)), 10, 'and its cancellation gives the two back');

select * from finish();
rollback;
