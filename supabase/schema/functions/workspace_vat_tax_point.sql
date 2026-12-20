-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_vat_tax_point(p_workspace_id uuid, p_period text)
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select least(
    (to_date(p_period || '-01', 'YYYY-MM-DD') + make_interval(months => 1))::date - 1,
    public.workspace_today(p_workspace_id));
$function$
