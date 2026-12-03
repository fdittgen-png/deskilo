-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row; three new tables; a new command; the invoice's goods post skips when the feature is on, and the
--  void and the credit note read an invoice's sales through one helper that also sees its quote's deliveries; nothing stored
--  changes)
--
-- #4561 (v3) -- goods leave on a delivery of their own. With `goodsDelivery` on, issuing an invoice moves no goods: a
-- delivery does, from the invoice or from an accepted quote, for the whole of a line or a part of it, and the invoice made
-- from a quote does not take out again what its quote delivered. A void, a credit note or a return brings back only what a
-- delivery took out. With the feature off nothing changes: goods leave when their invoice is issued (0942).

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('goodsDelivery', 'stockManagement', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.goodsDelivery', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.stockManagement"],"process":"billingPayments"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the anchored patches below (0227/0230 idiom): an anchor that moved stops the migration
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;

revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- ── 1. a delivery, its lines, and the movements each line took ─────────────────────────────────────────────────────────
-- A delivery takes goods out for one source: an issued invoice, or an accepted quote not yet invoiced. A line names the
-- source line by its line id (an invoice made from a quote keeps its quote's line ids, 0828), and the quantity, in the
-- line's own unit. The stock movements stay as the stock path writes them; the link says which delivery line took each.
create table public.goods_deliveries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  source_kind text not null check (source_kind in ('invoice', 'quote')),
  source_id uuid not null,
  request_id uuid not null,
  delivered_by_member_id uuid not null,
  delivered_at timestamptz not null default now(),
  unique (workspace_id, request_id),
  unique (workspace_id, id)
);
select public.ensure_system_columns('goods_deliveries');
create index goods_deliveries_source on public.goods_deliveries (workspace_id, source_kind, source_id);

create table public.goods_delivery_lines (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null,
  delivery_id uuid not null,
  line_id uuid not null,
  quantity numeric not null check (quantity > 0),
  foreign key (workspace_id, delivery_id) references public.goods_deliveries (workspace_id, id) on delete restrict,
  unique (delivery_id, line_id),
  unique (workspace_id, id)
);
select public.ensure_system_columns('goods_delivery_lines');

create table public.goods_delivery_movements (
  workspace_id uuid not null,
  delivery_line_id uuid not null,
  movement_id uuid not null references public.stock_movements (id) on delete restrict,
  primary key (delivery_line_id, movement_id),
  foreign key (workspace_id, delivery_line_id) references public.goods_delivery_lines (workspace_id, id) on delete restrict
);
select public.ensure_system_columns('goods_delivery_movements');

-- issuers and finance readers read; only the delivery command writes
select public.ensure_table_guards('public.goods_deliveries', array['issueInvoices', 'viewFinances'], null);
select public.ensure_table_guards('public.goods_delivery_lines', array['issueInvoices', 'viewFinances'], null);
select public.ensure_table_guards('public.goods_delivery_movements', array['issueInvoices', 'viewFinances'], null);

-- ── 2. with deliveries on, issuing an invoice moves no goods ───────────────────────────────────────────────────────────
-- The issue (and its preview) still checks the goods lines; the goods leave on their deliveries. Its third change since
-- 0942 (0945 and 0983 patched it by anchor), so it is stated whole.
-- restates 0942: 4 of 138 lines change
create or replace function public.standalone_invoice_goods_post(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid)
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_inv public.invoices;
  v_code text;
  v_from uuid;
  v_to uuid;
  l jsonb;
  v_idx integer := 0;
  v_count integer := 0;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_qty numeric;
  v_inv_qty numeric;
  v_unit text;
  v_line_id text;
  v_units jsonb;
  v_base jsonb;
  v_parts jsonb;
  t record;
  v_state text;
  v_detail text;
  v_fact text;
begin
  select * into v_inv from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_inv.id is null
     or not exists (select 1 from jsonb_array_elements(v_inv.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods_off';
  end if;
  -- #4561: with goods delivered on a delivery of their own, the issue takes nothing out
  if public.feature_effective(p_workspace_id, 'goodsDelivery') then
    return 0;
  end if;
  -- the place the business sells from: a place that holds stock and is in use
  select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- every item of the invoice locked first, in id order, as the stock path does: opposing requests cannot deadlock
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select (x #>> '{stock,item_id}')::uuid from jsonb_array_elements(v_inv.lines) x
                   where x ->> 'supply' = 'goods')
   order by s.id for update;
  perform set_config('deskilo.invoice_links', 'on', true);
  for l in select e from jsonb_array_elements(v_inv.lines) e loop
    v_idx := v_idx + 1;
    continue when coalesce(l ->> 'supply', '') <> 'goods';
    select * into v_item from public.services
     where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_qty := (l #>> '{commercial,quantity}')::numeric;
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    v_line_id := l #>> '{commercial,line_id}';
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from,
                                                   'to', v_to, 'invoice_line_id', v_line_id));
    begin
      v_parts := '[]'::jsonb;
      if v_item.tracking = 'none' or v_lot is not null then
        v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
          'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
      else
        v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
        if jsonb_typeof(v_units) = 'array' then
          -- the pieces named: each part is the lot its pieces carry
          if jsonb_array_length(v_units) <> v_inv_qty then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
          select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                    'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
                 bool_or(g.lot_id is null)
            into v_parts, v_fact
            from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                    from jsonb_array_elements(v_units) with ordinality u (value, o)
                    left join lateral (
                      select tu.lot_id from public.stock_tagged_units tu
                       where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                         and tu.id = coalesce(
                               case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                               (select tg.piece_id from public.stock_tags tg
                                 where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                   and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                   group by p.lot_id) g;
          if v_fact::boolean then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
        else
          -- the stock path's own choice: the earliest expiry first, a part per lot
          for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
            if t.lot_id is null then
              raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_not_enough';
            end if;
            v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
              'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
          end loop;
        end if;
      end if;
      perform public.stock_apply_lines(p_workspace_id, p_actor,
        md5('invoice_sale:' || p_invoice_id::text || ':' || v_line_id)::uuid, v_parts, 'sale', now(),
        jsonb_build_object('invoice_id', p_invoice_id), 'generic');
    -- the refusals the stock path names; anything else is a fault and stops the issue
    exception when sqlstate 'DKI01' or sqlstate 'DKG02' or sqlstate 'DKG03' or sqlstate 'DKG04' or sqlstate 'DKG05' or sqlstate 'DKG06'
              or sqlstate 'DKG07' or sqlstate 'DKG11' or sqlstate 'DKG12' or sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25'
              or sqlstate 'DKG26' then
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
      if v_state = 'DKI01' then
        raise;
      end if;
      v_fact := case
        when v_state = 'DKG03' then 'stock_not_enough'
        when v_state in ('DKG22', 'DKG23', 'DKG25', 'DKG26') then 'stock_pieces'
        when v_state = 'DKG06' then 'stock_lot'
        when v_state = 'DKG12' then 'variant'
        when v_state = 'DKG02' then 'unit'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%lot_expired%' then 'stock_lot_expired'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%units%' then 'stock_pieces'
        when v_state in ('DKG04', 'DKG05', 'DKG07', 'DKG11') then 'stock'
        end;
      if v_fact is null then
        raise;
      end if;
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_' || v_fact;
    end;
    v_count := v_count + 1;
  end loop;
  perform set_config('deskilo.invoice_links', 'off', true);
  -- #4436: what the lines took is frozen with the invoice
  perform public.invoice_goods_tracks_freeze(p_workspace_id, p_invoice_id);
  return v_count;
end
$fn$;
revoke execute on function public.standalone_invoice_goods_post(uuid, uuid, uuid) from public, anon, authenticated;

-- ── 3. what a source line has had delivered, and what an invoice's sales are ───────────────────────────────────────────
-- An invoice made from a quote counts what its quote delivered: the conversion keeps the line ids (0828).
create or replace function public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns table (line_id uuid, delivered numeric)
language sql stable security definer set search_path = public as $fn$
  select gl.line_id, sum(gl.quantity)
    from public.goods_delivery_lines gl
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
   where gl.workspace_id = p_workspace_id
     and ((d.source_kind = p_source_kind and d.source_id = p_source_id)
          or (p_source_kind = 'invoice' and d.source_kind = 'quote'
              and d.source_id in (select c.quote_id from public.customer_quote_conversions c
                                   where c.workspace_id = p_workspace_id and c.invoice_id = p_source_id)))
   group by gl.line_id;
$fn$;
revoke execute on function public.goods_delivered(uuid, text, uuid) from public, anon, authenticated;

-- The sales an invoice's goods left on, each with its invoice line: those its issue or its deliveries wrote with the
-- invoice named, and those its quote's deliveries wrote before it existed.
create or replace function public.invoice_sale_movements(p_workspace_id uuid, p_invoice_id uuid)
returns table (movement_id uuid, invoice_line_id uuid)
language sql stable security definer set search_path = public as $fn$
  select x.id, x.invoice_line_id
    from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id
     and x.reason = 'sale' and x.invoice_line_id is not null
  union
  select gm.movement_id, gl.line_id
    from public.customer_quote_conversions c
    join public.goods_deliveries d on d.workspace_id = c.workspace_id and d.source_kind = 'quote' and d.source_id = c.quote_id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
   where c.workspace_id = p_workspace_id and c.invoice_id = p_invoice_id;
$fn$;
revoke execute on function public.invoice_sale_movements(uuid, uuid) from public, anon, authenticated;

-- The one stock path takes a delivery as a sale's document, beside an event, an invoice and a counter receipt: a
-- delivery from an accepted quote leaves before any invoice exists. It had seven anchored patches since 0847, so it is
-- stated whole, from the live body; its two catch-all handlers name the four piece refusals they rewrite instead.
-- restates 0847: 15 of 276 lines change
create or replace function public.stock_apply_lines(
  p_workspace_id uuid, p_actor uuid, p_request_id uuid, p_lines jsonb, p_reason text,
  p_at timestamptz, p_links jsonb, p_mode text
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  e jsonb;
  v_no int := 0;
  v_ids uuid[] := array[]::uuid[];
  v_item public.services;
  v_from public.stock_locations;
  v_to public.stock_locations;
  v_entered numeric;
  v_unit text;
  v_qty numeric;
  v_lot uuid;
  v_var uuid;
  v_part int;
  v_out jsonb := '[]'::jsonb;
  v_id uuid;
  t record;
  v_transit uuid := public.stock_transit_place(p_workspace_id);
  v_today date := (now() at time zone coalesce(
    (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date;
  v_ack boolean;
  v_ok boolean;
  v_fv boolean;
  v_tv boolean;
  v_groups jsonb := '{}'::jsonb;
  v_links jsonb;
begin
  -- taking goods out for use or as a loss is its own feature, by whichever door it comes
  if p_reason in ('consumption', 'loss') and not public.feature_effective(p_workspace_id, 'stockTakeOut') then
    raise exception 'taking goods out is off in this business' using errcode = 'DKG01';
  end if;
  -- every item locked first, in id order: opposing requests cannot deadlock
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    if coalesce(e ->> 'item_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: not a stock item of this business', v_no using errcode = 'DKG04';
    end if;
    v_ids := v_ids || (e ->> 'item_id')::uuid;
  end loop;
  perform 1 from public.services where id = any (v_ids) and workspace_id = p_workspace_id order by id for update;
  declare
    v_tag text;
  begin
    for v_tag in
      select distinct public.stock_tag_normalize(u ->> 'tag') c
        from jsonb_array_elements(p_lines) l,
             jsonb_array_elements(case when jsonb_typeof(l -> 'units') = 'array' then l -> 'units' else '[]'::jsonb end) u
       where public.stock_tag_normalize(u ->> 'tag') is not null order by 1
    loop
      perform pg_advisory_xact_lock(hashtextextended('stock_tag:' || p_workspace_id::text || ':' || v_tag, 0));
    end loop;
  end;

  v_no := 0;
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    -- a return keeps the number its line has in the return
    if p_mode = 'return' and coalesce(e ->> 'line_no', '') ~ '^[0-9]{1,6}$' then
      v_no := (e ->> 'line_no')::int;
    end if;
    select * into v_item from public.services
     where id = (e ->> 'item_id')::uuid and workspace_id = p_workspace_id and (stockable or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'));
    if v_item.id is null then
      raise exception 'line %: not a stock item of this business', v_no using errcode = 'DKG04';
    end if;
    if coalesce(e ->> 'from', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or coalesce(e ->> 'to', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: a move goes from one place of this business to another', v_no using errcode = 'DKG05';
    end if;
    select * into v_from from public.stock_locations
     where id = (e ->> 'from')::uuid and workspace_id = p_workspace_id and (active or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'));
    select * into v_to from public.stock_locations
     where id = (e ->> 'to')::uuid and workspace_id = p_workspace_id and (active or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'));
    if v_from.id is null or v_to.id is null or v_from.id = v_to.id then
      raise exception 'line %: a move goes from one place of this business to another', v_no
        using errcode = 'DKG05';
    end if;
    v_fv := public.stock_place_is_virtual(v_from.id);
    v_tv := public.stock_place_is_virtual(v_to.id);
    -- what only put-away says about a line (its receipt line, its lot group, a lot's cost state and
    -- whole quantity) is never taken from a client's line: the generic door refuses it, and in
    -- put-away's own mode a receipt line must be one of this business's
    if p_mode <> 'put_away'
       and (e ? 'receipt_line_id' or e ? 'lot_group'
            or (jsonb_typeof(e -> 'new_lot') = 'object' and (e -> 'new_lot') ?| array['cost_state', 'cost_source', 'quantity_received'])) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    if p_mode = 'put_away' and nullif(e ->> 'receipt_line_id', '') is not null
       and not exists (select 1 from public.purchase_order_receipt_lines rl
                        where rl.id = (e ->> 'receipt_line_id')::uuid and rl.workspace_id = p_workspace_id) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    v_links := p_links || case when nullif(e ->> 'receipt_line_id', '') is not null
                               then jsonb_build_object('receipt_line_id', e ->> 'receipt_line_id') else '{}'::jsonb end
      || case when nullif(e ->> 'counter_line_id', '') is not null then jsonb_build_object('counter_line_id', e ->> 'counter_line_id') else '{}'::jsonb end
      || case when nullif(e ->> 'invoice_line_id', '') is not null then jsonb_build_object('invoice_line_id', e ->> 'invoice_line_id') else '{}'::jsonb end;
    -- #4433: an invoice line is named by the invoicing commands only, and beside its invoice
    if v_links ? 'invoice_line_id'
       and (coalesce(current_setting('deskilo.invoice_links', true), '') <> 'on' or not (v_links ? 'invoice_id')) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    -- a counter link is the counter commands' own: the generic door never names one
    if (v_links ? 'counter_receipt_id' or v_links ? 'counter_line_id') and coalesce(current_setting('deskilo.counter_links', true), '') <> 'on' then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;

    -- the in-transit place belongs to the two-step transfer, and to nothing else
    if (v_from.id = v_transit or v_to.id = v_transit) and p_mode not in ('transfer_load', 'transfer_receive') then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'transit_is_system');
    end if;
    v_ok := case p_reason
      when 'receipt' then v_from.kind = 'supplier' and not v_tv
      when 'transfer' then not v_fv and not v_tv
      when 'consumption' then not v_fv and v_to.kind = 'loss'
      when 'loss' then not v_fv and v_to.kind = 'loss'
      when 'adjustment' then (v_from.kind = 'loss' and not v_tv) or (v_to.kind = 'loss' and not v_fv)
      when 'opening' then (v_from.kind = 'opening' and not v_tv) or (v_to.kind = 'opening' and not v_fv)
      when 'sale' then not v_fv and v_to.kind = 'customer' and (p_links ? 'event_id' or p_links ? 'invoice_id' or p_links ? 'counter_receipt_id'
                                                               -- a delivery: only the delivery command names one, and it exists here
                                                               or (p_links ? 'goods_delivery_id'
                                                                   and coalesce(current_setting('deskilo.delivery_links', true), '') = 'on'
                                                                   and exists (select 1 from public.goods_deliveries g
                                                                                where g.workspace_id = p_workspace_id
                                                                                  and g.id = nullif(p_links ->> 'goods_delivery_id', '')::uuid)))
      when 'return_in' then v_from.kind = 'customer' and not v_tv and (p_links ? 'invoice_id' or p_links ? 'counter_receipt_id')
      when 'return_out' then not v_fv and v_to.kind = 'supplier' and (p_links ? 'receipt_line_id' or p_links ? 'purchase_line_id')
      else false end;
    -- a return was checked against its source movement by stock_return_v1, whose places follow the movement it reverses
    if not v_ok and p_mode <> 'return' then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'reason_places');
    end if;
    -- one step only within one site; between sites the goods go through transit
    if p_reason = 'transfer' and p_mode in ('generic', 'transfer_one')
       and public.stock_site_of(v_from.id) is distinct from public.stock_site_of(v_to.id) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'transfer_needs_transit');
    end if;

    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      raise exception 'line %: a quantity above zero', v_no using errcode = 'DKG07';
    end if;
    v_entered := (e ->> 'quantity')::numeric;
    v_unit := coalesce(nullif(e ->> 'unit', ''), v_item.inventory_unit);
    v_qty := public.stock_to_inventory(v_item.id, v_unit, v_entered);

    if nullif(e ->> 'variant_id', '') is not null
       and (e ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: not a variant of this item', v_no using errcode = 'DKG04';
    end if;
    v_var := nullif(e ->> 'variant_id', '')::uuid;
    if v_var is not null and not exists (select 1 from public.item_variants x
         where x.id = v_var and x.workspace_id = p_workspace_id and x.item_id = v_item.id and (x.active or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'))) then
      raise exception 'line %: not a variant of this item', v_no using errcode = 'DKG04';
    end if;
    if v_var is null and not (p_mode in ('bridge', 'open', 'return', 'legacy', 'count')) and exists (select 1 from public.item_variants x where x.item_id = v_item.id and x.active) then
      raise exception 'line %: this item has variants: name which one', v_no using errcode = 'DKG12';
    end if;
    if nullif(e ->> 'lot_id', '') is not null
       and (e ->> 'lot_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: the lot is not of this item', v_no using errcode = 'DKG06';
    end if;
    v_lot := nullif(e ->> 'lot_id', '')::uuid;
    if v_lot is null and nullif(e ->> 'lot_group', '') is not null and v_groups ? (e ->> 'lot_group') then
      v_lot := (v_groups ->> (e ->> 'lot_group'))::uuid;
    end if;
    if v_lot is not null and not exists (select 1 from public.stock_lots
         where id = v_lot and workspace_id = p_workspace_id and item_id = v_item.id
         and variant_id is not distinct from v_var) then
      raise exception 'line %: the lot is not of this item', v_no using errcode = 'DKG06';
    end if;
    if e ? 'new_lot' then
      if p_mode not in ('generic', 'put_away') or p_reason <> 'receipt' or v_lot is not null or not v_fv
         or jsonb_typeof(e -> 'new_lot') <> 'object'
         or (nullif(e -> 'new_lot' ->> 'total_cost_minor', '') is null
             and coalesce(e -> 'new_lot' ->> 'cost_state', 'known') <> 'unknown') then
        raise exception 'line %: a new lot arrives from outside, with its cost', v_no using errcode = 'DKG06';
      end if;
      insert into public.stock_lots (workspace_id, item_id, variant_id, lot_code, expires_on, total_cost_minor,
                                     quantity_received, source_currency, source_rate, receipt_line_id,
                                     cost_state, cost_source)
      values (p_workspace_id, v_item.id, v_var, coalesce(e -> 'new_lot' ->> 'code', ''),
              nullif(e -> 'new_lot' ->> 'expires_on', '')::date,
              coalesce((e -> 'new_lot' ->> 'total_cost_minor')::bigint, 0),
              coalesce((e -> 'new_lot' ->> 'quantity_received')::numeric, v_qty),
              nullif(e -> 'new_lot' ->> 'source_currency', ''),
              nullif(e -> 'new_lot' ->> 'source_rate', '')::numeric,
              coalesce(nullif(e ->> 'receipt_line_id', '')::uuid, nullif(p_links ->> 'receipt_line_id', '')::uuid),
              coalesce(e -> 'new_lot' ->> 'cost_state', 'known'),
              nullif(e -> 'new_lot' ->> 'cost_source', ''))
      returning id into v_lot;
      if nullif(e ->> 'lot_group', '') is not null then
        v_groups := v_groups || jsonb_build_object(e ->> 'lot_group', v_lot::text);
      end if;
    end if;

    if v_item.tracking <> 'none' and v_lot is null and not (p_mode in ('bridge', 'open', 'return', 'legacy', 'count')) then
      raise exception 'line %: this item is tracked by lot', v_no using errcode = 'DKG06';
    end if;
    v_ack := coalesce((e ->> 'expired_ack')::boolean, false);
    -- receiving what was loaded never asks again: it left the source with its own acknowledgement
    if v_lot is not null and not v_fv and p_reason <> 'loss' and not v_ack and p_mode <> 'transfer_receive'
       and public.stock_lot_expired(v_lot, v_today) then
      perform public.stock_config_refuse(format('lines[%s].lot_id', v_no - 1), 'lot_expired');
    end if;

    begin -- #4364: the quantity part of the line; a DKG03 here asks the pieces first (handler below)
    v_part := 0;
    if v_lot is null and not v_fv and p_mode not in ('bridge', 'open', 'return') then
      for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from.id, v_qty, v_var) loop
        v_part := v_part + 1;
        if t.lot_id is not null and p_reason <> 'loss' and not v_ack and p_mode <> 'transfer_receive'
           and public.stock_lot_expired(t.lot_id, v_today) then
          perform public.stock_config_refuse(format('lines[%s].lot_id', v_no - 1), 'lot_expired');
        end if;
        v_id := public.stock_record(p_workspace_id, v_item.id, t.lot_id, v_from.id, v_to.id, t.quantity,
          v_unit, v_entered, p_at, p_reason, p_actor, p_request_id, v_no, v_part, v_links, v_var);
        v_out := v_out || jsonb_build_array(jsonb_build_object('id', v_id, 'line_no', v_no,
          'part', v_part, 'item_id', v_item.id, 'variant_id', v_var, 'lot_id', t.lot_id, 'quantity', t.quantity));
      end loop;
    else
      v_id := public.stock_record(p_workspace_id, v_item.id, v_lot, v_from.id, v_to.id, v_qty,
        v_unit, v_entered, p_at, p_reason, p_actor, p_request_id, v_no, 1, v_links, v_var);
      v_out := v_out || jsonb_build_array(jsonb_build_object('id', v_id, 'line_no', v_no,
        'part', 1, 'item_id', v_item.id, 'variant_id', v_var, 'lot_id', v_lot, 'quantity', v_qty));
    end if;
    exception when sqlstate 'DKG03' then
      -- not that much on hand: a piece that is no longer there is answered first, with its place
      if jsonb_typeof(e -> 'units') = 'array' then
        declare
          v_s text;
          v_m text;
          v_d text;
        begin
          perform public.stock_pieces_move(p_workspace_id, v_item.id, v_var, v_lot, e, v_from.id, v_to.id, p_reason, v_qty);
        exception when sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25' or sqlstate 'DKG26' then
          -- the piece refusals name their line; anything else passes as it is
          get stacked diagnostics v_s = returned_sqlstate, v_m = message_text, v_d = pg_exception_detail;
          raise exception '%', v_m using errcode = v_s,
            detail = (coalesce(nullif(v_d, '')::jsonb, '{}'::jsonb) || jsonb_build_object('line', v_no))::text;
        end;
      end if;
      raise;
    end;
    declare
      v_sqlstate text;
      v_msg text;
      v_detail text;
    begin
      -- #4432: the pieces moved, then (a second statement, which sees the pieces made) each linked to the
      -- movement of its line that carries its lot, else the first
      declare
        v_moved uuid[];
      begin
        v_moved := public.stock_pieces_move(p_workspace_id, v_item.id, v_var, v_lot, e, v_from.id, v_to.id, p_reason, v_qty);
        insert into public.stock_movement_units (workspace_id, movement_id, unit_id)
        select p_workspace_id, m.id, u.id
          from unnest(v_moved) x (unit_id)
          join public.stock_tagged_units u on u.id = x.unit_id
          cross join lateral (
            select (o ->> 'id')::uuid id from jsonb_array_elements(v_out) o
             where (o ->> 'line_no')::int = v_no
             order by ((o ->> 'lot_id') is not distinct from u.lot_id::text) desc, (o ->> 'part')::int
             limit 1) m;
      end;
    exception when sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25' or sqlstate 'DKG26' then
      -- the piece refusals name their line; anything else passes as it is
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_msg = message_text, v_detail = pg_exception_detail;
      raise exception '%', v_msg using errcode = v_sqlstate,
        detail = (coalesce(nullif(v_detail, '')::jsonb, '{}'::jsonb) || jsonb_build_object('line', v_no))::text;
    end;
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.stock_apply_lines(uuid, uuid, uuid, jsonb, text, timestamptz, jsonb, text) from public, anon, authenticated;

-- ── 4. delivering ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- p_lines: [{line_id, quantity}] in each line's own unit. Every line is checked against what is left to deliver on it, and
-- its goods leave as the invoice's post takes them (0942): the lot or the pieces it names, else the earliest expiry first.
-- The same request answers the same delivery. Refusals: DKJ01 the feature is off; DKJ02 the source or a line cannot be
-- delivered (detail: the line); DKJ03 more than is left (detail: line:left); DKJ04 a line whose pieces are named is
-- delivered whole. The stock path's own refusals (DKG…) pass as they are.
create or replace function public.deliver_goods_v1(
  p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_lines jsonb, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_done public.goods_deliveries;
  v_src jsonb;
  v_invoice uuid;
  v_from uuid;
  v_to uuid;
  v_code text;
  r jsonb;
  l jsonb;
  v_line_id uuid;
  v_qty numeric;
  v_left numeric;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_units jsonb;
  v_unit text;
  v_inv_qty numeric;
  v_base jsonb;
  v_parts jsonb;
  v_moved jsonb;
  v_fact text;
  t record;
  v_delivery uuid := gen_random_uuid();
  v_dl uuid;
  v_out jsonb := '[]'::jsonb;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  select * into v_done from public.goods_deliveries where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    return jsonb_build_object('delivery_id', v_done.id, 'replayed', true);
  end if;
  -- the source, locked: two deliveries of one source take turns
  if p_source_kind = 'invoice' then
    select i.lines into v_src from public.invoices i
     where i.id = p_source_id and i.workspace_id = p_workspace_id and i.issued_at is not null and i.voided_at is null
       for update;
    v_invoice := p_source_id;
  elsif p_source_kind = 'quote' then
    perform 1 from public.customer_quotes q
     where q.id = p_source_id and q.workspace_id = p_workspace_id and q.status = 'accepted' for update;
    if found then
      -- a quote's lines are stored flat (0828): read in the invoice's shape, the line id and quantity as its commercial
      -- part and the item as its stock part (a quote names no lot and no pieces)
      select jsonb_agg(jsonb_build_object(
               'supply', e ->> 'supply',
               'commercial', jsonb_build_object('line_id', e ->> 'line_id', 'quantity', e ->> 'quantity', 'unit', e -> 'unit'),
               'stock', jsonb_strip_nulls(jsonb_build_object('item_id', e ->> 'item_id', 'variant_id', e ->> 'variant_id'))))
        into v_src
        from public.customer_quote_decisions d
        join public.customer_quote_revisions rv on rv.id = d.revision_id
        cross join lateral jsonb_array_elements(rv.lines) e
       where d.quote_id = p_source_id;
    end if;
  end if;
  if v_src is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0
     or (select count(distinct e ->> 'line_id') from jsonb_array_elements(p_lines) e) <> jsonb_array_length(p_lines) then
    raise exception 'nothing to deliver from this source' using errcode = 'DKJ02';
  end if;
  select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- the items locked in id order, as the stock path does
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select (x #>> '{stock,item_id}')::uuid from jsonb_array_elements(v_src) x where x ->> 'supply' = 'goods')
   order by s.id for update;
  insert into public.goods_deliveries (id, workspace_id, source_kind, source_id, request_id, delivered_by_member_id)
  values (v_delivery, p_workspace_id, p_source_kind, p_source_id, p_request_id, v_actor.id);
  for r in select e from jsonb_array_elements(p_lines) e order by e ->> 'line_id' loop
    v_line_id := nullif(r ->> 'line_id', '')::uuid;
    v_qty := nullif(r ->> 'quantity', '')::numeric;
    select e into l from jsonb_array_elements(v_src) e
     where e ->> 'supply' = 'goods' and e #>> '{commercial,line_id}' = v_line_id::text;
    if l is null or v_qty is null or v_qty <= 0 then
      raise exception 'this line cannot be delivered' using errcode = 'DKJ02', detail = coalesce(r ->> 'line_id', '');
    end if;
    v_left := (l #>> '{commercial,quantity}')::numeric
      - coalesce((select g.delivered from public.goods_delivered(p_workspace_id, p_source_kind, p_source_id) g
                   where g.line_id = v_line_id), 0);
    -- an invoice issued before deliveries were on took its goods out at issue: nothing is left on it
    if v_invoice is not null and exists (
         select 1 from public.stock_movements x
          where x.workspace_id = p_workspace_id and x.invoice_id = v_invoice and x.invoice_line_id = v_line_id
            and x.reason = 'sale'
            and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id)) then
      v_left := 0;
    end if;
    if v_qty > v_left then
      raise exception 'more than is left to deliver' using errcode = 'DKJ03',
        detail = v_line_id::text || ':' || trim_scale(greatest(v_left, 0))::text;
    end if;
    select * into v_item from public.services where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    if jsonb_typeof(v_units) = 'array' and v_qty <> (l #>> '{commercial,quantity}')::numeric then
      raise exception 'a line whose pieces are named is delivered whole' using errcode = 'DKJ04', detail = v_line_id::text;
    end if;
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from, 'to', v_to,
                'invoice_line_id', case when v_invoice is not null then v_line_id end));
    v_parts := '[]'::jsonb;
    if v_item.tracking = 'none' or v_lot is not null then
      v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
        'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
    else
      v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
      if jsonb_typeof(v_units) = 'array' then
        -- the pieces named: each part is the lot its pieces carry
        select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                  'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
               bool_or(g.lot_id is null)
          into v_parts, v_fact
          from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                  from jsonb_array_elements(v_units) with ordinality u (value, o)
                  left join lateral (
                    select tu.lot_id from public.stock_tagged_units tu
                     where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                       and tu.id = coalesce(
                             case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                             (select tg.piece_id from public.stock_tags tg
                               where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                 and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                 group by p.lot_id) g;
        if v_fact::boolean then
          raise exception 'a named piece is not in stock' using errcode = 'DKG22', detail = v_line_id::text;
        end if;
      else
        -- the stock path's own choice: the earliest expiry first, a part per lot
        for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
          if t.lot_id is null then
            raise exception 'not enough in stock' using errcode = 'DKG03', detail = v_line_id::text;
          end if;
          v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
            'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
        end loop;
      end if;
    end if;
    insert into public.goods_delivery_lines (workspace_id, delivery_id, line_id, quantity)
    values (p_workspace_id, v_delivery, v_line_id, v_qty) returning id into v_dl;
    perform set_config('deskilo.invoice_links', case when v_invoice is not null then 'on' else 'off' end, true);
    -- the one place a delivery is named as a sale's document (stock_apply_lines refuses it from anyone else)
    perform set_config('deskilo.delivery_links', case when v_invoice is null then 'on' else 'off' end, true);
    v_moved := public.stock_apply_lines(p_workspace_id, v_actor.id,
      md5('delivery_sale:' || v_delivery::text || ':' || v_line_id::text)::uuid, v_parts, 'sale', now(),
      case when v_invoice is not null then jsonb_build_object('invoice_id', v_invoice)
           else jsonb_build_object('goods_delivery_id', v_delivery) end, 'generic');
    perform set_config('deskilo.invoice_links', 'off', true);
    perform set_config('deskilo.delivery_links', 'off', true);
    insert into public.goods_delivery_movements (workspace_id, delivery_line_id, movement_id)
    select p_workspace_id, v_dl, (mv ->> 'id')::uuid from jsonb_array_elements(v_moved) mv;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'line_id', v_line_id, 'quantity', trim_scale(v_qty)::text, 'left', trim_scale(v_left - v_qty)::text));
  end loop;
  return jsonb_build_object('delivery_id', v_delivery, 'replayed', false, 'lines', v_out);
end
$fn$;
revoke execute on function public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid) from public, anon;
grant execute on function public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid) to authenticated;

-- ── 5. a void and a credit note bring back what the deliveries took ────────────────────────────────────────────────────
-- Both read an invoice's sales through invoice_sale_movements: the ones written with the invoice named (its issue, or
-- its deliveries) and the ones its quote's deliveries wrote before it existed. Each brings back only what is still out.
do $patch$
declare v_def text;
begin
  select pg_get_functiondef('public.invoice_goods_return(uuid, uuid, uuid)'::regprocedure) into v_def;
  v_def := pg_temp.anchor_replace(v_def,
    $a$x.invoice_id = p_invoice_id and x.reason = 'sale' and x.invoice_line_id is not null$a$,
    $a$x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm)$a$);
  if v_def is null then raise exception '1068: the void''s sales anchor moved' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $a$'invoice_line_id', m.invoice_line_id,$a$,
    $a$'invoice_line_id', (select sm.invoice_line_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                                where sm.movement_id = m.id),$a$);
  if v_def is null then raise exception '1068: the void''s line anchor moved' using errcode = 'P0001'; end if;
  execute v_def;

  select pg_get_functiondef('public.invoice_credit_goods_return(uuid, uuid, uuid, uuid)'::regprocedure) into v_def;
  v_def := pg_temp.anchor_replace(v_def,
    $a$x.invoice_id = p_invoice_id and x.reason = 'sale' and x.invoice_line_id::text = v_line$a$,
    $a$x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)$a$);
  if v_def is null then raise exception '1068: the credit''s line anchor moved' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $a$x.invoice_id = p_invoice_id and x.reason = 'sale' and x.invoice_line_id is not null$a$,
    $a$x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm)$a$);
  if v_def is null then raise exception '1068: the credit''s sales anchor moved' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;


-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('goods_deliveries', null),
('goods_delivery_lines', null),
('goods_delivery_movements', null);
-- END EXPORT TABLE ROWS

-- the builtin association template writes the feature flags: it names every feature of the tree, goodsDelivery among them
-- (dart run tool/build_builtin_templates.dart)
-- restates 1066
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the setup levels name goodsDelivery (dart run tool/build_setup_steps.dart, #2923)
-- restates 1066
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","goodsDelivery"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1068);
