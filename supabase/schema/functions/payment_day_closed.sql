-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_day_closed(p_workspace_id uuid, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.book_period_closed(p_workspace_id, p_day)
      or exists (select 1 from public.vat_declarations d
                  where d.workspace_id = p_workspace_id and d.status = 'filed' and p_day between d.period_start and d.period_end);
$function$
