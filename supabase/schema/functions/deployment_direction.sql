-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deployment_direction(p_from uuid, p_to uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_from public.workspaces; v_to public.workspaces;
begin
  select * into v_from from public.workspaces where id = p_from;
  select * into v_to from public.workspaces where id = p_to;
  if v_from.id is null or v_to.id is null then raise exception 'unknown workspace'; end if;
  if v_from.id = v_to.id or v_from.pair_id is null or v_from.pair_id is distinct from v_to.pair_id then
    raise exception 'the two workspaces are not a pair';
  end if;
  return case when v_to.environment = 'prod' then 'dev_to_prod' else 'prod_to_dev' end;
end;
$function$
