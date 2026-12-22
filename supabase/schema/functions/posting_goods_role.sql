-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_goods_role(p_issuer_site_id uuid, p_role text, p_fallback text, p_qualifier text, p_day date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when a.problem is null then p_role else p_fallback end
    from public.posting_account(p_issuer_site_id, p_role, p_qualifier, p_day) a;
$function$
