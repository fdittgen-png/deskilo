-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_cards_left(p_workspace_id uuid, p_from date DEFAULT '-infinity'::date, p_to date DEFAULT 'infinity'::date)
 RETURNS TABLE(till_id uuid, till text, site_id uuid, day date, kind text, left_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with paid as (
    select m.till_id, m.day, m.kind, sum(m.amount_cents) as cents from public.till_card_matches m
     where m.workspace_id = p_workspace_id and m.day between p_from and p_to group by 1, 2, 3
  )
  select d.till_id, d.till, d.site_id, d.day, d.kind, (d.cents - coalesce(p.cents, 0))::bigint
    from public.till_card_days(p_workspace_id, p_from, p_to) d
    left join paid p on p.till_id is not distinct from d.till_id and p.day = d.day and p.kind = d.kind
   where d.cents <> coalesce(p.cents, 0);
$function$
