-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_totals(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('stream', g.stream, 'currency', g.currency, 'sales_minor', g.sales_minor,
                                               'corrections_minor', g.corrections_minor, 'receipts', g.receipts)
                            order by g.stream, g.currency), '[]'::jsonb)
    from public.counter_grand_totals g where g.workspace_id = p_workspace_id
$function$
