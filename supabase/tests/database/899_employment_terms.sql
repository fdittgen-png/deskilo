-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Dated employment terms, bank accounts and the two pay rights: what an old switch became, what is in force on the business's
-- own day, who reads and writes what, one refusal for each right, a stale and an overlapping revision, a request sent
-- again, the switch, engagements, the exports, the erasure of a membership; and after every command the books as before.
-- Two sessions at once are scripts/employment_terms_race.sh. Rolled back.
begin;
select plan(97);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-000038560' || lpad(n::text, 3, '0'))::uuid;
$$;
-- as person n, by an assistant when [p_assistant]: the statement's text, or the refusal's state, sentence and detail
create function pg_temp.run_as(n int, p_sql text, p_assistant boolean default false) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_assistant then jsonb_build_object('client_id', 'an-assistant') else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(v_detail, ''));
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- a command as person n: the revision it wrote, for an account with the outcome of the check, or its refusal
create function pg_temp.cmd(n int, p_sql text) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(n, p_sql);
begin
  if v like 'ERR%' then return v; end if;
  return coalesce(v::jsonb ->> 'revision',
                  concat_ws(' ', v::jsonb ->> 'account_revision', v::jsonb ->> 'validation', v::jsonb ->> 'validation_detail'));
end $f$;
create function pg_temp.closed() returns text language sql immutable as $$ select 'ERR DKN01 this page is closed to you' $$;
-- a day of the first business's calendar, [k] days from its today
create function pg_temp.d(k int) returns date language sql stable as $$ select public.workspace_today(pg_temp.u(101)) + k $$;

-- 1 the owner; 2 the co-owner; 3 an administrator; 4 reads pay; 5 manages pay; 6 Emil, employed; 7 paused; 8 departed; 9 a
-- person outside; 10 a member, once switched to not employed; 11 the owner of another business, 12 its employee; 13 a
-- second employee; 14 erases their membership
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pay3856-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 14) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_regime_confirmed_at,
                               feature_flags, role_permissions) values
  (pg_temp.u(101), 'Ahead of UTC', 'FR', 'EUR', 'Pacific/Kiritimati', pg_temp.u(1), 'not_subject', now(),
   '{"employees": true, "customRoles": true, "coOwner": true, "services": true, "sessions": true, "moneyTab": true, "invoicing": true,
     "accountingBook": true, "purchases": true, "supplyExpenses": true}', '{}'),
  (pg_temp.u(102), 'Behind UTC', 'FR', 'EUR', 'Pacific/Pago_Pago', pg_temp.u(11), 'not_subject', now(), '{"employees": true}', '{}'),
  (pg_temp.u(103), 'Own list of rights', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'not_subject', now(),
   '{"employees": true, "coOwner": true}', '{"co_owner": ["manageMembers"]}'),
  (pg_temp.u(104), 'Feature off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'not_subject', now(),
   '{"services": true, "sessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status)
select pg_temp.u(m), pg_temp.u(w), pg_temp.u(p), p in (1, 11), p in (1, 3, 11), case when p = 2 then 'active' else 'none' end, s
  from (values (201, 101, 1, 'active'), (202, 101, 2, 'active'), (203, 101, 3, 'active'), (204, 101, 4, 'active'),
               (205, 101, 5, 'active'), (206, 101, 6, 'active'), (207, 101, 7, 'paused'), (208, 101, 8, 'exited'),
               (210, 101, 10, 'active'), (213, 101, 13, 'active'), (214, 101, 14, 'active'), (211, 102, 11, 'active'),
               (212, 102, 12, 'active'), (231, 103, 1, 'active'), (232, 103, 2, 'active'), (236, 103, 6, 'active'),
               (241, 104, 1, 'active'), (246, 104, 6, 'active')) x (m, w, p, s);
insert into public.workspace_roles (id, workspace_id, key, permissions, names, active, builtin) values
  (pg_temp.u(301), pg_temp.u(101), 'sees_pay', '{viewPay}', '{"en": "Sees pay"}', true, false),
  (pg_temp.u(302), pg_temp.u(101), 'manages_pay', '{managePay}', '{"en": "Manages pay"}', true, false);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
  (pg_temp.u(101), pg_temp.u(301), pg_temp.u(204)), (pg_temp.u(101), pg_temp.u(302), pg_temp.u(205));

-- a supplier's bill that is owed and a payment reported to them, so that the books are not empty
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio', '111', 'FR', true);
insert into public.suppliers (id, workspace_id, supplier_number, name, status, country_code) values
  (pg_temp.u(402), pg_temp.u(101), '1', 'Printer', 'active', 'FR');
insert into public.purchase_documents (id, workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind)
values (pg_temp.u(403), pg_temp.u(101), 'bill', 'EUR', pg_temp.u(402), 'B-1', '2026-03-10', pg_temp.u(201), 'unpaid');
do $$ begin
  perform public.purchase_write_lines(pg_temp.u(101), pg_temp.u(403), '[{"gross_cents": 1000, "net_cents": 1000, "tax_cents": 0, "recoverable_tax_cents": 0, "recognition_kind": "operating"}]');
end $$;
update public.purchase_documents set state = 'pending' where id = pg_temp.u(403);
update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u(201), decided_at = '2026-03-11 10:00+01' where id = pg_temp.u(403);
insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
values (pg_temp.u(101), pg_temp.u(403), 'supplier', pg_temp.u(402), 1000, 'EUR');
insert into public.outgoing_payments (workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method, reported_paid_on, state, actor_member_id, request_id)
values (pg_temp.u(101), 'supplier', pg_temp.u(402), 'EUR', 640, 'bank_transfer', '2026-03-12', 'reported', pg_temp.u(201), pg_temp.u(404));
-- the postings, the purchase obligations and the outgoing payments of the first business, as one text
create function pg_temp.books() returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  v := (public.compute_postings(pg_temp.u(101), pg_temp.u(401), '2020-01-01', '2035-12-31') -> 'postings')::text
    || (select jsonb_agg(to_jsonb(o) order by o.id)::text from public.purchase_obligations o where o.workspace_id = pg_temp.u(101))
    || (select coalesce(jsonb_agg(to_jsonb(o) order by o.id), '[]')::text from public.outgoing_payments o where o.workspace_id = pg_temp.u(101));
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create temp table books (at int primary key, state text not null);
grant execute on all functions in schema pg_temp to authenticated;

-- the switch as an app of the last release left it, and what the migration makes of it
insert into public.member_employment (member_id, employed) values
  (pg_temp.u(206), true), (pg_temp.u(210), false), (pg_temp.u(246), true);
-- BEGIN UPGRADE 1356_employment_terms.sql
-- who was marked as employed is employed, since nobody knows when; who was not has no terms
insert into public.employment_terms (workspace_id, member_id, revision, term_id, cause)
select m.workspace_id, m.id, 1, gen_random_uuid(), 'carried_over'
  from public.member_employment e join public.members m on m.id = e.member_id
 where e.employed and m.status <> 'customer';
-- END UPGRADE

select ok(pg_temp.books() like '%1000%' and pg_temp.books() like '%"amount_cents": 640%',
  'the books hold the bill and the payment');
select is(public.role_default_permissions('co_owner'), public.role_permission_catalog(),
  'a co-owner holds the whole catalogue by default');
select ok('viewPay' = any (public.role_permission_catalog()) and 'managePay' = any (public.role_permission_catalog()),
  'both rights are in the catalogue');
select ok(not (public.role_default_permissions('admin') && array['viewPay', 'managePay']) and public.role_default_permissions('member') = '{}',
  'an administrator and a member hold neither by default');
select is((select string_agg(p.n || ':' || pg_temp.run_as(p.n, format('select concat_ws(''/'', public.has_permission(%L, ''viewPay''), public.has_permission(%L, ''managePay''))', pg_temp.u(101), pg_temp.u(101))), ' ' order by p.n) from (values (1), (2), (3), (4), (5), (6), (10)) p (n)), '1:t/t 2:t/t 3:f/f 4:t/f 5:f/t 6:f/f 10:f/f',
  'the owner and the co-owner hold both, every other role only what it was given');
select is(pg_temp.run_as(2, format('select concat_ws(''/'', public.has_permission(%L, ''viewPay''), public.has_permission(%L, ''managePay''))', pg_temp.u(103), pg_temp.u(103))), 'f/f',
  'a co-owner whose rights a business has listed itself gains none');
select is((select default_on from public.feature_registry_entries where feature_key = 'employees'), false,
  'the feature is off until asked for');
select is((select string_agg(concat_ws(' ', right(member_id::text, 3), revision, state, cause, coalesce(valid_from::text, '-'), coalesce(monthly_amount_minor::text, '-'), coalesce(changed_by::text, '-')), ', ' order by member_id) from public.employment_terms where workspace_id in (pg_temp.u(101), pg_temp.u(104))), '206 1 stated carried_over - - -, 246 1 stated carried_over - - -',
  'an old true is an employment with an unknown start and no amount, an old false is none');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L)::text', pg_temp.u(206))), 'true',
  'the switch answers true for the old true');
select is(pg_temp.run_as(6, format('select public.member_employment_status(%L)::text', pg_temp.u(206))), 'true',
  'and to the person themselves');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L)::text', pg_temp.u(210))), 'false',
  'and false for the old false');
insert into books select 12, pg_temp.books();
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L, false)::text', pg_temp.u(206))), 'false',
  'the switch takes its own employment back');
select is(pg_temp.books(), (select state from books where at = 12),
  'the switch: the postings, the obligations and the payments are as before');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L, true)::text', pg_temp.u(206))), 'true',
  'and gives it again');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L, false)::text', pg_temp.u(246))), 'false',
  'with the feature off the switch works the same');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L, true)::text', pg_temp.u(246))), 'true',
  'both ways');
select is(pg_temp.run_as(3, format('select public.member_employment_status(%L, false)::text', pg_temp.u(206))), 'ERR P0001 employment unavailable',
  'an administrator still does not see the switch');
select is(pg_temp.run_as(6, format('select public.member_employment_status(%L, false)::text', pg_temp.u(206))), 'ERR P0001 owner required',
  'and the person does not set it');
insert into books select 19, pg_temp.books();
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, ''monthly'', 28, ''A-7'')::text', pg_temp.u(101), pg_temp.u(901), pg_temp.u(206), 3, (select term_id from public.employment_terms where member_id = pg_temp.u(206) and revision = 3), pg_temp.d(-40), null, 250000::bigint, null::text)), '4',
  'the unknown start is corrected to a day, with an amount');
select is(pg_temp.books(), (select state from books where at = 19),
  'a correction: the postings, the obligations and the payments are as before');
select is((pg_temp.run_as(5, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0) -> 'terms' -> 0 ->> 'currency_code', 'EUR',
  'an amount without a currency is in the currency of the business');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L, false)::text', pg_temp.u(206))), 'ERR DKO01 use the employment page employment_page',
  'the switch does not end terms with a date');
select is((select max(revision) from public.employment_terms where member_id = pg_temp.u(206)), 4,
  'and changed nothing');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L, true)::text', pg_temp.u(206))), 'true',
  'on, where it is on, is no change');
insert into books select 25, pg_temp.books();
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(902), pg_temp.u(206), 4, null, pg_temp.d(20), null, 0::bigint, 'usd'::text)), '6',
  'terms from a coming day end the open ones before them on that day');
select is(pg_temp.books(), (select state from books where at = 25),
  'a raise from next month: the postings, the obligations and the payments are as before');
select is((select string_agg(concat_ws(' ', x ->> 'standing', x ->> 'monthly_amount_minor', x ->> 'currency_code', (x ->> 'valid_until')::date - pg_temp.d(0)), ', ' order by o) from jsonb_array_elements((pg_temp.run_as(5, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0) -> 'terms') with ordinality y (x, o)), 'in_force 250000 EUR 20, coming 0 USD',
  'today the first are in force, the raise is coming, and an amount of zero is kept as zero');
select is((select string_agg(public.employment_on(pg_temp.u(206), pg_temp.d(k))::text, ' ' order by k) from unnest(array[-41, -40, 19, 20]) k), 'false true true true',
  'the first day counts, and there is no gap between two terms');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(903), pg_temp.u(206), 4, null, pg_temp.d(60), null, 1::bigint, null::text)), 'ERR DKO05 the employment changed since it was read employment_changed',
  'who follows a revision that is no longer the last is told that it changed');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(904), pg_temp.u(206), 6, null, pg_temp.d(5), pg_temp.d(30), 1::bigint, null::text)), 'ERR DKO01 these terms overlap others of the same person employment_overlap',
  'terms that overlap others are refused');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(905), pg_temp.u(206), 6, null, null, null, 1::bigint, null::text)), 'ERR DKO01 terms have a first day, and end after it employment_dates',
  'new terms have a first day');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(906), pg_temp.u(206), 6, null, pg_temp.d(90), pg_temp.d(90), 1::bigint, null::text)), 'ERR DKO01 terms have a first day, and end after it employment_dates',
  'and end after it');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(907), pg_temp.u(206), 6, null, pg_temp.d(90), null, -1::bigint, null::text)), 'ERR DKO01 an amount is zero or more, in a currency employment_amount',
  'an amount below zero is refused');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, 32, null)::text', pg_temp.u(101), pg_temp.u(908), pg_temp.u(206), 6, null, pg_temp.d(90), null, 1::bigint, null::text)), 'ERR DKO01 the pay basis, the number or the due day does not fit employment_details',
  'a due day is a day of a month');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(909), pg_temp.u(206), 6, pg_temp.u(1), pg_temp.d(90), null, 1::bigint, null::text)), 'ERR DKO01 no such terms of this person employment_term_unknown',
  'a correction names terms there are');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(902), pg_temp.u(206), 4, null, pg_temp.d(20), null, 0::bigint, 'usd'::text)), '6',
  'the same request again gives the same answer');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(902), pg_temp.u(206), 4, null, pg_temp.d(21), null, 0::bigint, 'usd'::text)), 'ERR DKG07 this request id was already used for a different request',
  'and is not taken for another');
select is(left(pg_temp.cmd(1, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(902), pg_temp.u(206), 4, null, pg_temp.d(20), null, 0::bigint, 'usd'::text)), 9), 'ERR DKG31',
  'nor for the request of another person');
select is((select max(revision) from public.employment_terms where member_id = pg_temp.u(206)), 6,
  'none of these wrote a revision');
insert into books select 40, pg_temp.books();
select is(pg_temp.cmd(5, format('select public.employment_end_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(910), pg_temp.u(206), 6, pg_temp.d(20))), '7',
  'an end takes back what would begin on that day');
select is(pg_temp.books(), (select state from books where at = 40),
  'the end: the postings, the obligations and the payments are as before');
select is((select string_agg(public.employment_on(pg_temp.u(206), pg_temp.d(k))::text, ' ' order by k) from unnest(array[19, 20]) k), 'true false',
  'the day named is the first one not employed');
select is(pg_temp.cmd(5, format('select public.employment_end_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(911), pg_temp.u(206), 7, pg_temp.d(20))), 'ERR DKO01 no terms of this person last until that day employment_nothing_to_end',
  'an end that ends nothing is refused');
select is(pg_temp.cmd(5, format('select public.employment_end_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(912), pg_temp.u(206), 6, pg_temp.d(3))), 'ERR DKO05 the employment changed since it was read employment_changed',
  'and one that follows an earlier revision is told that it changed');
select is((select string_agg(revision || state, ' ' order by revision) from public.employment_terms where member_id = pg_temp.u(206)), '1stated 2withdrawn 3stated 4stated 5stated 6stated 7withdrawn',
  'the history holds every revision');
select is(pg_temp.cmd(1, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(920), pg_temp.u(208), 0, null, '2031-01-01', '2031-02-01', null::bigint, null::text)), '1',
  'terms without an amount, for somebody who has left');
select is((select string_agg(public.employment_on(pg_temp.u(208), k)::text, ' ' order by k) from unnest(array['2030-12-31', '2031-01-01', '2031-01-31', '2031-02-01']::date[]) k), 'false true true false',
  'they hold through the last day of the month and not on the first of the next');
select is(pg_temp.cmd(1, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(921), pg_temp.u(208), 1, (select term_id from public.employment_terms where member_id = pg_temp.u(208)), '2031-01-01', '2031-01-31', null::bigint, null::text)), '2',
  'their end is corrected');
select is(public.employment_on(pg_temp.u(208), '2031-01-31'), false,
  'and the corrected end counts');
select is(pg_temp.run_as(1, format('select public.member_employment_status(%L, true)::text', pg_temp.u(208))), 'ERR DKO01 use the employment page employment_page',
  'the switch does not begin an employment where terms are stated for later');
select is(pg_temp.cmd(1, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(922), pg_temp.u(213), 0, null, pg_temp.d(0), null, null::bigint, null::text)), '1',
  'terms from today in a business fourteen hours ahead of UTC');
select is(pg_temp.cmd(11, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(102), pg_temp.u(923), pg_temp.u(212), 0, null, pg_temp.d(0), null, null::bigint, null::text)), '1',
  'and from the same day in one eleven behind');
select is(((pg_temp.run_as(1, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(213)))::jsonb -> 'items' -> 0) ->> 'employed') || ' ' || ((pg_temp.run_as(11, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(102), pg_temp.u(212)))::jsonb -> 'items' -> 0) ->> 'employed'), 'true false',
  'it is today in the first and still to come in the second: the day is that of the business');
insert into books select 53, pg_temp.books();
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(930), pg_temp.u(206), 0, 'Emil E', 'FR76 3000 6000 0112 3456 7890 189', 'agrifrpp')), '1 valid ',
  'an account that passes the check');
select is(pg_temp.books(), (select state from books where at = 53),
  'the bank account: the postings, the obligations and the payments are as before');
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(931), pg_temp.u(206), 0, 'Emil E', 'DE1', '')), 'ERR DKO05 the bank account changed since it was read account_changed',
  'who follows an account that is no longer the last is told that it changed');
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(932), pg_temp.u(206), 1, 'Emil E', 'FR76 3000 6000 0112 3456 7890 188', '')), '2 invalid iban_checksum',
  'one that does not pass is kept with what the check said');
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(933), pg_temp.u(206), 2, '', '', '')), '3 cleared ',
  'and an account is taken back');
select is((pg_temp.run_as(4, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0) ->> 'account_given', 'false',
  'then none is given');
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(934), pg_temp.u(206), 3, 'Emil E', 'FR7630006000011234567890189', '')), '4 valid ',
  'and given again');
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(935), pg_temp.u(206), 4, 'Emil E', 'FR76 3000 6000 0112 3456 7890 189', '')), '4 valid ',
  'the same account again is no new revision');
select is((select string_agg(k, ' ' order by k) from jsonb_object_keys((pg_temp.run_as(4, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0)) k), 'account_given employed history member_id revision terms',
  'viewPay reads the terms and whether an account is given');
select is((select string_agg(k, ' ' order by k) from jsonb_object_keys((pg_temp.run_as(5, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0)) k), 'account account_given account_history account_revision employed history member_id revision terms',
  'managePay reads the account too');
select is((pg_temp.run_as(6, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0), (pg_temp.run_as(1, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0),
  'the person reads of themselves what the owner reads');
select is(pg_temp.run_as(2, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(103), pg_temp.u(236)))::jsonb -> 'items', jsonb_build_array(jsonb_build_object('member_id', pg_temp.u(236), 'account_given', false)),
  'a co-owner without either right is told whether an account is given, and nothing else');
select is(pg_temp.run_as(2, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(103), null::uuid)), pg_temp.closed(),
  'and is not given the list');
select is((select string_agg(right(x ->> 'member_id', 3) || ':' || (x ? 'history') || ':' || (x ? 'account'), ' ' order by x ->> 'member_id') from jsonb_array_elements(pg_temp.run_as(4, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), null::uuid))::jsonb -> 'items') x), '206:false:false 208:false:false 213:false:false',
  'the list names everybody with terms, a departed one too, without history and account');
select is(pg_temp.run_as(3, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206))), pg_temp.closed(),
  'an administrator finds the page closed');
select is(pg_temp.run_as(10, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206))), pg_temp.closed(),
  'a member finds the page closed');
select is(pg_temp.run_as(7, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(207))), pg_temp.closed(),
  'a paused person, of themselves, finds the page closed');
select is(pg_temp.run_as(8, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(208))), pg_temp.closed(),
  'a departed person, of themselves, finds the page closed');
select is(pg_temp.run_as(9, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206))), pg_temp.closed(),
  'a person outside finds the page closed');
select is(pg_temp.run_as(11, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206))), pg_temp.closed(),
  'the owner of another business finds the page closed');
select is(pg_temp.run_as(10, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), null::uuid)), pg_temp.closed(),
  'a member is not given the list');
select is(pg_temp.run_as(4, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(212))), pg_temp.closed(),
  'a person of another business is refused in the same words');
select is(pg_temp.run_as(4, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(999))), pg_temp.closed(),
  'and so is one who does not exist');
select is(pg_temp.run_as(6, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(104), pg_temp.u(246))), pg_temp.closed(),
  'with the feature off the page is closed, to the person too');
select is(pg_temp.run_as(1, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)), true), pg_temp.closed(),
  'an assistant reads nothing');
select is((select string_agg(distinct x, '|') from (values (pg_temp.cmd(4, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 7, null, pg_temp.d(90), null, 1::bigint, null::text))),
    (pg_temp.cmd(3, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 7, null, pg_temp.d(90), null, 1::bigint, null::text))),
    (pg_temp.cmd(6, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 7, null, pg_temp.d(90), null, 1::bigint, null::text))),
    (pg_temp.cmd(4, format('select public.employment_end_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 7, pg_temp.d(3)))),
    (pg_temp.cmd(6, format('select public.employment_end_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 7, pg_temp.d(3)))),
    (pg_temp.cmd(4, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 4, 'X', '', ''))),
    (pg_temp.cmd(6, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 4, 'X', '', ''))),
    (pg_temp.cmd(9, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(206), 7, null, pg_temp.d(90), null, 1::bigint, null::text))),
    (pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(212), 1, null, pg_temp.d(90), null, 1::bigint, null::text))),
    (pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(999), 0, 'X', '', ''))),
    (pg_temp.cmd(5, format('select public.employment_end_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(212), 1, pg_temp.d(3)))),
    (pg_temp.cmd(1, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(104), pg_temp.u(940), pg_temp.u(246), 3, null, pg_temp.d(90), null, 1::bigint, null::text)))) v (x)), pg_temp.closed(),
  'nobody writes without managePay, the person themselves neither, nor of a person who is not here, nor with the feature off');
select is((select string_agg(distinct pg_temp.run_as(1, s, true), '|') from unnest(array[
    format('select public.employment_term_save_v1(%L, %L, %L, 7, null, %L)::text', pg_temp.u(101), pg_temp.u(941), pg_temp.u(206), pg_temp.d(90)),
    format('select public.employment_end_v1(%L, %L, %L, 7, %L)::text', pg_temp.u(101), pg_temp.u(941), pg_temp.u(206), pg_temp.d(3)),
    format('select public.employee_bank_save_v1(%L, %L, %L, 4, null, null, null)::text', pg_temp.u(101), pg_temp.u(941), pg_temp.u(206))]) s), pg_temp.closed(),
  'an assistant writes nothing');
select is((select string_agg(left(pg_temp.run_as(1, 'select count(*)::text from public.' || t), 9), ' ') from unnest(array['employment_terms', 'employee_bank_revisions']) t), 'ERR 42501 ERR 42501',
  'no client reads the tables');
select throws_ok($$update public.employment_terms set valid_until = null$$, 'DKO01', null, 'a revision is never changed');
select throws_ok($$delete from public.employee_bank_revisions$$, 'DKO01', null, 'nor deleted');
select is(left(pg_temp.run_as(1, format('select public.session_practitioner_save_v1(%L, null, ''P'', '''', ''{}'', ''[]'', null, %L)::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object('kind', 'employee', 'member_id', pg_temp.u(206)) || jsonb_build_object('valid_from', pg_temp.d(20))))), 200), 'ERR DKO01 this person has no terms of employment on the first day of the engagement employee_without_terms',
  'an engagement as an employee needs terms on its first day');
select ok(left(pg_temp.run_as(1, format('select public.session_practitioner_save_v1(%L, null, ''P'', '''', ''{}'', ''[]'', null, %L)::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object('kind', 'employee', 'member_id', pg_temp.u(206)) || jsonb_build_object('valid_from', pg_temp.d(19))))), 200) not like 'ERR%',
  'and is taken on a day they hold');
select ok(left(pg_temp.run_as(1, format('select public.session_practitioner_save_v1(%L, null, ''P'', '''', ''{}'', ''[]'', null, %L)::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object('kind', 'employee', 'member_id', pg_temp.u(206)) || jsonb_build_object('valid_from', pg_temp.d(0))))), 200) not like 'ERR%',
  'and from the business''s today');
select is(left(pg_temp.run_as(1, format('select public.session_practitioner_save_v1(%L, null, ''P'', '''', ''{}'', ''[]'', null, %L)::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object('kind', 'employee', 'member_id', pg_temp.u(208)) || jsonb_build_object('valid_from', pg_temp.d(0))))), 200), 'ERR DKO01 this person has no terms of employment on the first day of the engagement employee_without_terms',
  'and refused where the terms are still to come');
select ok(left(pg_temp.run_as(1, format('select public.session_practitioner_save_v1(%L, null, ''P'', '''', ''{}'', ''[]'', null, %L)::text', pg_temp.u(104), jsonb_build_array(jsonb_build_object('kind', 'employee', 'member_id', pg_temp.u(241)) || jsonb_build_object('valid_from', pg_temp.d(0))))), 200) not like 'ERR%',
  'with the feature off nothing changes');
select ok(pg_temp.run_as(1, format('select public.session_practitioner_engagements_v1(%L)::text', pg_temp.u(104))) like '%"employed": false%' and pg_temp.run_as(1, format('select public.session_practitioner_engagements_v1(%L)::text', pg_temp.u(101))) like '%"employed": true%',
  'the engagements still say who is employed');
select is((select string_agg(right(x ->> 'member_id', 3), ' ') from jsonb_array_elements(pg_temp.run_as(6, format('select public.export_my_data(%L)::text', pg_temp.u(101)))::jsonb -> 'employee_bank_revisions') x), '206 206 206 206',
  'a person''s own export carries every revision of their account');
select is((select string_agg(distinct right(x ->> 'member_id', 3), ' ') || ' ' || count(*) from jsonb_array_elements(pg_temp.run_as(6, format('select public.export_my_data(%L)::text', pg_temp.u(101)))::jsonb -> 'employment_terms') x), '206 7',
  'and of their terms, of nobody else');
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(950), pg_temp.u(214), 0, 'Erik', 'FR7630006000011234567890189', '')), '1 valid ',
  'somebody with an account');
select is(pg_temp.cmd(5, format('select public.employment_term_save_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, null, null, null)::text', pg_temp.u(101), pg_temp.u(951), pg_temp.u(214), 0, null, pg_temp.d(-5), null, 100::bigint, null::text)), '1',
  'and terms');
select is(pg_temp.run_as(14, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))), '',
  'erases their membership');
select is((select concat_ws(' ', (select count(*) from public.employee_bank_revisions where member_id = pg_temp.u(214)), (select count(*) from public.purchase_requests where result ->> 'subject_id' = pg_temp.u(214)::text and operation = 'employee_bank_save'), (select count(*) from public.employment_terms where member_id = pg_temp.u(214)))), '0 0 1',
  'the account and the request that stated it are gone, the terms are kept');
select is(pg_temp.cmd(5, format('select public.employee_bank_save_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(952), pg_temp.u(214), 0, 'Erik', 'FR7630006000011234567890189', '')), 'ERR DKO01 this person erased their membership account_erased',
  'and no account is stated for them any more');
select is((pg_temp.run_as(5, format('select public.employment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(206)))::jsonb -> 'items' -> 0) ->> 'account_given', 'true',
  'the others keep theirs');

select * from finish();
rollback;
