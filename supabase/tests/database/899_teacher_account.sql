-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A teacher is linked to the account of an active member, or the link is taken back (session_practitioner_account_v1): by
-- whoever manages the services and the members, both, never by an assistant, over the revision they read. The person finds
-- the class among their own while the link stands, and is told of it, unless they did it themself. Rolled back.
begin;
select plan(39);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00546640' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person n (an assistant acting for them with p_agent): its value, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text, p_agent boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_agent then '{"client_id": "an-assistant"}'::jsonb else '{}'::jsonb end)::text, true);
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
create function pg_temp.revision(p int) returns int language sql stable security definer as $$
  select revision from public.session_practitioners where id = pg_temp.u(p);
$$;
-- person n links teacher p to member m (null: takes the link back) over the revision there is, or p_revision
create function pg_temp.link(n int, p int, m int, p_revision int default null, p_agent boolean default false, w int default 101)
returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(n, format('select public.session_practitioner_account_v1(%L, %L, %L, %L)::text', pg_temp.u(w), pg_temp.u(p),
                                pg_temp.u(m), coalesce(p_revision, pg_temp.revision(p))), p_agent);
  if v like 'ERR%' then return v; end if;
  return coalesce(right(v::jsonb ->> 'member_id', 3), 'nobody')
         || case when (v::jsonb ->> 'revision')::int = pg_temp.revision(p) then '' else ', another revision' end;
end $f$;
-- the classes person n finds under their own
create function pg_temp.own(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select jsonb_array_length(public.session_my_day_v1(%L, now(), now() + interval ''9 days'', true))::text',
                                  pg_temp.u(101)))
$f$;
-- the notices written so far: whom, linked or not, and what became of it
create function pg_temp.told() returns text language sql stable as $f$
  select coalesce(string_agg(right(n.member_id::text, 3) || case when (n.facts ->> 'linked')::boolean then ' linked ' else ' no longer ' end
                             || n.state || coalesce(':' || n.dropped_reason, ''), ', ' order by n.member_id, n.revision), 'nobody')
    from public.session_notices n where n.workspace_id = pg_temp.u(101) and n.kind = 'session_teacher_account'
$f$;
grant execute on all functions in schema pg_temp to authenticated;
do $$ begin
  -- no push configured on this installation: the account entry is what is checked here
  delete from public.push_config;
end $$;

-- 1 the owner; 2 Tom, who manages the services alone; 3 Nora, the members alone; 4 Rob, both; 5 Ana, 6 Ben, teachers; 7 left;
-- 9 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'account5466-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 9) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
select pg_temp.u(w), 'Studio ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o),
       '{"services": true, "sessions": true, "sessionNotices": true, "customRoles": true}',
       '{"member": ["makeReservations", "viewRoster"], "admin": ["manageServices", "manageMembers", "viewRoster"]}'
  from (values (101, 1), (102, 9)) x(w, o);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case n when 9 then 102 else 101 end), pg_temp.u(n), n in (1, 9), n in (1, 4, 9),
       case n when 7 then 'exited' else 'active' end, '2026-01-01' from generate_series(1, 9) n;
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(702), pg_temp.u(101), 'services', array['manageServices', 'viewRoster']),
  (pg_temp.u(703), pg_temp.u(101), 'people', array['manageMembers', 'viewRoster']);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(700 + n), pg_temp.u(200 + n) from unnest(array[2, 3]) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name, public_consent) values
  (pg_temp.u(501), pg_temp.u(101), 'Mila', true), (pg_temp.u(502), pg_temp.u(101), 'Zoe', false), (pg_temp.u(509), pg_temp.u(102), 'Theirs', false);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), now() + interval '2 days', now() + interval '2 days 1 hour', 12, 'single', 'scheduled');

-- ── who may ──
select is(pg_temp.run_as(2, format('select public.has_permission(%1$L, ''manageServices'') || '' '' || public.has_permission(%1$L, ''manageMembers'')', pg_temp.u(101))),
          'true false', 'Tom manages the services and not the members');
select is(pg_temp.run_as(3, format('select public.has_permission(%1$L, ''manageServices'') || '' '' || public.has_permission(%1$L, ''manageMembers'')', pg_temp.u(101))),
          'false true', 'Nora manages the members and not the services');
select is(pg_temp.link(2, 501, 205), 'ERR DKN01', 'without the right to the members: refused');
select is(pg_temp.link(3, 501, 205), 'ERR DKN01', 'without the right to the services: refused');
select is(pg_temp.link(5, 501, 205), 'ERR DKN01', 'with neither: refused');
select is(pg_temp.link(4, 501, 205, null, true), 'ERR DKN01', 'an assistant is refused, whoever it acts for');
select is(pg_temp.link(9, 501, 209), 'ERR DKN01', 'the owner of another business is refused');
select is(pg_temp.link(4, 501, 209), 'ERR DKO01 account_unknown', 'somebody of another business is no account for a teacher');
select is(pg_temp.link(4, 501, 207), 'ERR DKO01 account_unknown', 'nor is a member who left');
select is(pg_temp.link(4, 509, 205), 'ERR DKO01 practitioner_unknown', 'nor is a teacher of another business linked');
select is(pg_temp.link(4, 501, 205, 0), 'ERR DKO05 practitioner_changed', 'a teacher who changed since they were read is refused');
select is(pg_temp.run_as(4, format('update public.session_practitioners set member_id = %L where id = %L returning ''written''', pg_temp.u(205), pg_temp.u(501))),
          'ERR DKO01 member_link_elsewhere', 'and nobody writes the link past the command');
select is(pg_temp.told(), 'nobody', 'a refusal tells nobody');

-- ── linked ──
select is(pg_temp.own(5), '0', 'Ana finds no class under her own');
select is(pg_temp.link(4, 501, 205), '205', 'Rob links Mila to the account of Ana; the answer says the revision she has now');
select is(pg_temp.own(5), '1', 'and Ana finds the class under her own');
select is((select public_consent from public.session_practitioners where id = pg_temp.u(501)), false, 'consent to the public page starts off');
select is(current_setting('deskilo.role_link', true), '', 'the rule on links is closed again');
select is(pg_temp.told(), '205 linked queued', 'she is told');
select is(pg_temp.link(4, 501, 205), '205', 'the same again');
select is(pg_temp.told(), '205 linked queued', 'changes nothing and tells nobody');
select is(pg_temp.link(4, 502, 205), 'ERR DKO01 account_taken', 'one member is one teacher');
select is(coalesce(current_setting('deskilo.role_link', true), ''), '', 'and a refused link leaves the rule closed');
select is((select (public.session_notices_dispatch() -> 'sent')::text), '1', 'the notice goes');
select is((select string_agg(concat_ws(' ', right(e.subject_member_id::text, 3), e.payload ->> 'practitioner', e.payload ->> 'linked', e.status), ', ')
             from public.events e where e.workspace_id = pg_temp.u(101) and e.type = 'session_teacher_account'),
          '205 Mila true applied', 'and stands in her account: which teacher, and that it is hers');
select is(pg_temp.run_as(6, format('select count(*)::text from public.events where workspace_id = %L and type = ''session_teacher_account''', pg_temp.u(101))),
          '0', 'nobody else reads it');

-- ── given to another, taken back ──
select is(pg_temp.link(1, 501, 206), '206', 'the owner links Mila to Ben instead');
select is(concat_ws(' ', pg_temp.own(5), pg_temp.own(6)), '0 1', 'the class is his and no longer hers');
select is(pg_temp.told(), '205 linked sent, 205 no longer queued, 206 linked queued', 'both are told');
update public.session_practitioners set public_consent = true where id = pg_temp.u(501);
select is(pg_temp.link(4, 501, null), 'nobody', 'Rob takes the link back');
select is((select public_consent from public.session_practitioners where id = pg_temp.u(501)), false, 'and the consent Ben gave to the public page ends with it');
select is(pg_temp.own(6), '0', 'Ben no longer finds the class under his own');
select is((select (public.session_notices_dispatch() - 'answered' - 'retried' - 'reminders_queued')::text), '{"sent": 2, "dropped": 1}', 'the notices go');
select is(pg_temp.told(), '205 linked sent, 205 no longer sent, 206 linked dropped:superseded, 206 no longer sent',
          'what was taken back before it went is not told');

-- ── by oneself, while the notices are off, and a retired teacher ──
select is(pg_temp.link(4, 501, 204) || ' ' || pg_temp.link(4, 501, null), '204 nobody', 'Rob links himself and takes it back');
select ok(pg_temp.told() not like '%204%', 'nobody is told what they did themself');
update public.workspaces set feature_flags = feature_flags || '{"sessionNotices": false}' where id = pg_temp.u(101);
select is(pg_temp.link(4, 501, 205) || ' ' || (select count(*) from public.session_notices where member_id = pg_temp.u(205)), '205 2',
          'without the notices of the sessions nobody is told');
update public.session_practitioners set retired_at = now() where id = pg_temp.u(501);
select is(pg_temp.link(4, 501, 206) || ' ' || pg_temp.link(4, 501, null), 'ERR DKO01 practitioner_unknown nobody',
          'a retired teacher gets no other account, and theirs can be taken back');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.link(4, 502, 205), 'ERR DKN01', 'nothing is linked while the sessions are off');

select * from finish();
rollback;
