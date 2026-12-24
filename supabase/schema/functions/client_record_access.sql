-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_access(p_workspace_id uuid, p_member_id uuid, p_category text DEFAULT 'operational'::text, p_author_member_id uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_months integer;
begin
  if public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'clientRecords') then
    return null;
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    return null;
  end if;
  if public.has_permission(p_workspace_id, 'administerClientRecords') then
    return 'administrator';
  end if;
  if not public.has_permission(p_workspace_id, 'readClientRecords') then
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
                 and ((not t.taken_over and t.placed_at <= b.created_datetime) or t.placed_by <> auth.uid())
            -- linked to the reader when it was booked, linked by somebody else, or put there with the account by somebody else;
            -- null, nobody known, is not somebody else
            join public.session_practitioner_accounts a on a.practitioner_id = p.id and a.member_id = p.member_id
                 and (a.linked_at <= b.created_datetime or a.linked_by <> auth.uid()
                      or (a.linked_at <= t.placed_at and t.placed_by <> auth.uid()))
           where s.workspace_id = p_workspace_id and s.origin = 'appointment'
             and s.state not in ('draft', 'cancelled', 'expired')
             and b.member_id = p_member_id and b.state in ('booked', 'held', 'attended', 'no_show')
             and p.member_id = v_me
             and (b.created_by_user is distinct from auth.uid()
                  or (b.state = 'attended' and b.checked_in_by is distinct from v_me)));
end;
$function$
