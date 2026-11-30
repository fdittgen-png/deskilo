-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issuer_country(p_workspace_id uuid, p_legal_snapshot jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select upper(coalesce(nullif(p_legal_snapshot ->> 'seller_country', ''), w.country_code))
    from public.workspaces w where w.id = p_workspace_id;
$function$
