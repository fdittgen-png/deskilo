-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4996 scopes 2 and 3 (1161): the lines of a quotation and of a sales order carry a line number. A line saved without
-- one is numbered 0010, 0020, ... in the order sent (the business's step); a number as typed is kept as typed (`007`)
-- and the lines come back in the order of their values; a number that is not digits, not 1 to 9999 or already held
-- by the document (by value: `007` and `0007` are one) is refused with its named reason, on a quote and on an order;
-- the order made from an accepted quote keeps the quote's numbers; the readers answer each revision's numbers by line;
-- and the revisions written before 1161 are numbered 0010, 0020, ... per document in their order (the backfill of
-- 1161, copied here). Rolled back.
begin;
select plan(16);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004996' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'linenos' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Line numbers 4996', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;

-- the answer of p_sql as the owner, or 'ERR <state> <detail>'
create function pg_temp.as_owner(p_sql text) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || coalesce(v_detail, '');
end $f$;

-- a line, numbered [p_no] (none for null)
create function pg_temp.line(p_desc text, p_no text default null) returns jsonb language sql as $$
  select jsonb_strip_nulls(jsonb_build_object('description', p_desc, 'quantity', '2',
    'unit_price', '24', 'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'line_no', p_no,
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
create function pg_temp.quote(p_lines jsonb) returns text language sql as $$
  select pg_temp.as_owner(format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb) ->> 'quote_id'$s$,
    pg_temp.u(101), current_setting('t.customer'), p_lines::text))
$$;
create function pg_temp.order_(p_lines jsonb) returns text language sql as $$
  select pg_temp.as_owner(format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('t.customer'), p_lines::text))
$$;
-- the numbers of a revision's lines, in their stored order, and their descriptions
create function pg_temp.qnos(p_id text) returns text language sql as $$
  select string_agg(e ->> 'line_no', ',' order by i) from public.customer_quote_revisions r,
         jsonb_array_elements(r.lines) with ordinality t(e, i) where r.quote_id = p_id::uuid and r.revision = 1
$$;
create function pg_temp.qdescs(p_id text) returns text language sql as $$
  select string_agg(e ->> 'description', ',' order by i) from public.customer_quote_revisions r,
         jsonb_array_elements(r.lines) with ordinality t(e, i) where r.quote_id = p_id::uuid and r.revision = 1
$$;
create function pg_temp.onos(p_id text) returns text language sql as $$
  select string_agg(e ->> 'line_no', ',' order by i) from public.customer_order_revisions r,
         jsonb_array_elements(r.lines) with ordinality t(e, i) where r.order_id = p_id::uuid and r.revision = 1
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('t.customer', pg_temp.as_owner(format(
  $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
  pg_temp.u(101))), false);

-- ── a line saved without a number is numbered, step by step, in the order sent ──
select set_config('q.plain', pg_temp.quote(jsonb_build_array(pg_temp.line('A'), pg_temp.line('B'), pg_temp.line('C'))), false);
select is(pg_temp.qnos(current_setting('q.plain')), '0010,0020,0030', 'lines saved without numbers take 0010, 0020, 0030');
select is(pg_temp.qdescs(current_setting('q.plain')), 'A,B,C', 'in the order they were sent');

-- ── a typed number is kept as typed, and the lines come back in the order of their values ──
select set_config('q.typed', pg_temp.quote(jsonb_build_array(
  pg_temp.line('Late', '0150'), pg_temp.line('Early', '007'), pg_temp.line('Middle', '0010'))), false);
select is(pg_temp.qnos(current_setting('q.typed')), '007,0010,0150', 'leading zeros kept, sorted by value');
select is(pg_temp.qdescs(current_setting('q.typed')), 'Early,Middle,Late', 'the lines follow their numbers');

-- ── refused with a named reason ──
select is(pg_temp.quote(jsonb_build_array(pg_temp.line('A', '007'), pg_temp.line('B', '0007'))),
  'ERR DKQ06 line_2_line_no_taken', '007 and 0007 are one number: the second is refused');
select is(pg_temp.quote(jsonb_build_array(pg_temp.line('A', '1a'))), 'ERR DKQ06 line_1_line_no_digits', 'digits only');
select is(pg_temp.quote(jsonb_build_array(pg_temp.line('A', '10000'))), 'ERR DKQ06 line_1_line_no_range', 'four digits at most');
select is(pg_temp.quote(jsonb_build_array(pg_temp.line('A', '0000'))), 'ERR DKQ06 line_1_line_no_range', 'worth 1 at least');
select is(pg_temp.order_(jsonb_build_array(pg_temp.line('A', '0020'), pg_temp.line('B', '20'))),
  'ERR DKQ06 line_2_line_no_taken', 'an order holds the same rule');
select is(pg_temp.onos(pg_temp.order_(jsonb_build_array(pg_temp.line('A'), pg_temp.line('B', '0005')))), '0005,0015',
  'an order line without a number takes the highest plus the step');

-- ── the business's step ──
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('workspace', pg_temp.u(101), 'quotes.line_number_step', '5'::jsonb, 'tight');
select is(pg_temp.qnos(pg_temp.quote(jsonb_build_array(pg_temp.line('A'), pg_temp.line('B')))), '0005,0010',
  'with a step of 5: 0005, 0010');
delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'quotes.line_number_step';

-- ── the order made from an accepted quote keeps the quote's numbers ──
do $accept$ begin
  perform pg_temp.as_owner(format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$,
    pg_temp.u(101), current_setting('q.typed')));
  perform pg_temp.as_owner(format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L::date, 'email', 'mail')::text$s$,
    pg_temp.u(101), current_setting('q.typed'), public.workspace_today(pg_temp.u(101))));
  perform set_config('o.made', pg_temp.as_owner(format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('q.typed'))), false);
end $accept$;
select is(pg_temp.onos(current_setting('o.made')), '007,0010,0150', 'the order keeps the quote''s line numbers');

-- ── the readers answer each revision's numbers by line, the sent one included ──
select is((select count(*)::int from jsonb_each_text(
    pg_temp.as_owner(format($s$select (public.customer_quote_v1(%L, %L) #> '{revisions,0,line_numbers}')::text$s$,
      pg_temp.u(101), current_setting('q.typed')))::jsonb) n
   where n.value in ('007', '0010', '0150')), 3, 'a sent quote answers its three line numbers');
select is((select count(*)::int from jsonb_each_text(
    pg_temp.as_owner(format($s$select (public.customer_order_v1(%L, %L) #> '{revisions,0,line_numbers}')::text$s$,
      pg_temp.u(101), current_setting('o.made')))::jsonb) n
   where n.value in ('007', '0010', '0150')), 3, 'and the order made from it too');

-- ── the revisions written before 1161 are numbered in their order, per document ──
-- (their lines as an app wrote them before: no numbers; the sent one is frozen, so the triggers stand down)
alter table public.customer_quote_revisions disable trigger user;
update public.customer_quote_revisions r
   set lines = (select jsonb_agg(e - 'line_no' order by i) from jsonb_array_elements(r.lines) with ordinality t(e, i))
 where r.quote_id in (current_setting('q.plain')::uuid, current_setting('q.typed')::uuid);
alter table public.customer_quote_revisions enable trigger user;
-- 1161's backfill, copied (BEGIN BACKFILL 1161)
alter table public.customer_quote_revisions disable trigger user;
update public.customer_quote_revisions r
   set lines = (select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object'
                  then e || jsonb_build_object('line_no', lpad((i * s.step)::text, 4, '0')) else e end order by i), '[]'::jsonb)
                  from jsonb_array_elements(r.lines) with ordinality t(e, i),
                       lateral (select coalesce((public.setting_value(r.workspace_id, 'quotes.line_number_step') #>> '{}')::integer, 10) as step) s)
 where jsonb_typeof(r.lines) = 'array'
   and exists (select 1 from jsonb_array_elements(r.lines) e where jsonb_typeof(e) = 'object' and not e ? 'line_no');
alter table public.customer_quote_revisions enable trigger user;
select is(pg_temp.qnos(current_setting('q.plain')) || ' / ' || pg_temp.qnos(current_setting('q.typed')),
  '0010,0020,0030 / 0010,0020,0030', 'each document numbered 0010, 0020, 0030 in its current order');
select is((select count(*)::int from public.customer_quote_revisions r, jsonb_array_elements(r.lines) e
            where jsonb_typeof(e) = 'object' and not e ? 'line_no'), 0, 'no quote line is left without a number');

select * from finish();
rollback;
