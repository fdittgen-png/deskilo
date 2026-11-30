-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_member_badge(p_badge_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_ws uuid;
begin
  select workspace_id into v_ws from public.member_badges where id = p_badge_id;
  if v_ws is null then raise exception 'unknown badge'; end if;
  if not public.has_permission(v_ws, 'operateKiosk') then
    raise exception 'not an admin of this workspace' using errcode = 'DKN01';
  end if;
  update public.member_badges set revoked_at = now()
    where id = p_badge_id and revoked_at is null;
end;
$function$
