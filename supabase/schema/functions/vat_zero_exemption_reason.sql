-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_zero_exemption_reason(p_workspace_id uuid, p_on date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select min(btrim(r.exemption_reason)) from public.vat_rates r
     where r.workspace_id = p_workspace_id and r.active and r.percent = 0
       and r.category = 'E' and btrim(r.exemption_reason) <> ''
       and r.valid_from <= p_on and (r.valid_to is null or r.valid_to > p_on)
    having count(distinct btrim(r.exemption_reason)) = 1
       and not exists (select 1 from public.vat_rates e
                        where e.workspace_id = p_workspace_id and e.active
                          and e.percent = 0 and e.category = 'E'
                          and btrim(e.exemption_reason) = ''
                          and e.valid_from <= p_on
                          and (e.valid_to is null or e.valid_to > p_on))), '');
$function$
