-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_access_of(p_workspace_id uuid, p_reader_id uuid, p_member_id uuid, p_category text, p_author_member_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  return (select case when max(s.ends_at) >= public.business_now(p_workspace_id) then 'appointment_upcoming'
                      when max(s.starts_at) >= public.business_now(p_workspace_id) - make_interval(months => v_months) then 'appointment_window' end
            from public.sessions s
            join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
            join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
            join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = l.practitioner_id
            -- led when it was booked, or put there by somebody else; null, nobody known, is not somebody else
            join public.session_teacher_placements t on t.session_id = s.id and t.practitioner_id = p.id
                 and ((not t.taken_over and t.placed_at <= coalesce(b.happened_at, b.created_datetime)) or t.placed_by <> v_user)
           where s.workspace_id = p_workspace_id and s.origin = 'appointment'
             and s.state not in ('draft', 'cancelled', 'expired')
             and b.member_id = p_member_id and b.state in ('booked', 'held', 'attended', 'no_show')
             and p.member_id = v_me
             -- the account counts since the booking, or since somebody else put the teacher there
             and (public.session_practitioner_account_counts(p.id, coalesce(b.happened_at, b.created_datetime))
                  or (t.placed_by <> v_user and public.session_practitioner_account_counts(p.id, t.placed_at)))
             and (b.created_by_user is distinct from v_user
                  or (b.state = 'attended' and b.checked_in_by is distinct from v_me)));
end;
$function$
