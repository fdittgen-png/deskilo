-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_limit_minor(p_workspace_id uuid, p_key text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((public.setting_value(w.id, p_key) #>> '{}')::bigint, 0)
         * power(10::numeric, public.currency_minor_digits(w.currency_code))::bigint
    from public.workspaces w where w.id = p_workspace_id;
$function$
