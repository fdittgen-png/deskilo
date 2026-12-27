-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_deal_in(p_member_id uuid, p_day date)
 RETURNS price_negotiations
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select n.*
    from public.price_negotiations n
   where n.member_id = p_member_id and n.status in ('active', 'superseded')
     and n.valid_from <= date_trunc('month', p_day)::date
   -- a member has one open proposal at a time, so deals are decided in the order they were made; decided_at of a deal
   -- followed before this function existed is the day it was followed, which leaves the order as it was
   order by coalesce(n.decided_at, n.created_at) desc, n.created_at desc, (n.status = 'active') desc, n.valid_from desc
   limit 1
$function$
