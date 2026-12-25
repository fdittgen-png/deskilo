-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_any_guard(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from unnest(array['customers', 'suppliers', 'items', 'stock']) k where public.take_on_may(p_workspace, k)) then
    perform public.refuse('DKN01', null, 'not allowed to bring a file here');
  end if;
  perform public.take_on_function_guard(p_workspace);
end;
$function$
