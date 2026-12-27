-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_charges_vat_on(p_workspace_id uuid, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select s.vat_regime = 'vat_registered' from public.workspace_vat_statuses s
                    where s.workspace_id = p_workspace_id and s.valid_from <= p_day order by s.valid_from desc limit 1),
                  public.workspace_charges_vat(p_workspace_id))
$function$
