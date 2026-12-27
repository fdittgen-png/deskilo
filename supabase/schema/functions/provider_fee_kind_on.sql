-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_fee_kind_on(p_workspace_id uuid, p_provider text, p_day date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select k.kind from public.provider_fee_kinds k
   where k.workspace_id = p_workspace_id and k.provider = p_provider and k.effective_from <= p_day
   order by k.effective_from desc, k.chosen_at desc limit 1
$function$
