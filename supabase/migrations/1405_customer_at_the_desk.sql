-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two functions of the server and no signature that changes. An app of the last release finds and books these customers
--  through the calls it makes today, and shows the name each answer carries.)
--
-- The desk finds every customer. Somebody added for an invoice, and a guest who bought a pass online, stand in members with
-- the status customer, and the desk read the status active only: it found nobody and made a second record of the person.
--
--   * session_bookable says whom the business may book into a class or an appointment. The search, the customers page, the
--     booking and everything the desk does for a person afterwards ask it.
--   * A customer is no part of the directory: the search finds one for whoever books for anyone, and for a teacher whose own
--     client they are. The right to see the directory finds the active members, as before, and no customer.
--   * session_person_name says what that person is called, wherever a booked person is named.
--   * An online guest buys and reserves a class where the business takes requests: the way to join is read for them too.
--
-- Being booked by the business is no membership: a customer gets no login, no role, no place in the directory, no desk, no
-- office and no door by it. members_customer_frozen, members_select and the triggers customer_subject_refused stay as they are.
-- A record that is not booked is refused as before (DKO08, not_allowed), and nothing says why.

-- ── the question and the name ───────────────────────────────────────────────────────────────────────────────────────

-- Whether the business may book this record into a class or an appointment: an active member, or a billing customer who is
-- kept, not archived, and a person by name. A company alone attends nothing.
create or replace function public.session_bookable(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.members m
                   left join public.billing_parties b on b.member_id = m.id
                  where m.workspace_id = p_workspace_id and m.id = p_member_id
                    and (m.status = 'active'
                         or (m.status = 'customer' and not m.one_time and b.member_id is not null and b.archived_at is null
                             and btrim(b.first_name || b.last_name) <> '')));
$$;
revoke execute on function public.session_bookable(uuid, uuid) from public, anon, authenticated;

-- The name of a person who is booked: their account's, then the one the business keeps for them, then the person of their
-- billing record. A customer is asked the other way round: the only kept name a customer can carry is the number the
-- server gave a guest before they said who they are ("Guest 1a2b3c4d"), and the billing record says who they are.
create or replace function public.session_person_name(p_member public.members)
returns text language sql stable security definer set search_path = public as $$
  select coalesce(nullif(public.account_display_name(p_member.user_id), ''),
                  case when p_member.status = 'customer' then b.person end,
                  nullif(p_member.managed_name, ''), b.person, '')
    from (select (select nullif(btrim(btrim(x.first_name) || ' ' || btrim(x.last_name)), '')
                    from public.billing_parties x where x.member_id = p_member.id) as person) b;
$$;
revoke execute on function public.session_person_name(public.members) from public, anon, authenticated;

-- ── who acts for whom ───────────────────────────────────────────────────────────────────────────────────────────────

-- Whether the caller may book, move and cancel for this person: the business for whomever it may book, a member for
-- themselves. One who left, or was archived, is booked by nobody.
-- restates 1078
create or replace function public.session_may_act_for(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select not public.mcp_is_delegated()
     and public.session_bookable(p_workspace_id, p_member_id)
     and (public.has_permission(p_workspace_id, 'manageReservations')
          or public.has_permission(p_workspace_id, 'manageServices')
          or (public.has_permission(p_workspace_id, 'makeReservations')
              and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                           and m.user_id = auth.uid())))
$$;
revoke execute on function public.session_may_act_for(uuid, uuid) from public, anon, authenticated;

-- The person of a booking at the desk: a record the caller may book, or a new client by name.
-- restates 1199
create or replace function public.session_client_of(p_workspace_id uuid, p_member_id uuid, p_client jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
begin
  if p_member_id is not null then
    if not public.session_bookable(p_workspace_id, p_member_id)
       or not (public.session_books_for_anyone(p_workspace_id)
               or public.session_may_act_for(p_workspace_id, p_member_id)
               or public.session_client_is_mine(p_workspace_id, p_member_id)) then
      perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
    end if;
    return p_member_id;
  end if;
  if p_client is null then
    perform public.refuse('DKO08', '{"reason": "client_name"}'::jsonb, 'a client or a new client''s name is needed');
  end if;
  return public.session_client_create(p_workspace_id, p_client);
end;
$$;
revoke execute on function public.session_client_of(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── the functions that ask the two ──────────────────────────────────────────────────────────────────────────────────

-- [p_old] replaced everywhere in [p_def], or null when it does not stand there exactly [p_times] times.
create or replace function pg_temp.replace_all(p_def text, p_old text, p_new text, p_times int)
returns text language sql immutable as $f$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) = p_times
              then replace(p_def, p_old, p_new) end
$f$;
revoke execute on function pg_temp.replace_all(text, text, text, int) from public, anon;

-- One and the same change in each of them: the name comes from session_person_name, and where the status active asked
-- whether the person may be booked, session_bookable is asked. The numbers say how often each stands there. A function
-- with no second number asks for no status, or for its caller's.
do $patch$
declare
  v record;
  v_def text;
begin
  for v in select * from (values
      -- the search, for the app and for an assistant
      ('public.session_clients_core(uuid, text)'::regprocedure, 1, 1),
      -- the customers page, the whole desk's and a teacher's
      ('public.session_desk_customers_v1(uuid)'::regprocedure, 2, 2),
      -- the answer of a booking at the desk, of a walk-in and of an appointment for a client
      ('public.session_book_for_client_v1(uuid, uuid, uuid, uuid, jsonb)'::regprocedure, 1, 1),
      ('public.session_walk_in_core(uuid, uuid, uuid, uuid, jsonb)'::regprocedure, 1, 0),
      ('public.appointment_book_for_client_core(uuid, uuid, uuid, uuid, timestamptz, jsonb)'::regprocedure, 1, 0),
      -- the roster, once for the name and once for its order, and what is still owed for a course
      ('public.session_roster_core(uuid, uuid)'::regprocedure, 2, 0),
      ('public.session_course_owed(uuid, uuid)'::regprocedure, 1, 0),
      -- the requests the desk decides, the people an absence touches, the passes about to end
      ('public.session_join_requests_v1(uuid, uuid, boolean)'::regprocedure, 1, 0),
      ('public.absence_sessions_v1(uuid, uuid)'::regprocedure, 1, 0),
      ('public.passes_ending_on(uuid, date)'::regprocedure, 0, 1),
      ('public.passes_ending_v1(uuid)'::regprocedure, 1, 1)) x (fn, names, gates)
  loop
    v_def := pg_get_functiondef(v.fn);
    if v.names > 0 then
      v_def := pg_temp.replace_all(v_def, $o$coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')$o$,
                                   'public.session_person_name(m)', v.names);
    end if;
    if v.gates > 0 then
      v_def := pg_temp.replace_all(v_def, $o$m.status = 'active'$o$, 'public.session_bookable(p_workspace_id, m.id)', v.gates);
    end if;
    if v_def is null then
      raise exception '1405: the name or the status is not found as often as expected in %', v.fn using errcode = 'P0001';
    end if;
    execute v_def;
  end loop;
end
$patch$;

-- The search: the right to see the directory reaches the active members only. Whoever has it and books for nobody could not
-- book a customer either.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.replace_all(pg_get_functiondef('public.session_clients_core(uuid, text)'::regprocedure),
    $o$and (v_all or public.session_client_is_mine(p_workspace_id, m.id))$o$,
    $n$and ((v_all and (m.status <> 'customer' or public.session_books_for_anyone(p_workspace_id)))
                    or public.session_client_is_mine(p_workspace_id, m.id))$n$, 1);
  if v_def is null then
    raise exception '1405: the reach of session_clients_core is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── how a person joins, asked for a guest ──────────────────────────────────────────────────────────────────────────

-- Where the business takes requests, a booking asks how its class is joined. The setting was read for members only, so an
-- online guest could neither buy nor reserve any class there. It is now read as the other rules of a booking are.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.replace_all(pg_get_functiondef('public.session_rule_setting(uuid, text)'::regprocedure),
    $o$'sessions.guest_purchases'])$o$, $n$'sessions.guest_purchases', 'sessions.join_mode'])$n$, 1);
  if v_def is null then
    raise exception '1405: the list of session_rule_setting is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- How a person joins this session: directly, or by a request. The session decides, then its service, then the business.
-- restates 1257
create or replace function public.session_join_mode(p_s public.sessions)
returns text language sql stable security definer set search_path = public as $$
  select case when not public.feature_effective(p_s.workspace_id, 'sessionRequests') then 'direct'
              else coalesce(p_s.join_mode, sv.session_join,
                            public.session_rule_setting(p_s.workspace_id, 'sessions.join_mode') #>> '{}', 'direct') end
    from public.services sv where sv.workspace_id = p_s.workspace_id and sv.id = p_s.service_id
$$;
revoke execute on function public.session_join_mode(public.sessions) from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1405);
