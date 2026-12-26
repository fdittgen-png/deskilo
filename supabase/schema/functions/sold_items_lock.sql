-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sold_items_lock(p_workspace_id uuid, p_sold jsonb, p_day date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ids uuid[];
begin
  perform pg_advisory_xact_lock_shared(hashtextextended('item_compositions|' || p_workspace_id::text, 0));
  -- a second statement: it sees a composition whose save the lock waited for
  select array_agg(distinct i.id) into v_ids
    from (select nullif(s ->> 'item_id', '')::uuid as item, nullif(s ->> 'variant_id', '')::uuid as variant
            from jsonb_array_elements(coalesce(p_sold, '[]'::jsonb)) s) s
   cross join lateral (select s.item as id union select m.item_id from public.item_made_of(s.item, s.variant, p_day) m) i;
  perform 1 from public.services where id = any (v_ids) and workspace_id = p_workspace_id order by id for update;
end;
$function$
