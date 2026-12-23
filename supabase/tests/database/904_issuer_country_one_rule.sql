-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5113 (1212) -- one issuer country per business, on both issuing paths.
-- A French business (euros) with a Swiss site that is a member's home site: before 1211 the monthly path issued that
-- member's invoice from Switzerland (the Swiss gate, paper and language) while the standalone path checked France's.
-- Now both refuse it before a number is taken (`seller_site_needs_house`, ADR 0052: another currency is a house), the
-- dry run says so, and the readiness names the site. A domestic site, a customer abroad, a site in another country with
-- the business's own currency, a site with no country and a member with no site issue, each from the country the one
-- rule names. A seller that changed while the invoice was made is refused (`seller_site_changed`); the business's
-- country stays fixed once it has issued; an invoice already issued keeps its country and its signature. Recovery:
-- the member moves to a domestic site and the invoice issues; the site takes the business's country and the readiness
-- is ready again. A Swiss house's own Swiss site is a site. Rolled back.
begin;
select plan(36);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005113' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ic' || n || '@example.test', '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Issuer 5113', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true}', 'not_subject', '30326504500014',
        '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
       (pg_temp.u(102), 'Maison 5113 Genève', 'CH', 'CHF', 'Europe/Zurich', pg_temp.u(1),
        '{"invoicing": true}', 'not_subject', 'CHE-109.322.551', 'Rue du Rhône 1', 'Genève', '1204',
        'Rue du Rhône 1, 1204 Genève');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01'
  from generate_series(1, 7) n;
update public.profiles set display_name = 'Client ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR'
 where id in (select pg_temp.u(n) from generate_series(2, 7) n);
-- the customer of member 3 lives abroad
update public.profiles set street = 'Limmatquai 2', postal_code = '8001', city = 'Zürich', country_code = 'CH'
 where id = pg_temp.u(3);
do $seed$
begin
  if not exists (select 1 from public.sites where workspace_id = pg_temp.u(101) and is_default) then
    insert into public.sites (workspace_id, name, country_code, is_default) values (pg_temp.u(101), 'Siège', 'FR', true);
  end if;
  if not exists (select 1 from public.sites where workspace_id = pg_temp.u(102) and is_default) then
    insert into public.sites (workspace_id, name, country_code, is_default) values (pg_temp.u(102), 'Siège', 'CH', true);
  end if;
end
$seed$;
insert into public.sites (id, workspace_id, name, street, postal_code, city, country_code, is_default)
values (pg_temp.u(401), pg_temp.u(101), 'Zürich', 'Bahnhofstrasse 1', '8001', 'Zürich', 'CH', false),
       (pg_temp.u(402), pg_temp.u(101), 'Béziers', '9 rue du Site', '34500', 'Béziers', 'FR', false),
       (pg_temp.u(403), pg_temp.u(101), 'Berlin', 'Unter den Linden 1', '10117', 'Berlin', 'DE', false),
       (pg_temp.u(404), pg_temp.u(101), 'Annexe', '3 rue Neuve', '34120', 'Pézenas', '', false),
       (pg_temp.u(405), pg_temp.u(102), 'Lausanne', 'Rue Centrale 3', '1003', 'Lausanne', 'CH', false),
       (pg_temp.u(406), pg_temp.u(102), 'Annemasse', '1 rue de Genève', '74100', 'Annemasse', 'FR', false);
-- 202: the Swiss site; 203: the domestic site, a customer abroad; 204: the German site; 205: the site with no country;
-- 206: no site of their own; 207: the domestic site
update public.members set home_site_id = case id when pg_temp.u(202) then pg_temp.u(401) when pg_temp.u(203) then pg_temp.u(402)
                                                 when pg_temp.u(204) then pg_temp.u(403) when pg_temp.u(205) then pg_temp.u(404)
                                                 when pg_temp.u(207) then pg_temp.u(402) end
 where workspace_id = pg_temp.u(101) and id <> pg_temp.u(201);

-- the rule for [p_member] as seen while user [n] is signed in: the rule is server-internal (no member may call it),
-- so the owner role reads it, with the member's identity set the way the invoice paths run it
create function pg_temp.rule_as(n int, p_workspace uuid, p_member uuid) returns text language plpgsql as $f$
declare
  v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  v := public.member_issuer_country(p_workspace, p_member);
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;

-- [p_sql] as user [n]: its text, or ERR, the code and the refusal's detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare
  v text;
  v_detail text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || coalesce(nullif(v_detail, ''), substr(sqlerrm, 1, 80));
end $f$;
-- the monthly invoice of member [m] for September
create function pg_temp.issue(m int) returns text language sql as $$
  select pg_temp.as_user(1, format($q$select public.create_invoice(%L, %L, '2026-09', null, false, 'full', true)::text$q$,
    pg_temp.u(101), pg_temp.u(m)))
$$;
create function pg_temp.snap(m int, k text) returns text language sql as $$
  select i.legal_snapshot ->> k from public.invoices i
   where i.workspace_id = pg_temp.u(101) and i.member_id = pg_temp.u(m) and i.period = '2026-09'
$$;
create function pg_temp.next_number() returns text language sql as $$
  select coalesce((select next_value::text from public.number_sequences
                    where workspace_id = pg_temp.u(101) and journal = 'invoice'), '-')
$$;
create function pg_temp.legal_identity(k text) returns text language sql as $$
  select (select s ->> k from jsonb_array_elements(
            pg_temp.as_user(1, format('select public.workspace_readiness(%L)::text', pg_temp.u(101)))::jsonb) s
           where s ->> 'section' = 'legal_identity')
$$;
create function pg_temp.draft(m int) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  v := public.save_standalone_invoice_draft_v1(pg_temp.u(101), null, null, pg_temp.u(m), pg_temp.today(), pg_temp.today() + 30, '', '',
         jsonb_build_array(jsonb_build_object('description', 'x', 'quantity', '1', 'unit_price', '10', 'basis', 'net',
           'supply', 'general', 'base_quantity', '1',
           'unit', jsonb_build_object('code', 'hour', 'label', 'h', 'un_ece_code', 'HUR')))) ->> 'draft_id';
  execute 'reset role';
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select set_config('n.before', pg_temp.next_number(), false);

-- ── the reproduction: a Swiss site of a business in euros ──
select is(pg_temp.rule_as(1, pg_temp.u(101), pg_temp.u(202)), 'CH',
  'the one rule names the Swiss site''s country for its member');
select is(pg_temp.as_user(1, format('select public.member_issuer_country(%L, %L)', pg_temp.u(101), pg_temp.u(202))),
          'ERR 42501 permission denied for function member_issuer_country',
  'no member calls the rule itself: it is read only inside the invoice paths');
select is(pg_temp.issue(202), 'ERR DKI01 seller_site_needs_house',
  'the monthly invoice of a member of the Swiss site is refused: another currency is a house');
select is(pg_temp.as_user(1, format($q$select public.invoice_issue_readiness(%L, %L, '2026-09')::text$q$,
    pg_temp.u(101), pg_temp.u(202))), '{seller_site_needs_house}',
  'the dry run says why, before anything is issued');
select set_config('d.ch', pg_temp.draft(202), false);
select ok(pg_temp.as_user(1, format($q$select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text$q$,
    pg_temp.u(101), current_setting('d.ch'), pg_temp.u(901))) like 'ERR DKI01 %seller_site_needs_house%',
  'the standalone invoice of the same member is refused the same way');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)) || '|' || pg_temp.next_number(),
  '0|' || current_setting('n.before'), 'neither made an invoice or took a number');
select is(pg_temp.legal_identity('reason') || '|' || pg_temp.legal_identity('count') || '|' || pg_temp.legal_identity('route'),
  'site_needs_house|1|/settings/sites', 'the readiness names the site that needs a house and opens the sites page');

-- ── what issues, each from the country the one rule names ──
select ok(pg_temp.issue(203) ~ '^[0-9a-f-]{36}$', 'a member of a domestic site issues');
select is(pg_temp.snap(203, 'seller_country') || '|' || pg_temp.snap(203, 'buyer_country'), 'FR|CH',
  'from France, to a customer in Switzerland: the buyer''s country is not the issuer''s');
select ok(pg_temp.issue(204) ~ '^[0-9a-f-]{36}$', 'a site in another country with the business''s own currency keeps issuing');
select is(pg_temp.snap(204, 'seller_country'), 'DE', 'from the German site, as ADR 0052 keeps it');
select ok(pg_temp.issue(205) ~ '^[0-9a-f-]{36}$', 'a site with no country issues');
select is(pg_temp.snap(205, 'seller_country'), 'FR', 'from the business''s country, which it inherits');
select ok(pg_temp.issue(206) ~ '^[0-9a-f-]{36}$', 'a member with no site of their own issues');
select is(pg_temp.snap(206, 'seller_country'), 'FR', 'from the business''s country');
select is((select count(*)::int from public.invoices i
            where i.workspace_id = pg_temp.u(101)
              and i.legal_snapshot ->> 'seller_country'
                  = pg_temp.rule_as(1, pg_temp.u(101), i.member_id)
              and public.invoice_issuer_country(i.workspace_id, i.legal_snapshot) = i.legal_snapshot ->> 'seller_country'
              and i.format_locale like '%\_' || (i.legal_snapshot ->> 'seller_country')), 4,
  'each issued invoice has one country: the rule''s, the snapshot''s, the issued reader''s and its format locale''s');

-- ── a seller that changed while the invoice was made; a business country fixed once it issued ──
select is(public.invoice_issuer_refusals(pg_temp.u(101),
    jsonb_build_object('seller', jsonb_build_object('site_id', pg_temp.u(402), 'country', 'CH'))),
  array['seller_site_changed'], 'a seller party read before its site changed country is refused');
select is(public.invoice_issuer_refusals(pg_temp.u(101),
    jsonb_build_object('seller', jsonb_build_object('site_id', pg_temp.u(402), 'country', 'FR'))),
  '{}'::text[], 'the same party as the site stands is not');
select has_trigger('public', 'invoices', 'invoice_issuer_hold',
  'a new invoice holds its business''s row until it commits, so a change of the country waits for it');
select throws_ok(format($q$update public.workspaces set country_code = 'CH', currency_code = 'CHF' where id = %L$q$, pg_temp.u(101)),
  'DK423', null, 'the business''s country stays fixed once it has issued');

-- ── an invoice already issued keeps its country and its bytes ──
select is(public.invoice_issuer_country(pg_temp.u(101), '{"seller_country": "CH"}'::jsonb), 'CH',
  'an invoice issued from Switzerland before 1211 keeps the country it was issued under');
select is(pg_temp.as_user(1, format('select public.verify_invoice_signature(%L)',
    (select id from public.invoices where member_id = pg_temp.u(204)))), 'verified',
  'the invoice of the German site verifies as issued');

-- ── recovery ──
update public.members set home_site_id = pg_temp.u(402) where id = pg_temp.u(202);
select ok(pg_temp.issue(202) ~ '^[0-9a-f-]{36}$', 'once the member is on a domestic site, the invoice issues');
select is(pg_temp.as_user(1, format($q$select public.upsert_site(%L, %L, 'Zürich', 'Bahnhofstrasse 1', '8001', 'Zürich', 'FR', '')::text$q$,
    pg_temp.u(101), pg_temp.u(401))) || '|' || pg_temp.legal_identity('state') || '|' || coalesce(pg_temp.legal_identity('reason'), '-'),
  pg_temp.u(401)::text || '|ready|-', 'the site given the business''s country: the readiness is ready again');

-- ── a house is a business of its own ──
select is(public.site_needs_house((select s from public.sites s where s.id = pg_temp.u(405))), false,
  'the Swiss house''s own Swiss site is a site');
select is(public.site_needs_house((select s from public.sites s where s.id = pg_temp.u(406))), true,
  'a French site of the house in francs would need a house of its own');

-- ── the invoices already issued from such a site: a list, nothing rewritten ──
-- [p_sql] of the list as user [n]
create function pg_temp.foreign_list(n int, p_workspace int, p_args text default '') returns text language sql as $$
  select pg_temp.as_user(n, format('select public.invoices_from_foreign_sites_v1(%L%s)::text', pg_temp.u(p_workspace), p_args))
$$;
select is(pg_temp.foreign_list(1, 101)::jsonb, '{"total": 0, "rows": [], "next": null}'::jsonb,
  'a business with no such invoice has an empty list, its German site''s invoice in euros included');
-- An invoice as it was issued before the refusal: the German one with another seller, number and day. The triggers would
-- refuse it today, so they stay out of this insert.
create function pg_temp.old_invoice(p_id int, p_number text, p_day date, p_site text, p_site_id uuid, p_country text,
                                    p_voided boolean default false) returns void language plpgsql as $f$
begin
  alter table public.invoices disable trigger user;
  insert into public.invoices
  select (jsonb_populate_record(i, jsonb_build_object('id', pg_temp.u(p_id), 'number', p_number, 'period', null,
           'issued_at', p_day::text || 'T10:00:00Z', 'voided_at', case when p_voided then now() end,
           'parties', jsonb_set(i.parties, '{seller}', i.parties -> 'seller'
              || jsonb_build_object('site', p_site, 'site_id', p_site_id, 'country', p_country))))).*
    from public.invoices i where i.workspace_id = pg_temp.u(101) and i.member_id = pg_temp.u(204)
     and i.period = '2026-09';
  alter table public.invoices enable trigger user;
end $f$;
select pg_temp.old_invoice(601, 'OLD-1', '2025-02-01', 'Zürich', pg_temp.u(401), 'CH');
select pg_temp.old_invoice(602, 'OLD-2', '2025-03-01', 'Bruxelles', pg_temp.u(498), 'BE');
select is(pg_temp.foreign_list(1, 101)::jsonb -> 'rows',
  (select jsonb_build_array(jsonb_build_object('id', i.id, 'number', 'OLD-1', 'day', '2025-02-01', 'site', 'Zürich',
     'country', 'CH', 'kind', i.kind, 'amount_cents', i.total_cents, 'currency', 'EUR', 'voided', false))
     from public.invoices i where i.id = pg_temp.u(601)),
  'the old invoice of the Swiss site is listed with its facts; the Belgian one, in the same currency, is not');
select pg_temp.old_invoice(603, 'OLD-3', '2025-04-01', 'Zürich', pg_temp.u(401), 'CH', true);
select pg_temp.old_invoice(604, 'OLD-4', '2025-05-01', 'Genève', pg_temp.u(499), 'CH');
select is((select string_agg(r ->> 'number' || ':' || (r ->> 'voided'), ' ' order by o)
             from jsonb_array_elements(pg_temp.foreign_list(1, 101)::jsonb -> 'rows') with ordinality x(r, o)),
  'OLD-4:false OLD-3:true OLD-1:false', 'newest first, and a voided one is marked');
select is((select r ->> 'site' from jsonb_array_elements(pg_temp.foreign_list(1, 101)::jsonb -> 'rows') r
            where r ->> 'number' = 'OLD-4'), 'Genève', 'a site removed since is named as the invoice froze it');
select is(pg_temp.foreign_list(1, 101, ', null, 2')::jsonb - 'rows',
  jsonb_build_object('total', 3, 'next', pg_temp.u(603)), 'a page says how many there are and where the next one starts');
select is((select jsonb_build_object('numbers', jsonb_agg(r ->> 'number'), 'next', max(l.j ->> 'next'))
             from (select pg_temp.foreign_list(1, 101, format(', %L, 2', pg_temp.u(603)))::jsonb as j) l,
                  jsonb_array_elements(l.j -> 'rows') r),
  '{"numbers": ["OLD-1"], "next": null}'::jsonb, 'the next page continues after it and is the last');
select is(pg_temp.foreign_list(2, 101), 'ERR DKN01 you may not read the invoices of this business',
  'a member who reads only their own invoices is refused');
select is(pg_temp.foreign_list(1, 102), 'ERR DKN01 you may not read the invoices of this business',
  'and so is somebody of another business');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(301), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01');
select is(pg_temp.foreign_list(2, 102)::jsonb ->> 'total', '0', 'the house sees none of the other business''s invoices');
-- the owner's own session, held by an assistant: its token names a client
create function pg_temp.delegated_list() returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'client_id', 'x')::text, true);
  return public.invoices_from_foreign_sites_v1(pg_temp.u(101))::text;
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
select is(pg_temp.delegated_list(), 'ERR DKN01', 'an assistant''s session is refused, the owner''s too');

select * from finish();
rollback;
