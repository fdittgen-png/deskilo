-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_day_left_out(p_workspace_id uuid, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.book_periods bp
                  where bp.workspace_id = p_workspace_id and bp.till_left_out and bp.reopened_at is null
                    and p_day between bp.period_from and bp.period_to);
$function$
