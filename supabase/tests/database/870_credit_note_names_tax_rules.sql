-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5312: a credit note's legal snapshot names the dated tax rules it read, as an issued invoice's does: the rate
-- component rows in force on the tax point of the invoice it corrects (the day the credit takes its split on), and no
-- gate, since a credit note passes no issuing gate. A French business sells under a synthetic split of its 20 % rate,
-- so the rate has a component row; it invoices two hours and credits one. A refresh then puts another split in force
-- on the invoice's tax point, as a re-import does: the first credit note keeps the row it named to the byte, and the
-- second names the row it read after the refresh. Rolled back.
begin;
select plan(14);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005312' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the answer of a statement run as a user, or ERR, its SQLSTATE and its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- an invoice of two hours of consulting for the customer, issued by the owner: its answer
create function pg_temp.invoice(p_req int) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format($q$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$q$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30, jsonb_build_array(jsonb_build_object(
      'description', 'Consulting', 'quantity', '2', 'unit_price', '80', 'basis', 'net', 'supply', 'general',
      'base_quantity', '1', 'unit', jsonb_build_object('code', 'hour', 'label', 'h', 'un_ece_code', 'HUR')))));
  if v not like '{%' then return 'draft ' || v; end if;
  return pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text',
    pg_temp.u(101), v::jsonb ->> 'draft_id', pg_temp.u(p_req)));
end $f$;
-- a credit note of one hour of the invoice's line: its answer
create function pg_temp.credit(p_req int, p_invoice uuid) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_invoice,
    pg_temp.u(p_req), jsonb_build_array(jsonb_build_object(
      'line_id', (select lines -> 0 #>> '{commercial,line_id}' from public.invoices where id = p_invoice), 'quantity', '1'))))
$$;
-- the document an answer names, or a uuid no document has
create function pg_temp.doc(p_answer text) returns uuid language sql immutable as $$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'invoice_id')::uuid
              else '00000000-0000-0000-0000-000000000000'::uuid end
$$;
create function pg_temp.snap(p_id uuid) returns jsonb language sql as $$
  select legal_snapshot from public.invoices where id = p_id
$$;
-- the French 20 % component row in force on a day
create function pg_temp.row_on(p_on date) returns text language sql as $$
  select t.id::text from public.tax_reference t
   where t.domain = 'rate_component' and t.country = 'FR' and (t.value ->> 'percent')::numeric = 20
     and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
   order by t.valid_from desc limit 1;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the fixture: a French business, a French customer, a split 20 % rate ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'credit-rules-' || n || '@example.invalid', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Credit rules 5312', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "invoiceCreditNotes": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed)
values ('rate_component', 'FR', 'synthetic_5312', '2000-01-01', null,
        '{"percent":20,"components":[{"scheme":"A","authority":"FR","percent":12},{"scheme":"B","authority":"FR","percent":8}]}',
        'synthetic split of #5312', true);

-- ── 1. the invoice, then a credit note of one of its two hours ──────────
do $d$
begin
  perform set_config('t.inv', pg_temp.invoice(5001), true);
  perform set_config('t.cn1', pg_temp.credit(5002, pg_temp.doc(current_setting('t.inv'))), true);
end
$d$;
select is(left(current_setting('t.inv'), 1), '{', 'the invoice is issued: ' || current_setting('t.inv'));
select is(left(current_setting('t.cn1'), 1), '{', 'one hour of it is credited: ' || current_setting('t.cn1'));
select ok(jsonb_array_length((select vat_totals -> 0 -> 'components' from public.invoices
                               where id = pg_temp.doc(current_setting('t.cn1')))) = 2,
          'the credit note states the split of its rate');

-- ── 2. the credit note names the rows it read, on the invoice's tax point ─
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn1'))) #>> '{tax_rules,components,on}',
          pg_temp.snap(pg_temp.doc(current_setting('t.inv'))) #>> '{tax_rules,components,on}',
          'the components are read on the tax point of the invoice it corrects');
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn1'))) #>> '{tax_rules,components,rules,0,id}',
          pg_temp.row_on((pg_temp.snap(pg_temp.doc(current_setting('t.inv'))) #>> '{tax_rules,components,on}')::date),
          'the credit note names the component row in force on that day');
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn1'))) #> '{tax_rules,components,rules}',
          pg_temp.snap(pg_temp.doc(current_setting('t.inv'))) #> '{tax_rules,components,rules}',
          'the same rows the invoice it corrects named');
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn1'))) #> '{tax_rules,gate}',
          '{"on": null, "rule": null}'::jsonb,
          'a credit note passes no issuing gate: it names no gate day and no gate row');
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn1'))) ->> 'fingerprint',
          encode(extensions.digest(convert_to((pg_temp.snap(pg_temp.doc(current_setting('t.cn1'))) - 'fingerprint')::text,
                 'UTF8'), 'sha256'), 'hex'),
          'the fingerprint covers the named rules');

do $d$
begin
  perform set_config('t.tp', pg_temp.snap(pg_temp.doc(current_setting('t.inv'))) #>> '{tax_rules,components,on}', true);
  perform set_config('t.old_row', pg_temp.row_on(current_setting('t.tp')::date), true);
  perform set_config('t.frozen', pg_temp.snap(pg_temp.doc(current_setting('t.cn1')))::text, true);
end
$d$;

-- ── 3. a refresh puts another split in force on the tax point ──────────
update public.tax_reference set valid_to = current_setting('t.tp')::date
 where id = current_setting('t.old_row')::uuid;
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed)
values ('rate_component', 'FR', 'synthetic_5312_refresh', current_setting('t.tp')::date, null,
        '{"percent":20,"components":[{"scheme":"A","authority":"FR","percent":15},{"scheme":"B","authority":"FR","percent":5}]}',
        'synthetic refresh of #5312: a new split in force from the tax point', true);

select isnt(pg_temp.row_on(current_setting('t.tp')::date), current_setting('t.old_row'),
            'the refresh put another row in force on the tax point');
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn1')))::text, current_setting('t.frozen'),
          'the first credit note keeps its snapshot to the byte, the row it named included');

do $d$
begin
  perform set_config('t.cn2', pg_temp.credit(5003, pg_temp.doc(current_setting('t.inv'))), true);
end
$d$;
select is(left(current_setting('t.cn2'), 1), '{', 'the other hour is credited after the refresh: ' || current_setting('t.cn2'));
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn2'))) #>> '{tax_rules,components,on}', current_setting('t.tp'),
          'it reads the same tax point, the invoice''s');
select is(pg_temp.snap(pg_temp.doc(current_setting('t.cn2'))) #>> '{tax_rules,components,rules,0,id}',
          pg_temp.row_on(current_setting('t.tp')::date),
          'it names the row in force after the refresh, the one it took its split from');
select is((select (vat_totals #>> '{0,components,0,percent}')::numeric from public.invoices
            where id = pg_temp.doc(current_setting('t.cn2'))), 15::numeric,
          'and its split is that row''s');

select * from finish();
rollback;
