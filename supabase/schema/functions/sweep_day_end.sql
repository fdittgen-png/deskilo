-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sweep_day_end(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- Any active member may trigger the sweep for their own workspace —
  -- the write it performs is the workspace's own configured policy, not
  -- the caller's privilege.
  if not exists (
    select 1 from public.members m
    where m.workspace_id = p_workspace_id
      and m.user_id = auth.uid() and m.status = 'active'
  ) then
    raise exception 'not a member of this workspace';
  end if;

  -- jsonb equality: true only for a stored JSON boolean true — junk
  -- values count as OFF, like the client's resolveEnabledFeatures.
  if not public.feature_operation_allowed(p_workspace_id, 'autoCheckInOut', 'accept_new') then
    return;
  end if;

  -- Attended by decree: the booking held the seat for its whole window.
  update public.reservations
    set checked_in_at = starts_at,
        checked_out_at = ends_at,
        status = 'completed'
    where workspace_id = p_workspace_id
      and status = 'reserved'
      and ends_at < public.business_now(p_workspace_id);

  -- Forgot to leave: close at the reservation's own end, not at public.business_now(p_workspace_id) —
  -- the seat was only theirs until ends_at.
  update public.reservations
    set checked_out_at = ends_at,
        status = 'completed'
    where workspace_id = p_workspace_id
      and status = 'checked_in'
      and ends_at < public.business_now(p_workspace_id);
end;
$function$
