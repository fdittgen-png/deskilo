-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The number after 9999 is 10000, for an invoice and for a till receipt, and the close of that day names the right first and last
-- receipt. An order without a number of its own is not shortened either. The preview of a stored configuration says which number
-- series it cannot take in. Rolled back.
begin;
select plan(10);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.sqlstate_of(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'none'; exception when others then return sqlstate; end
$f$;
create or replace function pg_temp.till(p_user int, p_req int, p_till uuid, p_name text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_save_v1(%L, %L, %L, %L, null, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_name))
$f$;
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float, p_den))
$f$;
create or replace function pg_temp.entry(p_user int, p_req int, p_session uuid, p_kind text, p_amount bigint, p_reason text, p_doc uuid default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_cash_entry_v1(%L, %L, %L, %L, %s, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_kind, p_amount, p_reason, p_doc))
$f$;
create or replace function pg_temp.sexp(p_user int, p_session uuid, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_expected_v1(%L, %L)::text', pg_temp.u(101), p_session), p_delegated)
$f$;
create or replace function pg_temp.sclose(p_user int, p_req int, p_session uuid, p_counted bigint, p_reason text default null, p_banked bigint default 0, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, %L::jsonb, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted, p_den, p_reason, p_banked))
$f$;
create or replace function pg_temp.dayclose(p_user int, p_req int, p_date date, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_day_close_v1(%L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_date), p_delegated)
$f$;
create or replace function pg_temp.draft(p_user int, p_req int, p_till uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    (p_body::jsonb || jsonb_build_object('till_id', p_till))::text))
$f$;
create or replace function pg_temp.fin(p_user int, p_req int, p_receipt uuid, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;
create or replace function pg_temp.sale(p_user int, p_req int, p_till uuid, p_ref text, p_price text, p_cents bigint) returns text language sql as $f$
  select pg_temp.fin(p_user, p_req + 1, pg_temp.f(pg_temp.draft(p_user, p_req, p_till, format('{"source_ref": "%s", "lines": [{"description": "Item", "quantity": "1", "unit_price": "%s", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]}', p_ref, p_price)), 'receipt_id')::uuid, 1, format('[{"kind": "cash", "amount_minor": %s}]', p_cents))
$f$;
create or replace function pg_temp.corr(p_user int, p_req int, p_receipt uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('{"reason": "x", "lines": [{"corrects_line_id": "%s", "quantity": "1"}]}', (select id from public.counter_receipt_lines where receipt_id = p_receipt and line_no = 1))))
$f$;
create or replace function pg_temp.refund(p_user int, p_req int, p_receipt uuid, p_till uuid, p_amount bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_refund_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('[{"kind": "cash", "amount_minor": %s, "till_id": "%s"}]', p_amount, p_till)))
$f$;
create or replace function pg_temp.sitedayclose(p_user int, p_req int, p_site uuid, p_date date) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_day_close_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_site, p_date))
$f$;
create or replace function pg_temp.refund_other(p_user int, p_req int, p_receipt uuid, p_amount bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_refund_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('[{"kind": "other", "amount_minor": %s}]', p_amount)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'dday-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Deposit day FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
update public.workspaces set vat_regime_confirmed_at = now(), vat_id = 'FR40303265045', legal_id = '30326504500014', street = '4 avenue de Castelnau',
       city = 'Pézenas', postal_code = '34120', address = '4 avenue de Castelnau, 34120 Pézenas' where id = pg_temp.u(101);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard'),
  (pg_temp.u(802), pg_temp.u(101), 'Reduced', 5.5, 'S', false, 'reduced');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, vat_rate_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Bottle deposit', 25, true, 'piece', false, pg_temp.u(801)),
  (pg_temp.u(303), pg_temp.u(101), 'Bread', 200, true, 'piece', false, pg_temp.u(802));
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, deposit_item_id) values
  (pg_temp.u(302), pg_temp.u(101), 'Water', 100, true, 'piece', false, pg_temp.u(301));


-- one line of 100 net, issued to the owner as customer; the number of the invoice
create or replace function pg_temp.invoice(p_req int) returns text language plpgsql as $f$
declare v_draft text; v text;
begin
  v_draft := pg_temp.run_as(pg_temp.u(1), format($q$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L::date, %L::date + 30, '', '',
    '[{"description":"Consulting","quantity":"1","unit_price":"100","basis":"net","supply":"general","base_quantity":"1",
       "unit":{"code":"hour","label":"h","un_ece_code":"HUR"}}]'::jsonb) ->> 'draft_id'$q$,
    pg_temp.u(101), pg_temp.u(201), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101))));
  v := pg_temp.run_as(pg_temp.u(1), format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v_draft, pg_temp.u(p_req)));
  if v like 'ERR%' then return v; end if;
  return (select i.number from public.invoices i where i.workspace_id = pg_temp.u(101) order by i.created_datetime desc, length(i.number) desc, i.number desc limit 1);
end
$f$;
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X', postal_code = '75001', city = 'Paris',
       country_code = 'FR', legal_id = '12345678900012' where id = pg_temp.u(1);
insert into public.number_sequences (workspace_id, journal, prefix, date_part, digits, reset, period_key, next_value)
values (pg_temp.u(101), 'invoice', 'F-', 'none', 4, 'never', '', 9999), (pg_temp.u(101), 'receipt', 'T-', 'none', 4, 'never', '', 9999)
on conflict (workspace_id, journal) do update set prefix = excluded.prefix, date_part = excluded.date_part, digits = excluded.digits,
  reset = excluded.reset, period_key = excluded.period_key, next_value = excluded.next_value;

select is(pg_temp.invoice(7101), 'F-9999', 'the last invoice of four digits');
select is(pg_temp.invoice(7102), 'F-10000', 'the next one has five: it is not F-1000 again');
select is(pg_temp.invoice(7103), 'F-10001', 'and the one after goes on');

select set_config('t.till', pg_temp.f(pg_temp.till(1, 7001, null, 'Till 1'), 'till_id'), false);
select set_config('t.today', public.workspace_today(pg_temp.u(101))::text, false);
select set_config('t.s', pg_temp.f(pg_temp.sopen(1, 7002, current_setting('t.till')::uuid, 1000), 'session_id'), false);
-- one sale after the other: within a transaction the clock stands still, so the times are set apart afterwards
select set_config('t.sale' || n, pg_temp.sale(1, 7200 + 10 * n, current_setting('t.till')::uuid, 'sale-' || n, '1', 100), false) from generate_series(1, 3) n;
select is((select array_agg(r.number order by length(r.number), r.number collate "C") from public.counter_receipts r
            where r.workspace_id = pg_temp.u(101) and r.state = 'finalized'),
          array['T-9999', 'T-10000', 'T-10001'], 'three sales are three receipts with three numbers');
set local session_replication_role = replica;
update public.counter_receipts set finalized_at = finalized_at - interval '3 minutes' + make_interval(mins => right(number, 1)::int % 9 + case when number = 'T-9999' then 0 else 1 end)
 where workspace_id = pg_temp.u(101) and state = 'finalized';
set local session_replication_role = origin;
select set_config('t.x', pg_temp.sclose(1, 7005, current_setting('t.s')::uuid, 1300), false);
select set_config('t.day', pg_temp.dayclose(1, 7006, current_setting('t.today')::date), false);
select is(case when current_setting('t.day') like '{%' then current_setting('t.day')::jsonb #> '{report,receipts}' else to_jsonb(current_setting('t.day')) end,
          '{"count": 3, "first": "T-9999", "last": "T-10001"}'::jsonb, 'the close of the day names the first and the last receipt as they were issued');

-- the preview, as an import would change the series of this business, read by its owner
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
create or replace function pg_temp.said(p_row jsonb) returns text language sql as $f$
  select string_agg(coalesce(i ->> 'reason', i ->> 'op'), ',')
    from jsonb_array_elements(public.configuration_change_set(pg_temp.u(101),
           jsonb_build_object('workspace', '{}'::jsonb, 'tables', jsonb_build_object('number_sequences', jsonb_build_array(p_row))),
           array['number_sequences'], 'merge') -> 'entities') e, jsonb_array_elements(e -> 'items') i
$f$;
update public.number_sequences set date_part = 'year', reset = 'yearly', period_key = to_char(public.workspace_today(pg_temp.u(101)), 'YYYY')
 where workspace_id = pg_temp.u(101) and journal = 'invoice';
select is(pg_temp.said('{"journal": "invoice", "prefix": "F-", "suffix": "", "date_part": "none", "digits": 4, "reset": "never", "gapless": true}'),
          'number_date', 'a configuration that takes the date away from issued numbers is said beforehand');
select is(pg_temp.said('{"journal": "invoice", "prefix": "R-", "suffix": "", "date_part": "none", "digits": 4, "reset": "never", "gapless": true}'),
          'change', 'with another prefix no number comes twice: a change like any other');
select is(pg_temp.said('{"journal": "quote", "prefix": "Q-", "suffix": "", "date_part": "none", "digits": 4, "reset": "yearly", "gapless": true}'),
          'number_pair', 'a series that starts again more often than it shows its date is said beforehand');
select is(pg_temp.said('{"journal": "quote", "prefix": "Q-", "suffix": "", "date_part": "year", "digits": 4, "reset": "yearly", "gapless": true}'),
          'add', 'a new series simply arrives');
select is((select public.number_sequence_format(q.workspace_id, q, 7) from public.number_sequences q where q.workspace_id = pg_temp.u(101) and q.journal = 'receipt'),
          'T-0007', 'a short number is still filled up');

select * from finish();
rollback;
