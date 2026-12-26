-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_default_vat_percent(p_workspace_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.workspace_default_vat_percent(p_workspace_id, public.workspace_today(p_workspace_id));
$function$

CREATE OR REPLACE FUNCTION public.workspace_default_vat_percent(p_workspace_id uuid, p_date date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.workspace_charges_vat(p_workspace_id) then
    coalesce(public.vat_rate_percent_at(
      public.workspace_default_vat_rate_id(p_workspace_id), p_date), 0)
  else 0 end;
$function$
