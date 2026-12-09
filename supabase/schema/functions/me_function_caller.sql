-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_function_caller()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    perform public.refuse('DKN01', '{"reason": "not_signed_in"}'::jsonb, 'sign in to choose what your Me space shows');
  end if;
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', '{"reason": "assistant"}'::jsonb,
                          'an assistant does not choose what the person''s Me space shows');
  end if;
  return v_me;
end;
$function$
