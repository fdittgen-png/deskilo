-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_hold(p_workspace_id uuid, p_kind text, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_ids uuid[];
  r record;
begin
  for r in select x.o from jsonb_array_elements(p_lines) with ordinality x (e, o)
            where coalesce(jsonb_typeof(x.e -> 'again'), 'null') <> 'null' and (p_kind <> 'customer' or jsonb_typeof(x.e -> 'again') <> 'boolean')
            order by x.o limit 1 loop
    raise exception 'line %: only a customer return says whether the goods are sent again', r.o using errcode = 'DKG07', detail = 'again';
  end loop;
  if not exists (select 1 from jsonb_array_elements(p_lines) e where e -> 'again' = 'true'::jsonb) then return; end if;
  select array_agg(distinct x.id) into v_ids
    from jsonb_array_elements(p_lines) e
    join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = (e ->> 'source_movement_id')::uuid
    join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
   cross join lateral public.goods_again_documents(d.workspace_id, d.source_kind, d.source_id) x
   where e -> 'again' = 'true'::jsonb;
  perform 1 from public.invoices i where i.workspace_id = p_workspace_id and i.id = any (v_ids) order by i.id for update;
  perform 1 from public.customer_orders o where o.workspace_id = p_workspace_id and o.id = any (v_ids) order by o.id for update;
end;
$function$
