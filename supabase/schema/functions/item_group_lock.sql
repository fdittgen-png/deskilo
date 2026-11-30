-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_lock(p_ids uuid[], p_exclusive boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_exclusive then
    perform 1 from public.item_groups g
     where g.id in (select x from unnest(p_ids) x where x is not null
                    union select g2.parent_id from public.item_groups g2 where g2.id = any (p_ids) and g2.parent_id is not null)
     order by g.id for update;
  else
    perform 1 from public.item_groups g
     where g.id in (select x from unnest(p_ids) x where x is not null
                    union select g2.parent_id from public.item_groups g2 where g2.id = any (p_ids) and g2.parent_id is not null)
     order by g.id for share;
  end if;
end;
$function$
