-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_hold(p_kind text, p_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  case p_kind
    when 'customers' then perform 1 from public.members where id = any (p_ids) order by id for update;
    when 'suppliers' then perform 1 from public.suppliers where id = any (p_ids) order by id for update;
    when 'items' then perform 1 from public.services where id = any (p_ids) order by id for update;
    -- an opening is held by its item, as everyone who moves stock does
    when 'stock' then perform 1 from public.services where id in (select m.item_id from public.stock_movements m where m.id = any (p_ids))
                        order by id for update;
  end case;
end;
$function$
