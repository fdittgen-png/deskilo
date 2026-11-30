-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_zero_category(p_workspace_id uuid, p_regime text, p_on date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case coalesce(p_regime, 'not_subject')
    when 'exempt' then 'E'
    when 'vat_registered' then coalesce((
      select min(r.category) from public.vat_rates r
       where r.workspace_id = p_workspace_id and r.active and r.percent = 0
         and r.category in ('Z', 'E', 'O')
         and r.valid_from <= p_on and (r.valid_to is null or r.valid_to > p_on)
      having count(distinct r.category) = 1), 'O')
    else 'O' end;
$function$
