-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_effective(p_workspace_id uuid, p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select public.feature_effective_in(w.feature_flags, p_key)
            and case when public.business_chosen_day(w.id) is null then public.feature_available_in(w.country_code, p_key)
                 else public.feature_available_in_on(w.country_code, p_key, public.business_chosen_day(w.id)) end
       from public.workspaces w where w.id = p_workspace_id),
    false);
$function$
