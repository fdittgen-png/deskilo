-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_refusals_clear(p_workspace_id uuid, p_kind text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  delete from public.billing_refusals r
   where r.workspace_id = p_workspace_id and r.kind = p_kind and not public.billing_refusal_open(r)
$function$
