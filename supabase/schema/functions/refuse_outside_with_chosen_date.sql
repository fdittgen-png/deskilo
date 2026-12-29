-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_outside_with_chosen_date(p_workspace_id uuid, p_what text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.workspace_has_chosen_date(p_workspace_id) then
    perform public.refuse('DKT05', jsonb_build_object('reason', p_what), 'with a chosen date nothing goes out of this business: go back to real time first');
  end if;
end
$function$
