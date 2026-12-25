-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_worth_missing(p_session_id uuid, p_currency text)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(m.reason order by m.reason collate "C"), '{}')
    from (select unnest(public.session_worth_open(p_session_id)) as reason
          union all
          select 'other_currency' where exists (
            select 1 from public.sessions s join public.session_sale_allocations a on a.workspace_id = s.workspace_id and a.session_id = s.id
             where s.id = p_session_id and a.currency <> p_currency
             group by a.currency having sum(a.amount_minor) <> 0)) m;
$function$
