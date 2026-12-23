-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4621: the summary of every business a person runs. The caller reads one row per business they own, administer or
-- run (a right of running it), never one where they are a plain member, never another person's; today is each
-- business's own day; a business whose figures they may not read is named with the reason and no figures; a delegated
-- assistant and an anonymous caller read nothing. Rolled back.
begin;
select plan(14);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004621' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the summary row of [ws] as [n] reads it, or 'none'
create function pg_temp.row_of(n int, ws int) returns jsonb language sql as $f$
  select coalesce((select e from jsonb_array_elements(pg_temp.run_as(n, 'select public.my_businesses_summary_v1()::text')::jsonb) e
                    where e ->> 'workspace_id' = pg_temp.u(ws)::text), '"none"'::jsonb)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'summary4621-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
-- 101 runs east of the date line, 102 west of it: at one instant their days differ
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Alpha', 'FR', 'EUR', 'Pacific/Kiritimati', pg_temp.u(1), '{"sessions": true}', '{}'),
  (pg_temp.u(102), 'Beta', 'CH', 'CHF', 'Pacific/Pago_Pago', pg_temp.u(1), '{}', '{}'),
  (pg_temp.u(103), 'Gamma', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{}', '{}'),
  (pg_temp.u(104), 'Delta', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), '{}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), false, true, 'active', '2026-01-01'),
  -- a plain member of Gamma: not a business they run
  (pg_temp.u(203), pg_temp.u(103), pg_temp.u(1), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(3), true, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(104), pg_temp.u(2), true, true, 'active', '2026-01-01');

-- today in Alpha: two bookings (one cancelled is not counted), one booking tomorrow there
insert into public.reservations (workspace_id, member_id, starts_at, ends_at, status, space_label)
select pg_temp.u(101), pg_temp.u(201),
       ((public.workspace_today(pg_temp.u(101)) + d)::timestamp + make_interval(hours => h)) at time zone 'Pacific/Kiritimati',
       ((public.workspace_today(pg_temp.u(101)) + d)::timestamp + make_interval(hours => h + 1)) at time zone 'Pacific/Kiritimati',
       st, 'Desk'
  from (values (0, 9, 'reserved'), (0, 15, 'checked_in'), (0, 11, 'cancelled'), (1, 9, 'reserved')) v(d, h, st);
-- today in Beta: one booking on its own day
insert into public.reservations (workspace_id, member_id, starts_at, ends_at, status, space_label)
values (pg_temp.u(102), pg_temp.u(202),
        (public.workspace_today(pg_temp.u(102))::timestamp + interval '10 hours') at time zone 'Pacific/Pago_Pago',
        (public.workspace_today(pg_temp.u(102))::timestamp + interval '11 hours') at time zone 'Pacific/Pago_Pago',
        'reserved', 'Desk');

select is((select count(*)::int from jsonb_array_elements(pg_temp.run_as(1, 'select public.my_businesses_summary_v1()::text')::jsonb)),
          2, 'the owner of Alpha and administrator of Beta reads two businesses');
select is(pg_temp.row_of(1, 103), '"none"'::jsonb, 'never one where they are a plain member');
select is(pg_temp.row_of(1, 104), '"none"'::jsonb, 'never another person''s business');
select is((pg_temp.row_of(1, 101) ->> 'bookings_today')::int, 2, 'today''s bookings of Alpha, on Alpha''s own day');
select is((pg_temp.row_of(1, 102) ->> 'bookings_today')::int, 1, 'and Beta''s on Beta''s, a day apart');
select isnt(pg_temp.row_of(1, 101) ->> 'day', pg_temp.row_of(1, 102) ->> 'day', 'the two days differ at one instant');
select is(pg_temp.row_of(1, 101) ->> 'currency', 'EUR', 'each business in its own currency');
select is(pg_temp.row_of(1, 102) ->> 'currency', 'CHF', 'never converted');
select is(pg_temp.row_of(1, 101) ->> 'failed', 'false', 'a business read is not failed');

-- staff with a right of running Delta reads it; one whose figures they may not read is named with the reason
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(206), pg_temp.u(104), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.workspaces set role_permissions = '{"member": ["manageReservations"]}' where id = pg_temp.u(104);
select isnt(pg_temp.row_of(3, 104), '"none"'::jsonb, 'staff with a right of running Delta reads it');
select is(pg_temp.row_of(3, 104) ->> 'withheld', 'not_permitted', 'staff who may not read the money is told why');
select is(pg_temp.row_of(3, 104) ->> 'overdue_minor', null, 'and is given no figure');

reset role;
select is((select count(*) from information_schema.routine_privileges
            where routine_name = 'my_businesses_summary_v1' and grantee = 'anon'), 0::bigint,
          'an anonymous caller cannot run it');
select is(pg_get_functiondef('public.my_businesses_summary_v1()'::regprocedure) ~* '57014|query_canceled', false,
  'a call that is cancelled ends as a whole: only a business whose figures are refused is answered around');

select * from finish();
rollback;
