-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.leave_workspace(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_was public.members;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  -- a stranger, or who left before, changes nothing here and is told nothing; the lock lets a second press find the first
  select m.* into v_was from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status <> 'exited' for update;
  if not found then return; end if;
  perform public.rest_lets_person(p_workspace_id);
  update public.members set status = 'exited'
  where workspace_id = p_workspace_id and user_id = auth.uid();
  if v_was.status in ('active', 'paused') then
    perform public.record_applied_event(p_workspace_id, 'member_left', v_was.id, v_was.id,
      jsonb_build_object('bookings', (select count(*) from public.reservations r
         where r.workspace_id = p_workspace_id and r.member_id = v_was.id and r.status = 'reserved'
           and r.starts_at > public.business_now(p_workspace_id))));
  end if;
  perform set_config('deskilo.rest_lets', '', true);
end;
$function$
