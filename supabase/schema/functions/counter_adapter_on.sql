-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_adapter_on(p_workspace_id uuid, p_adapter text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_adapter when 'isca_fr_v1' then public.feature_effective(p_workspace_id, 'counterIscaFr') else true end
$function$
