-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_finance_guard(p_workspace_id uuid, p_params text[])
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_p text;
begin
  foreach v_p in array coalesce(p_params, array[]::text[]) loop
    if public.item_group_param_finance(v_p)
       and not (public.has_permission(p_workspace_id, 'manageServices') and public.has_permission(p_workspace_id, 'viewFinances')) then
      raise exception 'not allowed to change what an item costs or sells for' using errcode = 'DKN01';
    end if;
  end loop;
end;
$function$
