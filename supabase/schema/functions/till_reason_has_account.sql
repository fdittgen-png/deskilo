-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_reason_has_account(p_issuer_site_id uuid, p_reason text, p_role text, p_qualifier text, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from (select m.account_id from public.book_mappings m
                    where m.issuer_site_id = p_issuer_site_id and m.role = 'cash_reason:' || p_reason and m.effective_from <= p_day
                    order by m.effective_from desc limit 1) own
     where own.account_id is distinct from (
       select m.account_id from public.book_mappings m
        where m.issuer_site_id = p_issuer_site_id and m.effective_from <= p_day and m.role in (p_role, p_role || ':' || p_qualifier)
        order by (m.role = p_role) asc, m.effective_from desc limit 1));
$function$
