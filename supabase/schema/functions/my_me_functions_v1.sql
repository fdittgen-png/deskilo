-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_me_functions_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_function_caller();
begin
  return jsonb_build_object('hidden', coalesce((
    select jsonb_agg(p.function_key order by p.function_key) from public.me_function_preferences p
     where p.user_id = v_me and p.function_key = any (public.me_hideable_functions())), '[]'::jsonb));
end;
$function$
