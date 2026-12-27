-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_path_seen(p_workspace_id uuid, p_member_id uuid, p_kind text, p_id uuid, OUT names jsonb, OUT seen boolean)
 RETURNS SETOF record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select x.names, public.place_visible_to(p_member_id, x.office_id, x.level_id)
    from (select jsonb_agg(p.name order by p.depth) as names,
                 (array_agg(p.id) filter (where p.kind = 'office'))[1] as office_id,
                 (array_agg(p.id) filter (where p.kind = 'level'))[1] as level_id
            -- now: where goods stand has no past
            from public.place_path(p_workspace_id, p_kind, p_id, null) p
          having count(*) > 0) x
$function$
