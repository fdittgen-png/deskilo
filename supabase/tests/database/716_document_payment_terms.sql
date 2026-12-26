-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4712 (1114): a quote and a standalone invoice choose their own payment terms. The issuer names an active profile of
-- the business on a quote's draft revision or on a standalone invoice draft; a sent revision keeps it, an amendment starts
-- from it, the invoice drafted from the accepted quote takes it, and the issued invoice freezes it in its legal snapshot in
-- place of the customer's. Rolled back.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004712' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'terms4712-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer of 101, 3 a coworker of 101, 4 owner of 102 (profiles off)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Terms 4712', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "paymentTermProfiles": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{"member": ["makeReservations"]}'),
       (pg_temp.u(102), 'Terms off 4712', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "paymentTermProfiles": false}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days, end_of_month, is_default) values
  (pg_temp.u(401), pg_temp.u(101), 'p_default', 'Thirty', 30, false, true),
  (pg_temp.u(402), pg_temp.u(101), 'p_quick', 'Quick', 7, false, false),
  (pg_temp.u(403), pg_temp.u(101), 'p_old', 'Old', 60, false, false),
  (pg_temp.u(404), pg_temp.u(102), 'p_default', 'Thirty', 30, false, true);
update public.payment_term_profiles set retired_at = now() where id = pg_temp.u(403);

create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.line(p_qty text, p_price text) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Consulting', 'quantity', p_qty,
    'unit_price', p_price, 'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'hour', 'label', 'h', 'un_ece_code', 'HUR'))
$$;
create function pg_temp.terms(p_doc text, p_id text, p_profile int) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.set_document_payment_terms_v1(%L, %L, %L, %L)::text$s$,
    pg_temp.u(101), p_doc, p_id, case when p_profile is null then null else pg_temp.u(p_profile) end))
$$;

do $setup$ begin
  perform set_config('t.customer', pg_temp.as_user(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
  perform set_config('q.a', pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('t.customer'), jsonb_build_array(pg_temp.line('2', '80'))::text)) ::jsonb ->> 'quote_id', false);
end $setup$;

-- ── the quote names its terms ──
select is(pg_temp.terms('quote', current_setting('q.a'), 402)::jsonb ->> 'payment_term_profile_id', pg_temp.u(402)::text,
  'the issuer names an active profile of the business on the quote''s draft');
select is(pg_temp.terms('quote', current_setting('q.a'), 404), 'ERR DKX03', 'another business''s profile is refused');
select is(pg_temp.terms('quote', current_setting('q.a'), 403), 'ERR DKX03', 'a retired profile is refused');
select is(pg_temp.as_user(3, format($s$select public.set_document_payment_terms_v1(%L, 'quote', %L, %L)::text$s$,
  pg_temp.u(101), current_setting('q.a'), pg_temp.u(401))) like 'ERR %', true, 'a coworker names none');
select is(pg_temp.terms('receipt', current_setting('q.a'), 402), 'ERR DKX03', 'only a quote, an order or an invoice draft names terms');
select is(pg_temp.as_user(4, format($s$select public.set_document_payment_terms_v1(%L, 'invoice_draft', %L, %L)::text$s$,
  pg_temp.u(102), gen_random_uuid(), pg_temp.u(404))), 'ERR DKX03', 'while the profiles are off nothing is named');
select is(pg_temp.as_user(1, format($s$select public.customer_quote_v1(%L, %L) #>> '{revisions,0,payment_term_profile_id}'$s$,
  pg_temp.u(101), current_setting('q.a'))), pg_temp.u(402)::text, 'the quote''s reader names the revision''s profile');

-- ── sent, amended, accepted, converted ──
select ok(pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$,
  pg_temp.u(101), current_setting('q.a'))) not like 'ERR %', 'the quote is sent');
select is(pg_temp.terms('quote', current_setting('q.a'), 401), 'ERR DKQ05', 'a sent revision keeps the terms it was sent with');
select ok(pg_temp.as_user(1, format($s$select public.amend_customer_quote_v1(%L, %L)::text$s$,
  pg_temp.u(101), current_setting('q.a'))) not like 'ERR %', 'the quote is amended');
select is((select payment_term_profile_id from public.customer_quote_revisions
            where quote_id = current_setting('q.a')::uuid and revision = 2), pg_temp.u(402),
  'the amendment starts from the terms of the revision it amends');
do $flow$ begin
  perform pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 2, 1)::text$s$,
    pg_temp.u(101), current_setting('q.a')));
  perform pg_temp.as_user(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 2, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), current_setting('q.a')));
  perform set_config('c.a', pg_temp.as_user(1, format($s$select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 7)::text$s$,
    pg_temp.u(101), current_setting('q.a'))), false);
end $flow$;
select is((select payment_term_profile_id from public.standalone_invoice_drafts
            where id = (current_setting('c.a')::jsonb ->> 'draft_id')::uuid), pg_temp.u(402),
  'the invoice drafted from the accepted quote takes its terms');
select is(pg_temp.terms('invoice_draft', current_setting('c.a')::jsonb ->> 'draft_id', 401), 'ERR DKQ09',
  'and changes them only through the quote');
select set_config('c.i', pg_temp.as_user(1, format(
  $s$select public.convert_customer_quote_v1(%L, %L, %s, '00000000-0000-4000-8000-000000047121'::uuid)::text$s$,
  pg_temp.u(101), current_setting('q.a'), current_setting('c.a')::jsonb ->> 'draft_revision')), false);
select is((select legal_snapshot #>> '{terms,code}' from public.invoices
            where id = (current_setting('c.i')::jsonb ->> 'invoice_id')::uuid), 'p_quick',
  'the quote''s invoice freezes the quote''s terms, not the customer''s');

-- ── a standalone invoice ──
select set_config('d.a', pg_temp.as_user(1, format(
  $s$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, pg_temp.today(), pg_temp.today() + 7, '', '', %L::jsonb)::text$s$,
  pg_temp.u(101), current_setting('t.customer'), jsonb_build_array(pg_temp.line('1', '50'))::text)), false);
select is(pg_temp.terms('invoice_draft', current_setting('d.a')::jsonb ->> 'draft_id', 402)::jsonb ->> 'payment_term_profile_id',
  pg_temp.u(402)::text, 'a standalone invoice draft names its terms');
select set_config('d.i', pg_temp.as_user(1, format(
  $s$select public.issue_standalone_invoice_v1(%L, %L, %s, '00000000-0000-4000-8000-000000047122'::uuid)::text$s$,
  pg_temp.u(101), current_setting('d.a')::jsonb ->> 'draft_id', current_setting('d.a')::jsonb ->> 'revision')), false);
select is((select (legal_snapshot #>> '{terms,code}') || '|' || coalesce(current_setting('deskilo.document_terms', true), '')
             from public.invoices where id = (current_setting('d.i')::jsonb ->> 'invoice_id')::uuid), 'p_quick|',
  'its invoice freezes them, and the next document starts from the customer''s again');
select is(pg_temp.terms('invoice_draft', current_setting('d.a')::jsonb ->> 'draft_id', 401), 'ERR DKI01',
  'an issued draft names nothing more');

select * from finish();
rollback;
