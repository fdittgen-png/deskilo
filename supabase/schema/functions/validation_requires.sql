-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.validation_requires(p_workspace_id uuid, p_type text, p_amount_cents integer)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.validation_policies vp
    where vp.workspace_id = p_workspace_id and vp.event_type = p_type
      and (vp.min_amount_cents = 0 or coalesce(p_amount_cents, 0) >= vp.min_amount_cents));
$function$
