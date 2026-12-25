-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_function_guard(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'whoever brings a file is signed in');
  end if;
  if not public.feature_effective(p_workspace, 'dataTakeOn') then
    perform public.refuse('DKN01', null, 'bringing files is switched off here');
  end if;
end;
$function$
