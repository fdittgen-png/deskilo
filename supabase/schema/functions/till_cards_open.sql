-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_cards_open(p_workspace_id uuid, p_from date DEFAULT '-infinity'::date, p_to date DEFAULT 'infinity'::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('till_id', x.till_id, 'till', x.till, 'day', x.day, 'kind', x.kind, 'left_cents', x.left_cents)
                            order by x.day, x.till collate "C", x.till_id, x.kind), '[]'::jsonb)
    from public.till_cards_left(p_workspace_id, p_from, p_to) x;
$function$
