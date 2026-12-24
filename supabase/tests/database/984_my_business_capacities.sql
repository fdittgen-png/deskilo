-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5171: what each business knows of an account. As "authenticated": Ana is a member of the Atelier and teaches there
-- (one engagement ended, one running, one still to begin) and holds a billing access in the Brew Bar: one answer, two
-- businesses by name, every capacity with its days on the business's own clock. A parted practitioner, a membership left,
-- a request waiting and one refused, a class guest linked by the database, and a guest who only carries her name. The
-- parts of the profile that reach a business follow her own settings and her capacity there. Another account reads its
-- own list and never hers; an assistant, a request without an account and the anonymous role are refused. Rolled back.
begin;
select plan(34);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005171' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as user [n] (with [p_claims] added to the token): its answer, or 'ERR <state>: <message>'
create function pg_temp.as_user(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    case when n is null then '' else (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::jsonb || p_claims)::text end, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
exception when others then
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return 'ERR ' || sqlstate || ': ' || sqlerrm;
end $f$;
-- what user [n] reads
create function pg_temp.mine(n int) returns jsonb language sql as $f$
  select pg_temp.as_user(n, 'select public.my_business_capacities_v1()::text')::jsonb
$f$;
-- the capacities of user [n] in business [ws], one text each: "kind state since until"
create function pg_temp.caps(n int, ws int) returns text language sql as $f$
  select string_agg(concat_ws(' ', c ->> 'kind', c ->> 'state', coalesce(c ->> 'since', '?'), coalesce(c ->> 'until', '-')), ' | ' order by i)
    from jsonb_array_elements(pg_temp.mine(n) -> 'businesses') b,
         jsonb_array_elements(b -> 'capacities') with ordinality x(c, i)
   where b ->> 'workspace_id' = pg_temp.u(ws)::text
$f$;
-- the parts of user [n]'s profile that reach business [ws]
create function pg_temp.parts(n int, ws int) returns text language sql as $f$
  select coalesce((select string_agg(p, ' ' order by i) from jsonb_array_elements_text(b -> 'parts') with ordinality x(p, i)), '')
    from jsonb_array_elements(pg_temp.mine(n) -> 'businesses') b
   where b ->> 'workspace_id' = pg_temp.u(ws)::text
$f$;

-- 1 Ana, 2 the Atelier's owner, 3 the Brew Bar's owner, 4 another account, 5 an account with Ana's name, 6 a plain
-- member of the house Ana asked to join
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'capacity5171-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
update public.profiles set display_name = 'Ana Weber' where id in (pg_temp.u(1), pg_temp.u(5));
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(x.id), x.name, 'FR', 'EUR', x.zone, pg_temp.u(x.owner),
       '{"services": true, "sessions": true, "moneyTab": true, "purchases": true}'
  from (values (101, 'Atelier', 'Europe/Paris', 2), (102, 'Brew Bar', 'America/New_York', 3), (103, 'Cours du soir', 'Europe/Paris', 3),
               (104, 'Dormant', 'Europe/Paris', 3), (105, 'Entry', 'Europe/Paris', 3), (106, 'Foyer', 'Europe/Paris', 3),
               (107, 'Guild', 'Europe/Paris', 3)) x(id, name, zone, owner);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), false, false, 'active', '2024-12-31 23:30+00'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), true, true, 'active', '2024-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2024-01-01'),
  (pg_temp.u(204), pg_temp.u(104), pg_temp.u(1), false, false, 'active', '2025-02-01'),
  (pg_temp.u(205), pg_temp.u(104), pg_temp.u(3), true, true, 'active', '2024-01-01'),
  (pg_temp.u(206), pg_temp.u(105), pg_temp.u(1), false, false, 'pending', '2026-03-01'),
  (pg_temp.u(207), pg_temp.u(105), pg_temp.u(6), false, false, 'active', '2024-01-01'),
  (pg_temp.u(208), pg_temp.u(106), pg_temp.u(1), false, false, 'pending', '2026-03-01'),
  (pg_temp.u(209), pg_temp.u(107), pg_temp.u(4), false, false, 'active', '2025-05-05'),
  (pg_temp.u(210), pg_temp.u(103), pg_temp.u(3), true, true, 'active', '2024-01-01');
update public.members set status = 'exited' where id in (pg_temp.u(204), pg_temp.u(208));

-- Ana teaches at the Atelier; a colleague there carries her name and no account; at the Guild her name alone teaches
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Ana Weber', pg_temp.u(201)),
  (pg_temp.u(302), pg_temp.u(101), 'Ana Weber', null),
  (pg_temp.u(303), pg_temp.u(107), 'Ana Weber', null);
delete from public.session_practitioner_engagements where practitioner_id in (pg_temp.u(301), pg_temp.u(302), pg_temp.u(303));
insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from, valid_until) values
  (pg_temp.u(101), pg_temp.u(301), 'contractor', '2025-01-01', '2025-06-01'),
  (pg_temp.u(101), pg_temp.u(301), 'employee', '2025-06-01', null),
  (pg_temp.u(101), pg_temp.u(301), 'contractor', '2099-01-01', null),
  (pg_temp.u(107), pg_temp.u(303), 'contractor', '2025-01-01', null);

-- the Brew Bar's billing customer, whose documents Ana reads; one she gave back; one invitation nobody accepted
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(220), pg_temp.u(102), null, 'customer', 'delegated', 0, 'blocked'),
  (pg_temp.u(221), pg_temp.u(102), null, 'customer', 'delegated', 0, 'blocked');
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id,
                                          accepted_at, revoked_at, revoked_by_user_id, revoke_reason) values
  (pg_temp.u(102), pg_temp.u(220), gen_random_uuid(), pg_temp.u(3), pg_temp.u(1), '2026-03-02 02:00+00', null, null, ''),
  (pg_temp.u(102), pg_temp.u(221), gen_random_uuid(), pg_temp.u(3), pg_temp.u(1), '2025-03-10 12:00+00', '2025-04-01 01:00+00',
   pg_temp.u(3), 'Capacity reason'),
  (pg_temp.u(107), pg_temp.u(209), gen_random_uuid(), pg_temp.u(4), null, null, null, null, '');

-- a class guest of the evening classes: the database ties the record to Ana; the second only carries her name
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, managed_name) values
  (pg_temp.u(230), pg_temp.u(103), null, 'exited', 'guest', 0, 'blocked', 'Guest a'),
  (pg_temp.u(231), pg_temp.u(107), null, 'exited', 'guest', 0, 'blocked', 'Ana Weber');
insert into public.class_guest_keys (workspace_id, account_id, member_id) values (pg_temp.u(103), pg_temp.u(1), pg_temp.u(230));

-- ── every business once, by name, with what it holds ──
select is((select string_agg(b ->> 'name', ', ' order by i) from jsonb_array_elements(pg_temp.mine(1) -> 'businesses') with ordinality x(b, i)),
  'Atelier, Brew Bar, Cours du soir, Dormant, Entry, Foyer', 'every business that knows the account, once and by name');
select is(pg_temp.caps(1, 101),
  'member holds 2025-01-01 - | practitioner ended 2025-01-01 2025-06-01 | practitioner holds 2025-06-01 - | practitioner ahead 2099-01-01 -',
  'a member who teaches: each engagement on its own, the ended one as ended with its day, the member''s day on the business''s clock');
select is(pg_temp.caps(1, 102), 'billing ended 2025-03-10 2025-03-31 | billing holds 2026-03-01 -',
  'two billing accesses in another business, one given back, on that business''s clock');
select is(pg_temp.caps(1, 103), 'guest holds ' || public.workspace_today(pg_temp.u(103)) || ' -',
  'a guest of a class whose record the database ties to the account');
select is(pg_temp.caps(1, 104), 'member ended 2025-02-01 ' || public.workspace_today(pg_temp.u(104)), 'a membership left is an ended one, with its day');
select is(pg_temp.caps(1, 105), 'request holds 2026-03-01 -', 'a request to join that waits is a request, not a membership');
select is(pg_temp.caps(1, 106), 'request ended 2026-03-01 ' || public.workspace_today(pg_temp.u(106)), 'a request that was refused is no membership that ended');
select is(pg_temp.caps(1, 107), null, 'a name that looks the same is no link: neither as a guest nor as a teacher');

-- ── what is never in the answer ──
select is((select array_agg(distinct k order by k) from jsonb_array_elements(pg_temp.mine(1) -> 'businesses') b, jsonb_object_keys(b) k),
  array['capacities', 'name', 'parts', 'test_side', 'workspace_id'], 'a business carries these and nothing else');
select is((select array_agg(distinct k order by k) from jsonb_array_elements(pg_temp.mine(1) -> 'businesses') b,
    jsonb_array_elements(b -> 'capacities') c, jsonb_object_keys(c) k),
  array['kind', 'since', 'state', 'until'], 'a capacity carries its word and its days: no terms, rate, supplier, note or reason');
select ok(pg_temp.mine(1)::text !~* 'contractor|employee|reason', 'neither the kind of an engagement nor a reason is in it');

-- ── the parts of the profile ──
select is(pg_temp.parts(1, 101), 'identity reachability', 'as the settings stand for an account that never chose');
insert into public.account_field_audience (user_id, field, audience) values
  (pg_temp.u(1), 'about', 'my_spaces'), (pg_temp.u(1), 'contact_channels', 'chosen_spaces'), (pg_temp.u(1), 'presence', 'my_spaces');
insert into public.account_field_audience_spaces (user_id, field, workspace_id, workspace_network_id)
select pg_temp.u(1), 'contact_channels', w.id, w.network_id from public.workspaces w where w.id = pg_temp.u(104);
select is(pg_temp.parts(1, 101), 'identity about presence reachability', 'a part kept to other chosen spaces does not reach this one');
update public.account_field_audience_spaces s set workspace_id = w.id, workspace_network_id = w.network_id
  from public.workspaces w where w.id = pg_temp.u(101) and s.user_id = pg_temp.u(1);
select is(pg_temp.parts(1, 101), 'identity about contact_channels presence reachability', 'and reaches it once it is chosen');
update public.account_field_audience set audience = 'signed_in' where user_id = pg_temp.u(1) and field = 'about';
select is(pg_temp.parts(1, 102), '', 'a business that only bills her reads no part of her profile, whatever the setting allows');
select is(pg_temp.parts(1, 103), '', 'nor does the business of a class guest');
select is(pg_temp.parts(1, 104), '', 'nor does a business she left');
select is(pg_temp.parts(1, 105), '', 'a request waiting where nobody who decides requests is there reaches nobody');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(105), pg_temp.u(3), true, true, 'active');
select is(pg_temp.parts(1, 105), 'identity', 'and its name and photo reach whoever decides the requests');

-- ── a teacher who parted, and one whose engagement was never written ──
update public.session_practitioners set retired_at = '2026-02-10 12:00+00' where id = pg_temp.u(301);
select is(pg_temp.caps(1, 101),
  'member holds 2025-01-01 - | practitioner ended 2025-01-01 2025-06-01 | practitioner ended 2025-06-01 2026-02-10',
  'a parted teacher: what ran ended that day, what had not begun never began');
update public.session_practitioners set retired_at = null where id = pg_temp.u(301);
delete from public.session_practitioner_engagements where practitioner_id = pg_temp.u(301);
select is(pg_temp.caps(1, 101), 'member holds 2025-01-01 - | practitioner holds ? -', 'a teacher without a written engagement, with no day invented');

-- ── whose list it is ──
select is((select string_agg(b ->> 'name', ', ') from jsonb_array_elements(pg_temp.mine(4) -> 'businesses') b), 'Guild',
  'another account reads its own list, and nothing of hers');
select is(pg_temp.mine(5), '{"businesses": []}'::jsonb, 'an account with the same name is known to no business');

-- ── who may ask ──
select is(pg_temp.as_user(1, 'select public.my_business_capacities_v1()::text', '{"client_id": "assistant"}'),
  'ERR P0001: connections are managed in the Deskilo app', 'an assistant is refused');
select is(pg_temp.as_user(null, 'select public.my_business_capacities_v1()::text'), 'ERR P0001: not authenticated', 'no account, no answer');
select ok(not has_function_privilege('anon', 'public.my_business_capacities_v1()', 'execute'), 'the anonymous role may not call it');

-- ── what is hers to end leaves the rest as it was ──
-- a class she booked at the Atelier and an open invoice there, and an open invoice of the Brew Bar
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(401), pg_temp.u(101), 'Drawing', 0, 60, 'class', 8, 'online');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(302), pg_temp.u(401));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(401), pg_temp.u(302), now() + interval '7 days', now() + interval '7 days 1 hour', 8, 'single', 'scheduled');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(501), pg_temp.u(201), 'booked');
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, kind, source, service_date, due_on, issued_at)
select pg_temp.u(x.id), w.id, pg_temp.u(x.member), pg_temp.u(x.issuer), 'C-' || x.id, 'Course', '[]'::jsonb, 1000, 'EUR', 'Ana Weber', w.name,
       'Owner', 'sig', 'full', 'standalone', public.workspace_today(w.id), public.workspace_today(w.id) + 30, now()
  from (values (701, 101, 201, 202), (702, 102, 220, 203)) x(id, ws, member, issuer) join public.workspaces w on w.id = pg_temp.u(x.ws);
-- the booking and the two invoices whole, so that any change to them shows
create function pg_temp.open_things() returns text language sql as $f$
  select (select jsonb_agg(to_jsonb(b) order by b.id)::text from public.session_bookings b where b.id = pg_temp.u(601))
      || (select jsonb_agg(to_jsonb(i) order by i.id)::text from public.invoices i where i.id in (pg_temp.u(701), pg_temp.u(702)))
$f$;
-- an act of hers: 'done', or the refusal
create function pg_temp.act(p_sql text) returns text language sql as $f$ select coalesce(nullif(left(pg_temp.as_user(1, p_sql), 3), 'ERR'), 'refused') $f$;
do $$ begin
  perform set_config('t.open', pg_temp.open_things(), true);
  perform set_config('t.atelier', pg_temp.caps(1, 101), true);
  perform set_config('t.brew', pg_temp.caps(1, 102), true);
  perform set_config('t.account', (select to_jsonb(p)::text from public.profiles p where p.id = pg_temp.u(1)), true);
end $$;
select isnt(pg_temp.act(format('select ''ok'' || public.billing_access_revoke_v1(%L, ''No longer needed'')::text',
              (select id from public.billing_access_grants where financial_subject_id = pg_temp.u(220)))), 'refused', 'she ends her billing access at the Brew Bar');
select ok(pg_temp.caps(1, 102) <> current_setting('t.brew') and pg_temp.caps(1, 102) !~ 'holds', 'it is ended in her list');
select is(pg_temp.caps(1, 101), current_setting('t.atelier'), 'what she is at the Atelier stays');
select isnt(pg_temp.act(format('select ''ok'' || public.leave_workspace(%L)::text', pg_temp.u(101))), 'refused', 'she leaves the membership of the Atelier');
select is(pg_temp.caps(1, 101), 'member ended 2025-01-01 ' || public.workspace_today(pg_temp.u(101)), 'the membership is ended, and the teacher''s record is no longer hers');
select ok(exists (select 1 from public.session_practitioners p where p.id = pg_temp.u(301) and p.member_id is null and p.retired_at is null), 'the business keeps that record');
select is(pg_temp.open_things(), current_setting('t.open'), 'the place she booked and both invoices are as they were');
select is((select to_jsonb(p)::text from public.profiles p where p.id = pg_temp.u(1)), current_setting('t.account'), 'and so is her account');

select * from finish();
rollback;
