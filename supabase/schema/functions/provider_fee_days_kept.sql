-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_fee_days_kept(p_workspace_id uuid)
 RETURNS datemultirange
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(range_agg(daterange(x.period_from, x.period_to, '[]')), '{}')
    from (select bp.period_from, bp.period_to from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.fee_vat_always
          union all
          select be.period_from, public.book_file_last_day(be) from public.book_exports be
           where be.workspace_id = p_workspace_id and be.fee_vat_always and be.period_from <= public.book_file_last_day(be)) x
$function$
