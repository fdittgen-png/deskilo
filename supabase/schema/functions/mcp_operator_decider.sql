-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_operator_decider()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user uuid;
begin
  select user_id into v_user from public.platform_admins order by added_at, user_id limit 1;
  if v_user is null then
    select user_id into v_user from public.instance_delegates
     where status = 'active' order by granted_at, user_id limit 1;
  end if;
  return jsonb_build_object('kind', 'operator',
                            'display_name', public.mcp_person_name(v_user),
                            'me', v_user is not null and v_user = auth.uid());
end;
$function$
