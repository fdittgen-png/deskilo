-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4896 (1174): a card tender's reference is six symbols a cashier keys in on the terminal: none of 0, O, 1, I or L, the
-- same in the answer and in the stored tender, a different one for each card tender of the business, and a reference the
-- business already holds is never stored twice. A retried request answers the same reference. Rolled back.
begin;
select plan(6);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create or replace function pg_temp.newdraft(p_req int, p_ref text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req),
    '{"source_ref": "' || p_ref || '", "lines": [{"description": "Haircut", "quantity": "1", "unit_price": "12.00", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]}')),
    'receipt_id')
$f$;
create or replace function pg_temp.treq(p_req int, p_receipt uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tender_request_v1(%L, %L, %L, %L, %s)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, 'card', 1200))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cref-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Counter ref', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);

select set_config('t.ra', pg_temp.newdraft(1101, 'r-1'), false);
select set_config('t.a', pg_temp.treq(1102, current_setting('t.ra')::uuid), false);
select set_config('t.b', pg_temp.treq(1202, pg_temp.newdraft(1201, 'r-2')::uuid), false);
select ok(pg_temp.f(current_setting('t.a'), 'provider_key') ~ '^[A-HJKMNP-Z2-9]{6}$',
          'the reference is six symbols to key in, none of 0, O, 1, I or L: ' || current_setting('t.a'));
select is((select provider_key from public.counter_tenders where id = pg_temp.f(current_setting('t.a'), 'tender_id')::uuid),
          pg_temp.f(current_setting('t.a'), 'provider_key'), 'the tender stores the reference the answer gives');
select isnt(pg_temp.f(current_setting('t.b'), 'provider_key'), pg_temp.f(current_setting('t.a'), 'provider_key'),
            'another card tender of the business has another reference');
select is(pg_temp.f(pg_temp.treq(1102, current_setting('t.ra')::uuid), 'provider_key'), pg_temp.f(current_setting('t.a'), 'provider_key'),
          'the same request again answers the same reference');
select throws_ok(
  format($q$insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, provider_key, request_id)
            select workspace_id, receipt_id, part + 10, 'card', 100, 'requested', provider_key, gen_random_uuid()
              from public.counter_tenders where id = %L$q$, pg_temp.f(current_setting('t.a'), 'tender_id')),
  '23505', null, 'a reference the business already holds is never stored twice');
select is(length(public.counter_tender_key(pg_temp.u(101))), 6, 'a new reference is drawn for the business');

select * from finish();
rollback;
