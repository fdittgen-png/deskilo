-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_seat_block(p_seat_id uuid, p_blocked_from timestamp with time zone, p_blocked_to timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspaces uuid[];
  v_workspace_id uuid;
begin
  -- The right is established without reading a seat or its dates.
  select array_agg(m.workspace_id) into v_workspaces from public.members m
   where m.user_id = auth.uid() and m.status = 'active'
     and (public.is_owner_of(m.workspace_id)
       or (public.has_permission(m.workspace_id, 'manageReservations')
           and public.feature_operation_allowed(m.workspace_id, 'adminSeatBlocking',
             case when p_blocked_from is null and p_blocked_to is null
                  then 'service_existing' else 'accept_new' end)));
  if v_workspaces is null then
    raise exception 'only the owner, or an admin with the adminSeatBlocking feature, may block seats' using errcode = 'P0001';
  end if;
  select s.workspace_id into v_workspace_id from public.seats s
   where s.id = p_seat_id and s.workspace_id = any(v_workspaces)
     and public.desk_room_visible(s.desk_id);
  if v_workspace_id is null then raise exception 'unknown seat' using errcode = 'P0001'; end if;
  if p_blocked_from is not null and p_blocked_to is not null and p_blocked_to <= p_blocked_from then
    raise exception 'blocked_to must be after blocked_from' using errcode = 'P0001';
  end if;
  update public.seats set blocked_from = p_blocked_from, blocked_to = p_blocked_to
   where id = p_seat_id and workspace_id = v_workspace_id;
end;
$function$
