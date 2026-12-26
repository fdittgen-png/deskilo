-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_level_permission(p_member_id uuid, p_allowed boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_subject public.members;
  v_actor public.members;
begin
  select * into v_subject from public.members where id = p_member_id;
  if v_subject.id is null then raise exception 'unknown member'; end if;
  select * into v_actor from public.members
    where workspace_id = v_subject.workspace_id and user_id = auth.uid()
      and status = 'active' and (is_admin or is_owner
          or public.member_has_permission(members.id, 'manageReservations'));
  if v_actor.id is null then raise exception 'not an admin of this workspace' using errcode = 'DKN01'; end if;
  if p_allowed then
    perform public.require_feature(v_subject.workspace_id, 'levelBooking');
  end if;
  if v_actor.id = v_subject.id then
    raise exception 'cannot change your own level permission';
  end if;
  update public.members set can_reserve_level = p_allowed where id = p_member_id;
end;
$function$
