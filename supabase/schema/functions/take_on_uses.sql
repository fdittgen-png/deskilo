-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_uses(p_workspace uuid, p_kind text, p_ids uuid[])
 RETURNS TABLE(record_id uuid, used_by text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_target constant regclass := case p_kind when 'customers' then 'public.members' when 'suppliers' then 'public.suppliers'
                                            when 'items' then 'public.services' else 'public.stock_movements' end;
  v_ref record;
begin
  for v_ref in
    select distinct c.conrelid::regclass::text tbl, t.relname::text name, a.attname::text col,
           c.confrelid = 'public.stock_lots'::regclass by_lot
      from pg_constraint c
     cross join lateral unnest(c.conkey, c.confkey) k(own, ref)
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.own
      join pg_attribute r on r.attrelid = c.confrelid and r.attnum = k.ref
      join pg_class t on t.oid = c.conrelid
     where c.contype = 'f' and c.conparentid = 0 and r.attname = 'id'
       and (c.confrelid = v_target or (p_kind = 'stock' and c.confrelid = 'public.stock_lots'::regclass))
       and t.relname <> all (public.take_on_describing(p_kind))
       -- the movements are asked below: those that were taken back do not count
       and c.conrelid <> 'public.stock_movements'::regclass
  loop
    if v_ref.by_lot then
      return query execute format('select distinct m.id, $2 from %s t join public.stock_movements m on m.lot_id = t.%I where m.id = any ($1)',
        v_ref.tbl, v_ref.col) using p_ids, public.take_on_use_word(v_ref.name);
    else
      return query execute format('select distinct t.%2$I, $2 from %1$s t where t.%2$I = any ($1)',
        v_ref.tbl, v_ref.col) using p_ids, public.take_on_use_word(v_ref.name);
    end if;
  end loop;
  if p_kind = 'customers' then
    -- who became a member since is more than a customer of a file
    return query select m.id, 'other' from public.members m
                  where m.id = any (p_ids) and m.status not in ('customer', 'exited');
  elsif p_kind = 'items' then
    return query select distinct m.item_id, 'stock' from public.stock_movements m
                  where m.item_id = any (p_ids)
                    and m.id not in (select unnest(r.undone_ids) from public.take_on_rows r
                                      where r.workspace_id = p_workspace and r.undone_ids <> '{}');
    -- every text of a line is compared, whatever its field is called: the documents do not name an item alike
    return query
      select distinct i.id, d.word
        from (select 'invoice' word, x.lines from public.invoices x where x.workspace_id = p_workspace
              union all select 'invoice', x.lines from public.standalone_invoice_drafts x where x.workspace_id = p_workspace
              union all select 'quote', x.lines from public.customer_quote_revisions x where x.workspace_id = p_workspace
              union all select 'order', x.lines from public.customer_order_revisions x where x.workspace_id = p_workspace) d
       cross join lateral jsonb_path_query(d.lines, 'strict $.** ? (@.type() == "string")') v(value)
        join unnest(p_ids) i(id) on i.id::text = v.value #>> '{}';
  elsif p_kind = 'stock' then
    return query select distinct m.id, 'stock'
                   from public.stock_movements m join public.stock_movements o on o.lot_id = m.lot_id and o.id <> m.id
                  where m.id = any (p_ids);
  end if;
end;
$function$
