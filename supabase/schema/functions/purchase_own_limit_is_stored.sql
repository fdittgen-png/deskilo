-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_own_limit_is_stored(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.setting_values s
                  where s.key = 'purchase.single_approval_below_units' and s.valid_to is null
                    and (s.scope = 'platform' or s.workspace_id = p_workspace_id));
$function$
