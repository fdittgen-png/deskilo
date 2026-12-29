-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_outside_with_chosen_date(p_workspace_id uuid, p_what text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- Shared until the end of the call: a date chosen at the same time waits until this has gone out, or is found here.
  perform pg_advisory_xact_lock_shared(public.business_clock_key(p_workspace_id));
  if public.workspace_has_chosen_date(p_workspace_id) then
    perform public.refuse('DKT05', jsonb_build_object('reason', p_what), 'with a chosen date nothing goes out of this business: go back to real time first');
  end if;
end
$function$
