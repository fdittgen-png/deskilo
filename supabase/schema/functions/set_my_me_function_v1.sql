-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_my_me_function_v1(p_function text, p_shown boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_function_caller();
begin
  if p_function is null or not (p_function = any (public.me_hideable_functions())) or p_shown is null then
    perform public.refuse('DKN02', '{"field": "function"}'::jsonb, 'not a function of the Me space that can be hidden');
  end if;
  if p_shown then
    delete from public.me_function_preferences p where p.user_id = v_me and p.function_key = p_function;
  else
    insert into public.me_function_preferences (user_id, function_key) values (v_me, p_function)
    on conflict (user_id, function_key) do nothing;
  end if;
  return public.my_me_functions_v1();
end;
$function$
