-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4806, #4807 (1150): a guest the organiser may not invite is named in the refusal; the 20 open invitations of one
-- organiser to one guest have their own reason; a meeting's link is an https address with a host and no space. Rolled
-- back.
begin;
select plan(6);

create or replace function pg_temp.u(p text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000048060' || p)::uuid $$;
grant execute on function pg_temp.u(text) to authenticated;
-- the refusal's code and detail, or null when it went through
create or replace function pg_temp.refusal(p_sql text) returns text language plpgsql as $$
declare v_detail text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(v_detail, '');
end $$;
grant execute on function pg_temp.refusal(text) to authenticated;
create or replace function pg_temp.save(p_link text, p_guests uuid[], p_days int default 1) returns text
language sql as $$
  select pg_temp.refusal(format(
    'select public.me_meeting_save_v1(null, %L, %L::timestamptz, %L::timestamptz, %L, %L, %L, %L::uuid[])',
    'Review', date_trunc('day', now()) + make_interval(days => p_days, hours => 10),
    date_trunc('day', now()) + make_interval(days => p_days, hours => 11), '', p_link, '', p_guests))
$$;
grant execute on function pg_temp.save(text, uuid[], int) to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(p), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'meet4806-' || p || '@deskilo.test', '', now(), now(), now()
  from unnest(array['a1', 'a2', 'a3']) p;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u('b1'), 'Meet 4806', 'FR', 'EUR', 'Europe/Paris', pg_temp.u('a1'));
-- the organiser a1 shares the business with the guest a2; a3 shares nothing with a1
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u('b1'), pg_temp.u('a1'), true, true, 'active', '2026-01-01'),
  (pg_temp.u('b1'), pg_temp.u('a2'), false, false, 'active', '2026-01-01');

select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u('a1'), 'role', 'authenticated')::text, true);
set local role authenticated;

select is(pg_temp.save('', array[pg_temp.u('a3')]),
          'DKN03 ' || json_build_object('reason', 'guest_unavailable', 'guest', pg_temp.u('a3'))::text,
          'a guest the organiser may not invite is named in the refusal');

select ok((select bool_and(pg_temp.save('', array[pg_temp.u('a2')], d) is null) from generate_series(1, 20) d),
          'twenty open invitations to one guest go through');
select is(pg_temp.save('', array[pg_temp.u('a2')], 21),
          'DKN03 ' || json_build_object('reason', 'guest_invitations_cap', 'guest', pg_temp.u('a2'))::text,
          'the twenty-first has its own reason, naming the guest');

select is(left(pg_temp.save('https://', null), 5), 'DKN02', 'https:// alone is no address');
select is(left(pg_temp.save('https://my room', null), 5), 'DKN02', 'nor is an address with a space');
select is(pg_temp.save('https://meet.example/room?id=1', null), null, 'an https address with a host is a link');

select * from finish();
rollback;
