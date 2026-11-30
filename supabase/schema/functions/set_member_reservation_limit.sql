-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_reservation_limit(p_member_id uuid, p_limit integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_target public.members;
  v_caller public.members;
begin
  select * into v_target from public.members where id = p_member_id;
  if v_target.id is null then raise exception 'unknown member'; end if;
  select * into v_caller from public.members
    where workspace_id = v_target.workspace_id and user_id = auth.uid()
      and status = 'active' and (is_admin or is_owner
          or public.member_has_permission(members.id, 'manageReservations'));
  if v_caller.id is null then
    raise exception 'not an admin of this workspace' using errcode = 'DKN01';
  end if;
  if v_caller.id = v_target.id then
    -- governance, not self-service: nobody tunes their own cap
    raise exception 'cannot set your own reservation limit';
  end if;
  if p_limit is not null and (p_limit < 1 or p_limit > 100) then
    raise exception 'limit must be between 1 and 100 (or null for none)';
  end if;
  update public.members set max_active_reservations = p_limit
    where id = p_member_id;
end;
$function$
