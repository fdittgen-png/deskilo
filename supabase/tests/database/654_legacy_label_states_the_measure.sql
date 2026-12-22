-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4162 (leaf 5, AC7): a line an integer reader cannot state truly carries its measure in its legacy label, written in
-- the language and format locale the document is frozen in, before the document is signed: 1.5 h reads
-- "Consulting · 1,5 h × 80,00 EUR" on a French invoice, and its plain description is commercial.description. Every line but
-- exactly one piece does, since the legacy quantity is 1 on every line. A credit line states its own measure, never the
-- invoice line's. The decimal separator has one home, and an unknown locale reads '.'. Rolled back.
begin;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004162' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today(p_ws int default 101) returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(p_ws))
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
-- every row the business owns, table by table: what a refused issue must leave unchanged
create function pg_temp.save(p_ws int, p_actor int, p_lines jsonb, p_subject int) returns uuid language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(p_actor, format($$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$$,
    pg_temp.u(p_ws), pg_temp.u(p_subject), pg_temp.today(p_ws), pg_temp.today(p_ws) + 30, p_lines));
  if v not like '{%' then raise exception 'the draft was not saved: %', v; end if;
  return (v::jsonb ->> 'draft_id')::uuid;
end $f$;
create function pg_temp.issue(p_ws int, p_actor int, p_draft uuid, p_req int) returns text language sql as $$
  select pg_temp.run_as(p_actor, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text',
    pg_temp.u(p_ws), p_draft, pg_temp.u(p_req)))
$$;
create function pg_temp.line(p_desc text, p_qty text, p_code text, p_label text, p_ece text, p_price text) returns jsonb language sql as $$
  select jsonb_build_object('description', p_desc, 'quantity', p_qty, 'unit_price', p_price, 'basis', 'net',
    'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', p_code, 'label', p_label, 'un_ece_code', p_ece))
$$;
create function pg_temp.credit(p_req int, p_invoice uuid, p_line text, p_qty text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_invoice,
    pg_temp.u(p_req), jsonb_build_array(jsonb_build_object('line_id', p_line, 'quantity', p_qty))))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the decimal separator: one home, the app's pairing, '.' for what it does not know ──
select is(public.format_locale_decimal_separator('fr_FR'), ',', 'French in France: a comma');
select is(public.format_locale_decimal_separator('de_FR'), ',', 'German in France reads as German in Germany: a comma');
select is(public.format_locale_decimal_separator('de_CH'), '.', 'German in Switzerland: a point');
select is(public.format_locale_decimal_separator('es_US'), '.', 'Spanish in the United States reads as in Mexico: a point');
select is(public.format_locale_decimal_separator('es_FR'), ',', 'Spanish in France reads as in Spain: a comma');
select is(public.format_locale_decimal_separator('en_PL'), '.', 'English anywhere: a point');
select is(public.format_locale_decimal_separator('xx_YY'), '.', 'a locale it does not know reads a point');
select is(public.format_locale_decimal_separator(null), '.', 'and so does none');

-- ── the fixture: a French business and a French customer ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'legacy-label-' || n || '@example.invalid', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Legacy labels 4162', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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

-- ── one invoice: 1.5 h, 2 pieces, 2 kg, 1 piece ──
select set_config('d.a', pg_temp.save(101, 1, jsonb_build_array(
  pg_temp.line('Consulting', '1.5', 'hour', 'h', 'HUR', '80'),
  pg_temp.line('Mugs', '2', 'piece', 'pc', 'C62', '10'),
  pg_temp.line('Coffee', '2', 'kg', 'kg', 'KGM', '12.5'),
  pg_temp.line('Cup', '1', 'piece', 'pc', 'C62', '4')), 203)::text, false);
select set_config('r.a', pg_temp.issue(101, 1, current_setting('d.a')::uuid, 701), false);
select set_config('i.a', case when current_setting('r.a') like '{%' then current_setting('r.a')::jsonb ->> 'invoice_id' else '00000000-0000-0000-0000-000000000000' end, false);
select is(left(current_setting('r.a'), 1), '{', 'the invoice is issued: ' || current_setting('r.a'));
select is((select format_locale from public.invoices where id = current_setting('i.a')::uuid), 'fr_FR',
  'it is frozen in fr_FR');
select is((select public.invoice_issue_format_locale(workspace_id, member_id, parties, issued_at)
             from public.invoices where id = current_setting('i.a')::uuid),
          (select format_locale from public.invoices where id = current_setting('i.a')::uuid),
  'the locale its labels were written in is the one its row is frozen in');
select is((select lines -> 0 ->> 'label' from public.invoices where id = current_setting('i.a')::uuid),
  'Consulting · 1,5 h × 80,00 EUR', 'a fractional quantity: the legacy label states the measure, in French');
select is((select lines -> 0 #>> '{commercial,description}' from public.invoices where id = current_setting('i.a')::uuid),
  'Consulting', 'and the plain description is kept for the readers that state the measure themselves');
select is((select lines -> 0 -> 'quantity' from public.invoices where id = current_setting('i.a')::uuid), '1'::jsonb,
  'its legacy quantity stays 1');
select is((select lines -> 1 ->> 'label' from public.invoices where id = current_setting('i.a')::uuid),
  'Mugs · 2 pc × 10,00 EUR', 'two pieces state their measure: the legacy quantity is 1 on every line');
select is((select lines -> 3 ->> 'label' from public.invoices where id = current_setting('i.a')::uuid), 'Cup',
  'exactly one piece keeps its label exactly');
select is((select lines -> 2 ->> 'label' from public.invoices where id = current_setting('i.a')::uuid),
  'Coffee · 2 kg × 12,50 EUR', 'a whole number of a unit that is not a piece states its measure too');
select is(pg_temp.run_as(1, format('select public.verify_invoice_signature(%L)', current_setting('i.a'))), 'verified',
  'the labels are signed: the invoice verifies');
select is((select public.invoice_line_description(lines -> 0) from public.invoices where id = current_setting('i.a')::uuid),
  'Consulting', 'the server reads the line''s plain description through one rule');
select is((select public.service_fulfilment_line_scope(lines -> 0) ->> 'description' from public.invoices where id = current_setting('i.a')::uuid),
  'Consulting', 'an engagement opened from the line takes its description as its scope, not the legacy label');

-- ── a credit note of 0.5 h: its own measure, its own frozen locale ──
select set_config('r.c', pg_temp.credit(702, current_setting('i.a')::uuid,
  (select lines -> 0 #>> '{commercial,line_id}' from public.invoices where id = current_setting('i.a')::uuid), '0.5'), false);
select set_config('c.a', case when current_setting('r.c') like '{%' then current_setting('r.c')::jsonb ->> 'invoice_id' else '00000000-0000-0000-0000-000000000000' end, false);
select is((select lines -> 0 ->> 'label' from public.invoices where id = current_setting('c.a')::uuid),
  'Consulting · 0,5 h × 80,00 EUR', 'the credit line states the half hour it credits, not the invoice line''s 1.5: ' || current_setting('r.c'));
select is(pg_temp.run_as(1, format('select public.verify_invoice_signature(%L)', current_setting('c.a'))), 'verified',
  'and the credit note verifies');

select * from finish();
rollback;
