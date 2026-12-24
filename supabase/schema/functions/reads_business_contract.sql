-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reads_business_contract(p_schedule_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.expense_schedules s
                  where s.id = p_schedule_id and s.origin = 'workspace_contract'
                    and public.has_permission(s.workspace_id, 'managePurchases'))
     and public.is_business_contract(p_schedule_id);
$function$
