-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four inner functions; three functions restated. An app of the last release reads the same four lists of member ids from
--  who_can_access_me and shows the people on them; the new keys it does not know)
--
-- Who can see my data: the answer names the people whom the rows themselves let in.
--
--   * who_can_access_me asks, for every other active member with an account, the question that the rule of the row asks:
--     money viewFinances or issueInvoices; a managed profile the rule of that profile; members manageMembers, the right by
--     which the log of who looked is read and a membership is changed; negotiations as before.
--   * New keys, each only where it applies: billing_documents, the names of the people outside who hold a live grant for
--     the asker's invoices, as billing_access_grants_v1 names them, '' for an account without a name; personal, who reads the
--     asker's contact details or birthday by a right; pay, with employees on and terms or an account of the asker's; and
--     client_records, with client records on and one about the asker, for whom client_record_access lets in now.
--     An assistant that asks for the person gets none of the four.
--   * members_permitted reads the holders of several rights at once by member_has_permission, so that a business of 500 is
--     answered faster than when each member is asked about.
--   * The rules stand once: member_may_manage_profile and client_record_access_of take the person asked about, and
--     can_manage_managed_profile and client_record_access ask them for the signed-in one.

-- Whether this member may manage that member's profile while somebody else keeps it: the roles and people the profile names,
-- or without a list of roles the owner's side and the administrators.
create function public.member_may_manage_profile(p_member public.members, p_target public.members)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_member.workspace_id = p_target.workspace_id and p_member.status = 'active'
     and (
       case when coalesce(p_target.managed_access->'roles', 'null'::jsonb) = 'null'::jsonb
            then (p_member.is_owner or p_member.co_owner = 'active' or p_member.is_admin)
            else ((p_target.managed_access->'roles' ? 'owner'
                   and (p_member.is_owner or p_member.co_owner = 'active'))
               or (p_target.managed_access->'roles' ? 'admin' and p_member.is_admin))
       end
       or coalesce(p_target.managed_access->'members', '[]'::jsonb) ? p_member.id::text
     )
$fn$;
revoke execute on function public.member_may_manage_profile(public.members, public.members) from public, anon, authenticated;
comment on function public.member_may_manage_profile(public.members, public.members) is
  'Whether the first member may manage the profile of the second. For functions only: an app asks can_manage_managed_profile about the signed-in person.';

-- restates 0161: the rule of the profile moved to member_may_manage_profile
create or replace function public.can_manage_managed_profile(p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1
      from public.members target
      join public.members me
        on me.workspace_id = target.workspace_id
       and me.user_id = auth.uid()
       and me.status = 'active'
     where target.id = p_member_id
       and public.member_may_manage_profile(me, target)
  );
$fn$;
revoke execute on function public.can_manage_managed_profile(uuid) from public, anon;
comment on function public.can_manage_managed_profile(uuid) is
  'Whether the signed-in person may manage this member''s profile, by member_may_manage_profile.';

-- The way by which this reader reaches a customer's records of a category now, or null. The reader is a member with an account.
create function public.client_record_access_of(p_workspace_id uuid, p_reader_id uuid, p_member_id uuid, p_category text, p_author_member_id uuid)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_user uuid;
  v_months integer;
begin
  if not public.feature_effective(p_workspace_id, 'clientRecords') then
    return null;
  end if;
  select m.id, m.user_id into v_me, v_user from public.members m
   where m.workspace_id = p_workspace_id and m.id = p_reader_id and m.user_id is not null and m.status = 'active';
  if v_me is null
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    return null;
  end if;
  if public.member_has_permission(v_me, 'administerClientRecords') then
    return 'administrator';
  end if;
  if not public.member_has_permission(v_me, 'readClientRecords') then
    return null;
  end if;
  if p_author_member_id = v_me then
    return 'author';
  end if;
  if exists (select 1 from public.client_record_assignments a
              where a.workspace_id = p_workspace_id and a.member_id = p_member_id and a.assignee_member_id = v_me
                and a.ended_at is null) then
    return 'assignment';
  end if;
  if p_category is distinct from 'operational' then
    return null;
  end if;
  v_months := (public.setting_value(p_workspace_id, 'client_records.access_window_months') #>> '{}')::integer;
  -- the reader's own appointments with the customer, as a linked practitioner: kept, neither cancelled nor expired, and
  -- booked by someone other than the reader (the customer, a scheduler), or attended with a check-in the reader did not
  -- make. A booking the reader made themself, and nothing more, opens nothing.
  return (select case when max(s.ends_at) >= now() then 'appointment_upcoming'
                      when max(s.starts_at) >= now() - make_interval(months => v_months) then 'appointment_window' end
            from public.sessions s
            join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
            join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
            join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = l.practitioner_id
            -- led when it was booked, or put there by somebody else; null, nobody known, is not somebody else
            join public.session_teacher_placements t on t.session_id = s.id and t.practitioner_id = p.id
                 and ((not t.taken_over and t.placed_at <= b.created_datetime) or t.placed_by <> v_user)
           where s.workspace_id = p_workspace_id and s.origin = 'appointment'
             and s.state not in ('draft', 'cancelled', 'expired')
             and b.member_id = p_member_id and b.state in ('booked', 'held', 'attended', 'no_show')
             and p.member_id = v_me
             -- the account counts since the booking, or since somebody else put the teacher there
             and (public.session_practitioner_account_counts(p.id, b.created_datetime)
                  or (t.placed_by <> v_user and public.session_practitioner_account_counts(p.id, t.placed_at)))
             and (b.created_by_user is distinct from v_user
                  or (b.state = 'attended' and b.checked_in_by is distinct from v_me)));
end;
$fn$;
revoke execute on function public.client_record_access_of(uuid, uuid, uuid, text, uuid) from public, anon, authenticated;
comment on function public.client_record_access_of(uuid, uuid, uuid, text, uuid) is
  'By which way a reader reaches a customer''s records of a category now, or null. For functions only: client_record_access asks it for the signed-in person and refuses an assistant.';

-- restates 1366: the ways moved to client_record_access_of, in the same order
create or replace function public.client_record_access(p_workspace_id uuid, p_member_id uuid, p_category text default 'operational', p_author_member_id uuid default null)
returns text language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() then
    return null;
  end if;
  return public.client_record_access_of(p_workspace_id, public.client_record_reader(p_workspace_id), p_member_id, p_category, p_author_member_id);
end;
$fn$;
revoke execute on function public.client_record_access(uuid, uuid, text, uuid) from public, anon;
comment on function public.client_record_access(uuid, uuid, text, uuid) is
  'By which way the signed-in person reaches a customer''s records of a category now, or null; an assistant never does.';

-- Who holds each of these rights now, one row for each right and member: every active member with an account. The rule stays
-- member_has_permission. What it answers depends on a member's place and roles alone, so it is asked once for each
-- combination of them and right, not once for each member: a business has hundreds of members and a handful of combinations.
create function public.members_permitted(p_workspace_id uuid, p_permissions text[])
returns table (permission text, member_id uuid) language sql stable security definer set search_path = public as $fn$
  with alike as materialized (
    select array_agg(m.id) as ids
      from public.members m
      left join lateral (select array_agg(rm.role_id order by rm.role_id) as roles
                           from public.workspace_role_members rm where rm.member_id = m.id) r on true
     where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null
     group by m.is_owner, m.co_owner, m.is_admin, r.roles),
  asked as materialized (
    select p.permission, a.ids
      from alike a cross join (select distinct x from unnest(p_permissions) x) p (permission)
     where public.member_has_permission(a.ids[1], p.permission))
  select k.permission, i.id from asked k cross join lateral unnest(k.ids) i (id)
$fn$;
revoke execute on function public.members_permitted(uuid, text[]) from public, anon, authenticated;
comment on function public.members_permitted(uuid, text[]) is
  'The active members with an account who hold each of these rights now, by member_has_permission. For functions only.';

-- restates 1034: every line but reservations and messages is read anew
create or replace function public.who_can_access_me(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me public.members := public.my_active_member(p_workspace_id);
  -- the asker's record and those joined with it: the one that was kept decides for all
  v_mine uuid[] := public.member_records(v_me.id);
  v_people jsonb;
  v_answer jsonb;
  v_grants jsonb;
begin
  -- the people of each line, read once for all rights
  select coalesce(jsonb_object_agg(l.line, l.ids), '{}'::jsonb) into v_people from (
    select r.line, jsonb_agg(distinct h.member_id) as ids
      from (values ('finances', 'viewFinances'), ('finances', 'issueInvoices'),
                   ('members_admin', 'manageMembers'),
                   ('negotiations', 'viewNegotiations'), ('negotiations', 'manageNegotiations'),
                   -- contact details are read for the invoices too, the birthday by whoever looks after privacy
                   ('personal', 'viewPersonalData'), ('personal', 'issueInvoices'), ('personal', 'managePrivacy'),
                   ('pay', 'viewPay'), ('pay', 'managePay'),
                   ('client_records', 'readClientRecords'), ('client_records', 'administerClientRecords')) r (line, permission)
      join public.members_permitted(p_workspace_id, array['viewFinances', 'issueInvoices', 'manageMembers', 'viewNegotiations',
             'manageNegotiations', 'viewPersonalData', 'managePrivacy', 'viewPay', 'managePay', 'readClientRecords',
             'administerClientRecords']) h on h.permission = r.permission
     where h.member_id <> v_me.id
     group by r.line) l;
  v_answer := jsonb_build_object(
    'finances', coalesce(v_people->'finances', '[]'::jsonb),
    'members_admin', coalesce(v_people->'members_admin', '[]'::jsonb),
    'negotiations', coalesce(v_people->'negotiations', '[]'::jsonb),
    'profile', (select coalesce(jsonb_agg(m.id order by m.id), '[]'::jsonb) from public.members m
                 where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null and m.id <> v_me.id
                   and public.member_may_manage_profile(m, v_me)),
    'reservations', 'all_members',
    'messages', 'participants_only');
  if public.mcp_is_delegated() then
    return v_answer;
  end if;
  v_answer := v_answer || jsonb_build_object('personal', coalesce(v_people->'personal', '[]'::jsonb));
  if public.feature_effective(p_workspace_id, 'employees')
     and (exists (select 1 from public.employment_terms t where t.member_id = any (v_mine))
          or exists (select 1 from public.employee_bank_revisions b where b.member_id = any (v_mine))) then
    v_answer := v_answer || jsonb_build_object('pay', coalesce(v_people->'pay', '[]'::jsonb));
  end if;
  if public.feature_effective(p_workspace_id, 'clientRecords')
     and exists (select 1 from public.client_records r where r.workspace_id = p_workspace_id and r.member_id = any (v_mine)) then
    -- whoever can open one of the records now: by a way to the record itself, or as the author of a note in it. Without one
    -- of the two rights there is no way, so only their holders are asked about.
    v_answer := v_answer || jsonb_build_object('client_records', (
      select coalesce(jsonb_agg(c.id order by c.id), '[]'::jsonb)
        from (select e::uuid as id from jsonb_array_elements_text(coalesce(v_people->'client_records', '[]'::jsonb)) e) c
       where exists (
          select 1 from public.client_records r
           where r.workspace_id = p_workspace_id and r.member_id = any (v_mine)
             and (public.client_record_access_of(p_workspace_id, c.id, r.member_id, r.category,
                                                 case when r.category = 'sensitive' then r.author_member_id end) is not null
                  or exists (select 1 from public.client_record_note_revisions n
                              where n.record_id = r.id and n.author_member_id = c.id
                                and not exists (select 1 from public.client_record_note_revisions l
                                                 where l.note_id = n.note_id and l.revision > n.revision)
                                and public.client_record_access_of(p_workspace_id, c.id, r.member_id, n.category, c.id) is not null)))));
  end if;
  select jsonb_agg(x.name order by x.name collate "C", x.id) into v_grants from (
    select distinct p.id, coalesce(public.profile_full_name(p), '') as name
      from public.billing_access_grants g join public.profiles p on p.id = g.principal_user_id
     where g.workspace_id = p_workspace_id and g.financial_subject_id = any (v_mine) and g.revoked_at is null
       and g.principal_user_id <> v_me.user_id) x;
  return v_answer || case when v_grants is null then '{}'::jsonb else jsonb_build_object('billing_documents', v_grants) end;
end;
$fn$;
revoke execute on function public.who_can_access_me(uuid) from public, anon;
comment on function public.who_can_access_me(uuid) is
  'For the signed-in member: who can see their data in this business now, by the rules of the rows. A line that does not apply is absent; an empty one means nobody else.';

select public.set_deskilo_schema_version(1520);
