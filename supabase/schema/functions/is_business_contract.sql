-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.is_business_contract(p_schedule_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.expense_schedules s
                   join public.expense_schedules root on root.id = s.contract_id and root.contract_id = root.id
                  where s.id = p_schedule_id and s.origin = 'workspace_contract');
$function$
