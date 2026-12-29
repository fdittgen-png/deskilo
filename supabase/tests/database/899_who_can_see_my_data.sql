-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who can see my data: for one member, each person of the business and two outside it, "stands on the list" equals "reads the
-- row" -- the row is really read as that person -- for the money, the managed profile, the personal details, the pay, the
-- client records and the record of who looked. The owner, an administrator without the money right, a co-owner who issues
-- invoices, a member with the right through a role, a paused, a waiting and a departed one, a role put aside, a row without
-- an account. A grant that ends and a role that is put aside are gone at once; a line that does not apply is absent; an
-- assistant gets no name from the lines about people outside, pay and records. The rule about a managed profile answers for
-- every pair what it answered as one function. With 500 active members the lists agree with the question asked one by one.
-- Rolled back.
begin;
select plan(46);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005747' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n, by an assistant when [p_assistant]: the statement's text, or the refusal's state
create function pg_temp.run_as(n int, p_sql text, p_assistant boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_assistant then jsonb_build_object('client_id', 'an-assistant') else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the whole answer Mia (4) gets
create function pg_temp.answer(p_assistant boolean default false) returns jsonb language sql as $f$
  select pg_temp.run_as(4, format('select public.who_can_access_me(%L)::text', pg_temp.u(101)), p_assistant)::jsonb
$f$;
-- the people on the line [p_key] of Mia's answer, by number; null when the line is absent
create function pg_temp.listed(p_key text) returns text language sql as $f$
  select case when a ? p_key then coalesce((select string_agg((right(e, 4)::int - 200)::text, ' ' order by right(e, 4))
                                              from jsonb_array_elements_text(a -> p_key) e), '') end
    from (select pg_temp.answer() as a) x
$f$;
-- whether person n really reads Mia's [p_what]
create function pg_temp.reads(n int, p_what text) returns boolean language plpgsql as $f$
declare
  v_ws uuid := pg_temp.u(101);
  v_mia uuid := pg_temp.u(204);
begin
  return case p_what
    when 'invoices' then pg_temp.run_as(n, format('select count(*) from public.invoices where member_id in (%L, %L)', v_mia, pg_temp.u(230)))::int > 0
    when 'profile' then pg_temp.run_as(n, format('select public.managed_identity_of(%L)::text', v_mia)) not like 'ERR%'
    when 'personal' then pg_temp.run_as(n, format('select count(*) from public.profiles where id = %L', pg_temp.u(4)))::int > 0
      or pg_temp.run_as(n, format('select (public.member_profiles(%L, array[%L::uuid]) -> 0) ?| array[''operational'', ''birthday'']', v_ws, pg_temp.u(4))) = 'true'
    when 'pay' then pg_temp.run_as(n, format('select (public.employment_terms_v1(%L, %L) #> ''{items,0}'') ? ''terms''', v_ws, v_mia)) = 'true'
    when 'client_records' then exists (select 1 from public.client_records r where r.member_id = v_mia
      and pg_temp.run_as(n, format('select public.client_record_read_v1(%L, %L)::text', v_ws, r.id)) not like 'ERR%')
    when 'members_admin' then pg_temp.run_as(n, format('select count(*) from public.data_access_log where subject_member_id = %L', v_mia))::int > 0
    when 'negotiations' then pg_temp.run_as(n, format('select public.may_view_member_negotiations(%L)', v_mia)) = 'true'
  end;
end $f$;
-- everybody but Mia who really reads it, by number: the members (1 to 17), or the people outside (18 to 20)
create function pg_temp.readers(p_what text, p_from int default 1, p_to int default 17) returns text language sql as $f$
  select coalesce(string_agg(n::text, ' ' order by n), '') from generate_series(p_from, p_to) n where n <> 4 and pg_temp.reads(n, p_what)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 an administrator whose role holds no money right; 3 the co-owner, who issues invoices; 4 Mia, who asks; 5 with
-- the rights through a role of the business; 6 paused, 9 waiting and 10 departed, with the same role; 7 a member; 8 with a role
-- that was put aside; 11 named by Mia's profile; 12 looks after privacy; 13 has an appointment with Mia; 14 wrote a sensitive
-- record; 15 reads records, but none of Mia's; 16 wrote a note in one; 17 keeps all records. Outside: 18 and 19 hold a grant,
-- 20 held one. 221 has the same role as 5 and no account.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sees-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 20) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_regime_confirmed_at,
                               feature_flags, role_permissions) values
  (pg_temp.u(101), 'Who sees Mia', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'not_subject', now(),
   '{"customRoles": true, "coOwner": true, "services": true, "sessions": true, "clientRecords": true, "employees": true, "moneyTab": true,
     "invoicing": true, "accountingBook": true, "billingCustomers": true, "standaloneInvoicing": true}',
   '{"admin": ["manageMembers"], "co_owner": ["issueInvoices"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 2, case when n = 3 then 'active' else 'none' end,
       case n when 6 then 'paused' when 9 then 'pending' when 10 then 'exited' else 'active' end, '2026-01-01'
  from generate_series(1, 17) n;
insert into public.members (id, workspace_id, user_id, status, origin, managed_name, joined_at) values
  (pg_temp.u(221), pg_temp.u(101), null, 'active', 'delegated', 'No Account', '2026-01-01');
insert into public.workspace_roles (id, workspace_id, key, permissions, names, active, builtin) values
  (pg_temp.u(301), pg_temp.u(101), 'office', '{viewFinances,viewPersonalData,viewPay}', '{"en": "Office"}', true, false),
  (pg_temp.u(302), pg_temp.u(101), 'office_before', '{viewFinances,viewPersonalData,viewPay,manageMembers,administerClientRecords}', '{"en": "Office before"}', false, false),
  (pg_temp.u(303), pg_temp.u(101), 'privacy', '{managePrivacy}', '{"en": "Privacy"}', true, false),
  (pg_temp.u(304), pg_temp.u(101), 'care', '{readClientRecords}', '{"en": "Care"}', true, false),
  (pg_temp.u(305), pg_temp.u(101), 'archive', '{administerClientRecords}', '{"en": "Archive"}', true, false);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(r), pg_temp.u(m)
  from (values (301, 205), (301, 206), (301, 209), (301, 210), (301, 221), (302, 208), (303, 212), (304, 213), (304, 214), (304, 215), (304, 216),
               (305, 217)) x (r, m);
update public.members set managed_access = jsonb_build_object('roles', jsonb_build_array('owner'), 'members', jsonb_build_array(pg_temp.u(211)))
 where id = pg_temp.u(204);
update public.profiles set first_name = 'Olga', last_name = 'Outside' where id = pg_temp.u(18);
update public.profiles set first_name = '', last_name = '', company = '' where id = pg_temp.u(19);

-- Mia's invoice, and one on a record that was joined with hers; a grant for each, and one that was withdrawn
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(230), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked');
insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                             issuer_name, signature, period, issued_at, kind, source, service_date, due_on)
select pg_temp.u(101), pg_temp.u(m), pg_temp.u(201), 'SEES-' || m, 'S', '[]', 1000, 'EUR', 'Mia', 'Who sees Mia', 'Owner', 'sig', null, '2026-10-01',
       'full', 'standalone', '2026-10-01', '2026-10-15' from unnest(array[204, 230]) m;
insert into public.billing_access_grants (id, workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at, revoked_at, revoked_by_user_id) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(204), pg_temp.u(411), pg_temp.u(1), pg_temp.u(18), now(), null, null),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(230), pg_temp.u(412), pg_temp.u(1), pg_temp.u(19), now(), null, null),
  (pg_temp.u(403), pg_temp.u(101), pg_temp.u(204), pg_temp.u(413), pg_temp.u(1), pg_temp.u(20), now(), now(), pg_temp.u(1)),
  -- invited, and nobody has accepted
  (pg_temp.u(404), pg_temp.u(101), pg_temp.u(204), pg_temp.u(414), pg_temp.u(1), null, null, null, null);
-- joined as records_join_v1 marks it
do $d$ begin
  perform set_config('deskilo.records_joining', 'on', true);
  update public.members set joined_into = pg_temp.u(204) where id = pg_temp.u(230);
  perform set_config('deskilo.records_joining', '', true);
end $d$;
insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category) values
  (pg_temp.u(101), pg_temp.u(201), pg_temp.u(204), 'profile');

-- ── before there is a record or pay of hers ─────────────────────────────────────────────────────────────────────────────
select is(pg_temp.answer() ? 'pay', false, 'without terms or an account of hers the answer has no line about pay');
select is(pg_temp.answer() ? 'client_records', false, 'and without a record none about client records');

insert into public.employment_terms (workspace_id, member_id, revision, term_id, valid_from, cause) values
  (pg_temp.u(101), pg_temp.u(204), 1, pg_temp.u(420), '2026-01-01', 'carried_over');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(501), pg_temp.u(101), 'Consultation', 0, 60, 'appointment', 1, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values (pg_temp.u(502), pg_temp.u(101), 'Pia', pg_temp.u(213));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(502), pg_temp.u(501));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(503), pg_temp.u(101), pg_temp.u(501), pg_temp.u(502), date_trunc('hour', now()) + interval '3 days',
   date_trunc('hour', now()) + interval '3 days 1 hour', 1, 'appointment', 'scheduled');
do $d$
begin
  -- Mia books it herself
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(4), 'role', 'authenticated')::text, true);
  insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
    (pg_temp.u(504), pg_temp.u(101), pg_temp.u(503), pg_temp.u(204), 'booked');
  perform set_config('request.jwt.claims', '', true);
end $d$;
insert into public.retention_policies (id, workspace_id, name, basis, category) values
  (pg_temp.u(601), pg_temp.u(101), 'Care notes', 'The practice''s own rule', 'sensitive');
insert into public.client_records (id, workspace_id, member_id, purpose, category, retention_policy_id, retention_policy_version, author_member_id) values
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(204), 'Follow-up', 'operational', null, null, pg_temp.u(217)),
  (pg_temp.u(603), pg_temp.u(101), pg_temp.u(204), 'In confidence', 'sensitive', pg_temp.u(601), 1, pg_temp.u(214));
insert into public.client_record_note_revisions (workspace_id, record_id, member_id, note_id, revision, category, body, author_member_id, written_by_member_id) values
  (pg_temp.u(101), pg_temp.u(602), pg_temp.u(204), pg_temp.u(604), 1, 'operational', 'Came on time', pg_temp.u(216), pg_temp.u(216));

-- ── who stands on the list is who reads ─────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.listed('finances'), '1 3 5', 'money: the owner, who issues invoices, and who has the right through a role');
select is(pg_temp.listed('finances'), pg_temp.readers('invoices'), 'money: on the list are the members who read her invoices');
select is(pg_temp.answer() -> 'billing_documents', '["", "Olga OUTSIDE"]', 'outside: whoever holds a live grant, by name, and one whose account has none');
select is(pg_temp.readers('invoices', 18, 20), '18 19', 'outside: these two read her invoices, on her record and on the one joined with it');
select is(pg_temp.listed('profile'), '1 3 11', 'profile: the place and the person that her profile names');
select is(pg_temp.listed('profile'), pg_temp.readers('profile'), 'profile: on the list are those who read it as its managers');
select is(pg_temp.listed('personal'), '1 3 5 12', 'personal: who reads contact details, for the invoices too, and who looks after privacy');
select is(pg_temp.listed('personal'), pg_temp.readers('personal'), 'personal: on the list are those who read her details or her birthday');
select is(pg_temp.listed('pay'), '1 5', 'pay: who has the right by place or by a role');
select is(pg_temp.listed('pay'), pg_temp.readers('pay'), 'pay: on the list are those who read her terms');
select is(pg_temp.listed('client_records'), '1 13 14 16 17', 'client records: the keepers, the appointment, and who wrote a record or a note');
select is(pg_temp.listed('client_records'), pg_temp.readers('client_records'), 'client records: on the list are those who can open one of hers');
select is(pg_temp.listed('members_admin'), '1 2', 'members: who administers them');
select is(pg_temp.listed('members_admin'), pg_temp.readers('members_admin'), 'members: on the list are those who read who looked at her data');
select is(pg_temp.listed('negotiations'), pg_temp.readers('negotiations'), 'negotiations: on the list are those who may view hers');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(pg_temp.answer()) k),
  'billing_documents client_records finances members_admin messages negotiations pay personal profile reservations', 'the lines of the answer');
select is(pg_temp.answer()::text ~* 'view|manage|issue|appointment|assignment|example.test', false, 'no name of a right, no reason and no address is in the answer');

-- ── an assistant ────────────────────────────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(pg_temp.answer(true)) k),
  'finances members_admin messages negotiations profile reservations', 'an assistant that asks for her gets the lines it had');

-- ── what ends is gone at once ───────────────────────────────────────────────────────────────────────────────────────────
do $d$ begin perform pg_temp.run_as(18, format('select public.billing_access_revoke_v1(%L, ''done'')::text', pg_temp.u(401))); end $d$;
select is(pg_temp.answer() -> 'billing_documents', '[""]', 'a grant given back is gone from the list');
select is(pg_temp.readers('invoices', 18, 20), '19', 'and reads nothing');
do $d$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform public.billing_access_end_all(pg_temp.u(230), 'ended');
  perform set_config('request.jwt.claims', '', true);
end $d$;
select is(pg_temp.answer() ? 'billing_documents', false, 'when the last grant has ended the line is absent');
select is(pg_temp.readers('invoices', 18, 20), '', 'and nobody outside reads');
update public.workspace_roles set active = false where id = pg_temp.u(301);
select is(pg_temp.listed('finances') || ' | ' || pg_temp.listed('personal') || ' | ' || pg_temp.listed('pay'), '1 3 | 1 3 12 | 1', 'a role put aside takes its people off');
select is(pg_temp.readers('invoices') || ' | ' || pg_temp.readers('personal') || ' | ' || pg_temp.readers('pay'), '1 3 | 1 3 12 | 1', 'and they read nothing');
update public.workspace_roles set active = true where id in (pg_temp.u(301), pg_temp.u(302));
select is(pg_temp.listed('finances'), '1 3 5 8', 'roles taken up again bring them back');
select is(pg_temp.listed('members_admin'), pg_temp.readers('members_admin'), 'members: a role that administers them is asked too');
select is(pg_temp.listed('client_records'), pg_temp.readers('client_records'), 'client records: a role that keeps them is asked too');
update public.workspaces set feature_flags = feature_flags || '{"customRoles": false}' where id = pg_temp.u(101);
select is(pg_temp.listed('finances') || ' | ' || pg_temp.listed('personal'), '1 3 | 1 3', 'with roles of the business switched off nobody has a right by one');
select is(pg_temp.readers('invoices') || ' | ' || pg_temp.readers('personal'), '1 3 | 1 3', 'and nobody reads by one');
update public.workspaces set feature_flags = feature_flags || '{"customRoles": true, "employees": false, "clientRecords": false}' where id = pg_temp.u(101);
select is(pg_temp.answer() ?| array['pay', 'client_records'], false, 'with the two functions off their lines are absent');
update public.workspaces set feature_flags = feature_flags || '{"employees": true, "clientRecords": true}' where id = pg_temp.u(101);
update public.members set status = 'paused' where id = pg_temp.u(205);
select is(pg_temp.listed('finances'), '1 3 8', 'who is paused is on no list');
select is(pg_temp.listed('finances'), pg_temp.readers('invoices'), 'and reads nothing');
update public.members set status = 'active' where id = pg_temp.u(205);
update public.session_bookings set state = 'cancelled', cancelled_at = now() where id = pg_temp.u(504);
select is(pg_temp.listed('client_records'), pg_temp.readers('client_records'), 'client records: an appointment that is cancelled opens nothing, and the list says so');
select is(pg_temp.run_as(18, format('select public.who_can_access_me(%L)::text', pg_temp.u(101))), 'ERR DKK28', 'who is no member gets no answer');
select is(pg_temp.run_as(6, format('select public.who_can_access_me(%L)::text', pg_temp.u(101))), 'ERR DKK28', 'nor does a paused one');
select is(pg_temp.answer()::text ~ pg_temp.u(221)::text, false, 'a row without an account reads nothing and is on no list');

-- ── the rule about a managed profile, over all pairs ────────────────────────────────────────────────────────────────────
-- as one function answered before its rule could be asked for another person
create function pg_temp.manages_as_one(p_member_id uuid) returns boolean language sql stable security definer set search_path = public as $f$
  select exists (
    select 1
      from public.members target
      join public.members me
        on me.workspace_id = target.workspace_id
       and me.user_id = auth.uid()
       and me.status = 'active'
     where target.id = p_member_id
       and (
         case when coalesce(target.managed_access->'roles', 'null'::jsonb) = 'null'::jsonb
              then (me.is_owner or me.co_owner = 'active' or me.is_admin)
              else ((target.managed_access->'roles' ? 'owner'
                     and (me.is_owner or me.co_owner = 'active'))
                 or (target.managed_access->'roles' ? 'admin' and me.is_admin))
         end
         or coalesce(target.managed_access->'members', '[]'::jsonb) ? me.id::text
       )
  );
$f$;
do $d$
begin
  update public.members set managed_access = case right(id::text, 1)
      when '1' then '{"roles": ["owner"]}' when '2' then '{"roles": ["admin"]}' when '3' then '{"roles": ["owner", "admin"]}'
      when '5' then jsonb_build_object('roles', '[]'::jsonb, 'members', jsonb_build_array(pg_temp.u(205), pg_temp.u(206)))
      when '6' then jsonb_build_object('members', jsonb_build_array(pg_temp.u(207)))
      when '7' then jsonb_build_object('roles', jsonb_build_array('admin'), 'members', jsonb_build_array(pg_temp.u(203), pg_temp.u(209)))
      when '8' then '{"roles": null}' else managed_access end
   where workspace_id = pg_temp.u(101) and id <> pg_temp.u(204);
end $d$;
create temp table pairs (asker int, target uuid, as_one boolean, now_asked boolean, on_list boolean);
do $d$
declare n int;
begin
  for n in 1..20 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
    insert into pairs select n, m.id, pg_temp.manages_as_one(m.id), public.can_manage_managed_profile(m.id) from public.members m where m.workspace_id = pg_temp.u(101);
  end loop;
  perform set_config('request.jwt.claims', '', true);
end $d$;
select is((select count(*)::int from pairs where as_one is distinct from now_asked), 0, 'the rule answers for every pair what it answered as one function');
select cmp_ok((select count(*)::int from pairs where as_one), '>', 20, 'and many pairs say yes');
select cmp_ok((select count(*)::int from pairs where not as_one), '>', 100, 'and many say no');

-- ── each inner function is asked by functions only ──────────────────────────────────────────────────────────────────────
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('member_may_manage_profile', 'client_record_access_of', 'members_permitted')
            and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')), 3,
  'no app may ask an inner function about somebody else');
select is((select array_agg(p.oid::regprocedure::text) from pg_proc p where p.proname = 'who_can_access_me'), array['who_can_access_me(uuid)'],
  'the answer is about oneself: nobody else can be named');
-- ── the holders read at once are those the question names one by one ────────────────────────────────────────────────────
create function pg_temp.both_ways(p_rights text[]) returns text language sql as $f$
  with one as (select x as permission, m.id as member_id from unnest(p_rights) x, public.members m
                where m.workspace_id = pg_temp.u(101) and m.status = 'active' and m.user_id is not null and public.member_has_permission(m.id, x)),
       at_once as (select * from public.members_permitted(pg_temp.u(101), p_rights))
  select (select count(*) from (table one except table at_once) a) || ' ' || (select count(*) from (table at_once except table one) b)
         || ' ' || ((select count(*) from one) = (select count(*) from at_once))
$f$;
select is(pg_temp.both_ways(public.role_permission_catalog()), '0 0 true', 'every right of the catalogue: the set and the question name the same members');

-- ── 500 active members ──────────────────────────────────────────────────────────────────────────────────────────────────
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sees-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1001, 1485) n;
insert into public.members (id, workspace_id, user_id, status, is_admin, joined_at)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(n), 'active', n % 50 = 0, '2026-01-01' from generate_series(1001, 1485) n;
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(301 + n % 5), pg_temp.u(1000 + n) from generate_series(1001, 1485) n where n % 10 = 1 or n % 25 = 2;
analyze public.members; analyze public.workspace_role_members; analyze public.workspace_roles;
do $t$
declare t0 timestamptz; v_took text := ''; v_ms numeric; v_best numeric; i int;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(4), 'role', 'authenticated')::text, true);
  for i in 1..3 loop
    t0 := clock_timestamp();
    perform public.who_can_access_me(pg_temp.u(101));
    v_ms := round(extract(epoch from clock_timestamp() - t0) * 1000);
    v_took := v_took || ' ' || v_ms;
    v_best := least(v_best, v_ms);
  end loop;
  perform set_config('t.ms', v_took, true);
  perform set_config('t.best', v_best::text, true);
  perform set_config('request.jwt.claims', '', true);
end $t$;
select diag((select count(*) from public.members where workspace_id = pg_temp.u(101) and status = 'active') || ' active members, three answers in ms:' || current_setting('t.ms'));
select is(pg_temp.both_ways(array['viewFinances', 'issueInvoices', 'manageMembers', 'viewNegotiations', 'manageNegotiations', 'viewPersonalData', 'managePrivacy',
  'viewPay', 'managePay', 'readClientRecords', 'administerClientRecords']), '0 0 true', 'with 500 members the set and the question name the same people for every right of the answer');
select cmp_ok(current_setting('t.best')::numeric, '<', 1000::numeric, 'and 500 members are answered in one go: about 100 ms here, as many questions as members take seconds');

select * from finish();
rollback;
