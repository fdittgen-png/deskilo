-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_worth(p_session_id uuid, p_currency text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(a.amount_minor), 0)::bigint
    from public.sessions s join public.session_sale_allocations a on a.workspace_id = s.workspace_id and a.session_id = s.id
   where s.id = p_session_id and a.currency = p_currency;
$function$
