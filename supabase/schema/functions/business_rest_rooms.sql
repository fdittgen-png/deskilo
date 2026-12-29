-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_rest_rooms(p_workspace_id uuid)
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid[];
begin
  select array_agg(w.id order by w.id) into v from public.workspaces w
   where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id);
  if not coalesce(p_workspace_id = any (v), false) then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'unknown_business'), 'there is no business with this id on this server');
  end if;
  return v;
end
$function$
