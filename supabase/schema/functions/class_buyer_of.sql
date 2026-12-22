-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_buyer_of(p_workspace uuid, p_account uuid)
 RETURNS members
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_m public.members;
begin
  select * into v_m from public.members m
   where m.workspace_id = p_workspace and m.user_id = p_account and m.status = 'active';
  if v_m.id is null and public.session_rule_setting(p_workspace, 'sessions.guest_purchases') = 'true'::jsonb then
    select * into v_m from public.members m where m.id = public.class_guest_of(p_workspace, p_account);
  end if;
  return v_m;
end;
$function$
