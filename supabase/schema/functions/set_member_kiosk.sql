-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_kiosk(p_member_id uuid, p_is_kiosk boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_member public.members;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member'; end if;
  if not public.has_permission(v_member.workspace_id, 'operateKiosk') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  if v_member.is_owner then raise exception 'the owner cannot be a kiosk'; end if;
  if p_is_kiosk then
    perform public.require_feature(v_member.workspace_id, 'kioskMode');
  end if;
  if v_member.co_owner <> 'none' then
    raise exception 'a co-owner cannot be a kiosk';
  end if;
  update public.members set is_kiosk = p_is_kiosk where id = p_member_id;
end;
$function$
