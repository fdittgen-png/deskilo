-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4522 (1013): the payment terms are the business's own profiles, and the due dates read them. The owner keeps the profiles with
-- the right and the feature (a plain member cannot, nor anyone while it is off); a name is kept once, a discount has a percent and
-- its days or neither, a term is 0..365 days; one profile is the default and the default is not retired; a profile is never
-- deleted. A document is due its days after its date, to the end of that month where the profile says so. An invoice is due after
-- its member's profile, else the business's default, else the dunning days; it is frozen at issue. A member's profile is asked for
-- with paymentTermsEdit and written on confirmation; a supplier names an active profile of its business. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004522' || lpad(n::text, 4, '0'))::uuid;
$$;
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
create function pg_temp.save(p_user int, p_ws int, p_body jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.payment_term_profile_save_v1(%L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(p_ws), p_body))
$f$;
-- an invoice of member [p_member] of business [p_ws], issued on 15 January 2026: its maturity as "basis due_on terms_days"
create function pg_temp.issue(p_ws int, p_member int, p_number text) returns text language plpgsql as $f$
declare v_id uuid := gen_random_uuid();
begin
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, issued_at)
  values (v_id, pg_temp.u(p_ws), pg_temp.u(p_member), case p_ws when 102 then pg_temp.u(203) else pg_temp.u(201) end, p_number, 'T', '[]'::jsonb, 1000,
          'EUR', 'A', 'B', 'O', 'sig', '2026-01-15 10:00:00+01');
  return (select basis || ' ' || due_on || ' ' || terms_days from public.invoice_maturities where invoice_id = v_id);
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'terms4522-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Terms 4522', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "paymentTermProfiles": true, "memberPaymentTerms": true, "dunning": true}'),
  (pg_temp.u(102), 'Off 4522', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "paymentTermProfiles": false, "dunning": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(3), false, false, 'active', '2026-01-01');
-- the dunning days both businesses state: 20
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
select public.set_dunning_rules(pg_temp.u(101), '{"levels": 1, "first_after_days": 20, "between_days": 14, "automatic": false}');
select public.set_dunning_rules(pg_temp.u(102), '{"levels": 1, "first_after_days": 20, "between_days": 14, "automatic": false}');

-- ── the rule of a due date ──
select is(public.payment_term_due_on('2026-01-15', 30, false), '2026-02-14'::date, 'a document is due its days after its date');
select is(public.payment_term_due_on('2026-01-15', 30, true), '2026-02-28'::date, 'to the end of that month where the profile says so');

-- ── the owner keeps the profiles ──
select set_config('p.a', pg_temp.save(1, 101, '{"label": "Net 30", "due_days": 30}'), false);
select ok(current_setting('p.a') like '{%', 'the owner adds a profile: ' || current_setting('p.a'));
select is(pg_temp.save(2, 101, '{"label": "Net 10", "due_days": 10}'), 'ERR DKN01', 'a plain member cannot');
select is(pg_temp.save(1, 102, '{"label": "Net 10", "due_days": 10}'), 'ERR DKN01', 'nor can anyone while the feature is off');
select is(pg_temp.save(1, 101, '{"label": " net 30 ", "due_days": 10}'), 'ERR DKX03 label_taken', 'a name is kept once among the active ones');
select is(pg_temp.save(1, 101, '{"label": "Early", "due_days": 30, "discount_percent": 2}'), 'ERR DKX03 discount_invalid',
  'a discount without its days is refused');
select is(pg_temp.save(1, 101, '{"label": "Long", "due_days": 400}'), 'ERR DKX03 days_invalid', 'a term is at most 365 days');
select set_config('p.e', pg_temp.save(1, 101, '{"label": "45 end of month", "due_days": 45, "end_of_month": true, "discount_percent": 2, "discount_days": 10, "late_penalty_rate": 12.5, "recovery_indemnity_minor": 4000, "is_default": true}'), false);
select is(current_setting('p.e')::jsonb ->> 'is_default', 'true', 'a profile is made the default');
select is(pg_temp.save(1, 101, format('{"id": "%s", "is_default": true}', current_setting('p.a')::jsonb ->> 'id')::jsonb)::jsonb ->> 'is_default', 'true',
  'another one is made the default');
select is((select count(*)::int from public.payment_term_profiles where workspace_id = pg_temp.u(101) and is_default), 1, 'and only one is');
select is(pg_temp.run_as(1, format('select public.payment_term_profile_retire_v1(%L, gen_random_uuid(), %L, true)::text', pg_temp.u(101), current_setting('p.a')::jsonb ->> 'id')),
  'ERR DKX03 default_retired', 'the default is not retired');
select throws_ok(format('delete from public.payment_term_profiles where id = %L', current_setting('p.a')::jsonb ->> 'id'), 'DKX03', null,
  'a profile is never deleted');
select is(pg_temp.run_as(3, format('select public.payment_term_profile(%L, null)::text', pg_temp.u(101))), 'ERR DKX03 profile_unknown',
  'a profile is read only by its business');

-- ── the invoice falls due after its profile ──
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
select is(pg_temp.issue(101, 202, 'P-1'), 'document_term 2026-02-14 30', 'an invoice of a member with no profile is due after the default');
select is(pg_temp.issue(102, 204, 'P-2'), 'document_term 2026-02-04 20', 'with the feature off, after the dunning days as before');
select set_config('ev.one', pg_temp.run_as(1, format('select public.request_payment_term_profile_change(%L, %L, ''agreed'')::text', pg_temp.u(202), current_setting('p.e')::jsonb ->> 'id')), false);
select ok(current_setting('ev.one') ~ '^[0-9a-f-]{36}$', 'an admin with paymentTermsEdit asks for a member''s profile: ' || current_setting('ev.one'));
select is(pg_temp.run_as(2, format('select public.request_payment_term_profile_change(%L, %L, '''')::text', pg_temp.u(202), current_setting('p.e')::jsonb ->> 'id')),
  'ERR DKN01', 'the member cannot ask for it');
select is((select payment_term_profile_id from public.members where id = pg_temp.u(202)), null, 'nothing is written while it is pending');
update public.events set status = 'confirmed' where id = current_setting('ev.one')::uuid;
select is((select payment_term_profile_id from public.members where id = pg_temp.u(202)), (current_setting('p.e')::jsonb ->> 'id')::uuid,
  'the confirmation writes the member''s profile');
select is(pg_temp.issue(101, 202, 'P-3'), 'document_term 2026-03-31 75', 'their invoice is due after their profile, to the end of the month');
select pg_temp.save(1, 101, format('{"id": "%s", "due_days": 10, "end_of_month": false}', current_setting('p.e')::jsonb ->> 'id')::jsonb);
select is((select m.due_on from public.invoice_maturities m join public.invoices i on i.id = m.invoice_id where i.number = 'P-3' and i.workspace_id = pg_temp.u(101)),
  '2026-03-31'::date, 'editing the profile never moves an issued invoice');

-- ── the supplier names a profile of its business ──
insert into public.suppliers (id, workspace_id, name, supplier_number) values (pg_temp.u(301), pg_temp.u(101), 'Paper Co', 'S-4522');
update public.workspaces set feature_flags = feature_flags || '{"supplyExpenses": true, "supplierContacts": true}' where id = pg_temp.u(101);
select is(pg_temp.run_as(1, format('select (public.save_supplier_terms_v1(%L, gen_random_uuid(), %L, %L::jsonb) ->> ''payment_term_profile_id'')',
  pg_temp.u(101), pg_temp.u(301), jsonb_build_object('payment_term_profile_id', current_setting('p.a')::jsonb ->> 'id'))),
  current_setting('p.a')::jsonb ->> 'id', 'a supplier names a profile of its business');
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days) values (pg_temp.u(401), pg_temp.u(102), 'p_other', 'Other', 15);
select is(pg_temp.run_as(1, format('select public.save_supplier_terms_v1(%L, gen_random_uuid(), %L, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(301), jsonb_build_object('payment_term_profile_id', pg_temp.u(401)))),
  'ERR DKX03 profile_unknown', 'never a profile of another business');

select * from finish();
rollback;
