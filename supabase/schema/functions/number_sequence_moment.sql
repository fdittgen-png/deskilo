-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.number_sequence_moment(p_workspace_id uuid, p_stored text, p_current text)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when public.workspace_was_dated(p_workspace_id) and length(p_stored) = length(p_current) and p_stored > p_current
      then rpad(p_stored, 10, '-01-01')::timestamp at time zone public.workspace_zone(p_workspace_id)
    else public.business_now(p_workspace_id) end
$function$
