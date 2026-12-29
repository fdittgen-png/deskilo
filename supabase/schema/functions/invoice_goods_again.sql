-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_again(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_of uuid;
  v_member uuid;
  v_done text[] := array[]::text[];
  v_idx integer := 0;
  l jsonb;
  v_line text;
  o record;
  v_parts jsonb;
  v_moved jsonb;
  v_delivery uuid;
  v_dl uuid;
  v_since timestamptz;
begin
  select d.goods_of_invoice_id, d.subject_member_id into v_of, v_member from public.standalone_invoice_drafts d
   where d.workspace_id = p_workspace_id and d.issued_invoice_id = p_invoice_id;
  if v_of is null then return v_done; end if;
  perform 1 from public.invoices i where i.id = v_of and i.workspace_id = p_workspace_id for update;
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x #>> '{stock,item_id}', 'variant_id', x #>> '{stock,variant_id}'))
      from public.invoices i, jsonb_array_elements(i.lines) x where i.id = p_invoice_id and x ->> 'supply' = 'goods'), public.workspace_today(p_workspace_id));
  for l in select e from public.invoices i, jsonb_array_elements(i.lines) with ordinality x (e, n) where i.id = p_invoice_id order by x.n loop
    v_idx := v_idx + 1;
    v_line := l #>> '{commercial,line_id}';
    continue when l ->> 'supply' is distinct from 'goods'
      or not exists (select 1 from public.invoice_goods_out(p_workspace_id, v_of) g where g.invoice_line_id::text = v_line);
    select * into o from public.invoice_goods_out_lines(p_workspace_id, v_of) x where x.line_id = v_line;
    if o.line_id is null or o.quantity <> (l #>> '{commercial,quantity}')::numeric
       or (o.line #>> '{stock,item_id}') is distinct from (l #>> '{stock,item_id}')
       or (o.line #>> '{stock,variant_id}') is distinct from (l #>> '{stock,variant_id}')
       or (o.line #> '{commercial,unit,code}') is distinct from (l #> '{commercial,unit,code}')
       or not exists (select 1 from public.invoices i where i.id = v_of and i.member_id = v_member and i.voided_at is not null) then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_goods_out';
    end if;
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
             'composition_id', m.composition_id, 'from', m.from_location_id, 'to', m.to_location_id, 'quantity', trim_scale(g.still_out)::text,
             'invoice_line_id', v_line, 'expired_ack', true,
             'units', (select jsonb_agg(jsonb_build_object('piece_id', mu.unit_id) order by mu.unit_id) from public.stock_movement_units mu
                         join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id
                        where mu.movement_id = m.id and tu.location_id = m.to_location_id))) order by m.id), min(m.occurred_at)
      into v_parts, v_since
      from public.invoice_goods_out(p_workspace_id, v_of) g join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = g.movement_id
     where g.invoice_line_id::text = v_line and g.still_out > 0;
    perform public.invoice_goods_return(p_workspace_id, p_actor, v_of, array[v_line],
      md5('invoice_goods_again:' || p_invoice_id::text || ':' || v_line)::uuid);
    perform set_config('deskilo.invoice_links', 'on', true);
    v_moved := public.stock_apply_lines(p_workspace_id, p_actor, md5('invoice_goods_again_sale:' || p_invoice_id::text || ':' || v_line)::uuid,
      v_parts, 'sale', now(), jsonb_build_object('invoice_id', p_invoice_id), 'generic');
    perform set_config('deskilo.invoice_links', 'off', true);
    if public.feature_effective(p_workspace_id, 'goodsDelivery') then
      -- where goods are delivered on their own, the new invoice is delivered on the day they left
      if v_delivery is null then
        insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id, delivered_on)
        values (p_workspace_id, 'invoice', p_invoice_id, md5('invoice_goods_again:' || p_invoice_id::text)::uuid, p_actor,
                (v_since at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id))::date)
        returning id into v_delivery;
      end if;
      insert into public.goods_delivery_lines (workspace_id, delivery_id, line_id, quantity)
      values (p_workspace_id, v_delivery, v_line::uuid, o.quantity) returning id into v_dl;
      insert into public.goods_delivery_movements (workspace_id, delivery_line_id, movement_id)
      select p_workspace_id, v_dl, (mv ->> 'id')::uuid from jsonb_array_elements(v_moved) mv;
    end if;
    v_done := v_done || v_line;
  end loop;
  return v_done;
end;
$function$
