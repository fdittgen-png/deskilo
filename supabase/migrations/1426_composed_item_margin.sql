-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- The item figures cost a charged item that is made of others by its components.
--   * Before: a composed item was costed by the bills of the item itself. Bought ready made once and made from others since,
--     it kept its old cost and showed a margin that was too good; never bought itself, it showed none.
--   * Now: the cost is the sum of what its components cost, each by the quantity that left and by the method of the business
--     (average or last). With one component of unknown cost the margin is unknown.
--   * A component bought in another unit than its stock is counted in is converted; a unit that does not convert makes its
--     cost unknown.
--   * A plain item reads as before, and so does every key of the answer.

-- restates 0675: 56 of 296 lines change
CREATE OR REPLACE FUNCTION public.kpi_item_margins(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- A technical bound on the listed rows, not a business value.
  c_rows constant int := 20;
  v_currency text; v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_method text; v_mixed boolean;
  v_lines jsonb; v_sales jsonb; v_cost jsonb;
  -- What one unit of the stock of an item costs, for what a composed item is made of.
  v_part_cost jsonb;
  v_prices jsonb; v_products jsonb; v_vendors jsonb;
  v_unresolved int; v_ambiguous int; v_cost_unresolved int;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'items.unit_prices')
     or not public.kpi_readable(p_workspace_id, 'items.product_margin') then
    raise exception 'not allowed to read the item figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    raise exception 'the purchase figures are not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + interval '23 months' then
    raise exception 'the KPI months must be YYYY-MM, from <= to, at most 24 months'
      using errcode = '22023';
  end if;

  select w.currency_code, coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  if v_currency is null or btrim(v_currency) = '' then
    raise exception 'the workspace has no currency' using errcode = '22023';
  end if;
  v_currency := upper(v_currency);
  v_now_month := to_char(now() at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;
  v_method := coalesce(public.setting_value(p_workspace_id, 'purchase.item_cost_method') #>> '{}', 'average');
  if v_method not in ('average', 'last') then v_method := 'average'; end if;

  -- Every item line of an approved bill or receipt dated up to the end of
  -- the period: its item (the line's own, else the supply its receipt
  -- restocked), units, cost and supplier.
  with raw as (
    select l.id, l.created_datetime, d.supplier_id, upper(d.currency) as currency,
           coalesce(d.original_date, d.received_on) as dated,
           coalesce(l.service_id,
             (select s.id from public.services s
               where s.workspace_id = p_workspace_id
                 and s.id::text = l.supply ->> 'service_id')) as item,
           -- How many items carry the name of a supply that names no item:
           -- never a match, only counted.
           (select count(*) from public.services s
             where s.workspace_id = p_workspace_id
               and lower(btrim(s.name)) = lower(btrim(l.supply ->> 'name'))) as namesakes,
           case when l.service_id is null and (l.supply ->> 'quantity') ~ '^[0-9]+(\.[0-9]+)?$'
                then (l.supply ->> 'quantity')::numeric else l.quantity end as qty,
           -- A supply is counted in the unit of the stock; a line says the unit it was bought in.
           case when l.service_id is not null then nullif(btrim(l.unit), '') end as bought_in,
           case when l.net_cents is null then l.gross_cents
                when l.nonrecoverable_tax_cents is null then l.net_cents + l.tax_cents
                else l.net_cents + l.nonrecoverable_tax_cents end::bigint as cost
      from public.purchase_lines l
      join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
     where l.workspace_id = p_workspace_id and d.state = 'approved'
       and d.kind in ('bill', 'member_receipt')
       and coalesce(d.original_date, d.received_on) <= v_cut
       and (l.service_id is not null or l.supply is not null)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'item', r.item, 'supplier_id', r.supplier_id, 'currency', r.currency,
           'dated', r.dated, 'created', r.created_datetime, 'qty', r.qty, 'cost', r.cost,
           -- the same quantity in the unit of the stock; null when the unit does not convert to it
           'stocked', (select r.qty * f.num / f.den
                         from public.services s
                        cross join lateral public.unit_factor(p_workspace_id, s.id, r.bought_in, s.inventory_unit) f
                        where s.id = r.item),
           'in_range', r.dated >= v_start)) filter (where r.item is not null and r.qty > 0), '[]'::jsonb),
         count(*) filter (where r.item is null and r.dated >= v_start and r.namesakes <= 1),
         count(*) filter (where r.item is null and r.dated >= v_start and r.namesakes > 1),
         -- ... and every such line the unit costs read, up to the period's
         -- end: an earlier purchase of an item left out moves its cost.
         count(*) filter (where r.item is null)
    into v_lines, v_unresolved, v_ambiguous, v_cost_unresolved
    from raw r;

  -- What each item sold in the months: the confirmed consumptions, by their
  -- billing month, net of VAT. A consumption that took the components of its
  -- item says them in its movements; 'own' counts the units sold as themselves.
  with sold as (
          select e.id, (e.payload ->> 'service_id')::uuid as item,
                 coalesce((e.payload ->> 'quantity')::numeric, 1) as units,
                 public.vat_split_net(le.amount_cents, coalesce(le.vat_percent, 0)) as net
            from public.events e
            join public.ledger_entries le on le.event_id = e.id and le.kind = 'charge'
           where e.workspace_id = p_workspace_id and e.type = 'service_charge'
             and e.status = 'confirmed' and le.period between p_from and p_to
             and (e.payload ->> 'service_id') ~ '^[0-9a-f-]{36}$'
  ), taken as (
    select m.event_id, m.item_id as part, sum(m.quantity) as quantity
      from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.reason = 'sale' and m.composition_id is not null
       and m.event_id in (select s.id from sold s)
     group by 1, 2
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'item', x.item, 'units', x.units, 'net', x.net, 'own', x.own,
           'parts', (select jsonb_object_agg(p.part, p.quantity)
                       from (select t.part, sum(t.quantity) as quantity from taken t
                              where t.event_id in (select s.id from sold s where s.item = x.item)
                              group by 1) p))), '[]'::jsonb)
    into v_sales
    from (select s.item, sum(s.units) as units, sum(s.net) as net,
                 coalesce(sum(s.units) filter (where not exists (select 1 from taken t where t.event_id = s.id)), 0) as own
            from sold s group by 1) x;

  v_mixed := exists (select 1 from jsonb_array_elements(v_lines) e
                      where e ->> 'currency' <> v_currency);

  -- What one unit of each item costs at the end of the period, by the method.
  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, supplier_id uuid, currency text, dated date, created timestamptz,
      qty numeric, cost bigint, in_range boolean)
  )
  select coalesce(jsonb_object_agg(c.item, c.unit_cost), '{}'::jsonb)
    into v_cost
    from (select l.item,
                 case when v_method = 'last'
                      then (array_agg(l.cost / l.qty order by l.dated desc, l.created desc))[1]
                      else sum(l.cost) / nullif(sum(l.qty), 0) end as unit_cost
            from lines l group by 1) c;

  -- The same per unit of the stock, in which the movements of a component count;
  -- unknown when a bill it rests on names a unit that does not convert.
  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, dated date, created timestamptz, stocked numeric, cost bigint)
  )
  select coalesce(jsonb_object_agg(c.item, c.unit_cost), '{}'::jsonb)
    into v_part_cost
    from (select l.item,
                 case when v_method = 'last'
                      then (array_agg(l.cost / nullif(l.stocked, 0) order by l.dated desc, l.created desc))[1]
                      when bool_and(l.stocked is not null) then sum(l.cost) / nullif(sum(l.stocked), 0) end as unit_cost
            from lines l group by 1) c;

  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, supplier_id uuid, currency text, dated date, created timestamptz,
      qty numeric, cost bigint, in_range boolean)
  ), pairs as (
    select l.item, l.supplier_id, sum(l.qty) as units, sum(l.cost) as cost,
           row_number() over (order by sum(l.cost) desc, l.item, l.supplier_id) as rank
      from lines l where l.in_range group by 1, 2
  )
  select jsonb_build_object(
           'items', (select count(distinct item) from pairs),
           'lines', (select count(*) from lines where in_range),
           'unresolved_lines', v_unresolved,
           'ambiguous_lines', v_ambiguous,
           'cost_minor', case when v_mixed then null else (select coalesce(sum(cost), 0) from pairs)::text end,
           'rows', coalesce((select jsonb_agg(jsonb_build_object(
                     'item_id', p.item, 'item', s.name, 'supplier_id', p.supplier_id,
                     'supplier', sp.name, 'units', p.units,
                     'cost_minor', case when v_mixed then null else p.cost::text end,
                     'unit_price_minor', case when v_mixed then null else round(p.cost / p.units)::text end)
                   order by p.rank)
                   from pairs p
                   join public.services s on s.id = p.item
                   left join public.suppliers sp on sp.id = p.supplier_id
                  where p.rank <= c_rows), '[]'::jsonb))
    into v_prices;

  with sales as (
    select * from jsonb_to_recordset(v_sales) x(item uuid, units numeric, net bigint, own numeric, parts jsonb)
  ), costed as (
    -- A composed item costs what its components cost, all of them or none; what was sold as itself, its own cost.
    select s.item, s.units, s.net,
           case when s.parts is null then (v_cost ->> s.item::text)::numeric
                else (made.cost + case when s.own = 0 then 0 else s.own * (v_cost ->> s.item::text)::numeric end)
                     / nullif(s.units, 0) end as unit_cost
      from sales s
     cross join lateral (
       select case when bool_and(v_part_cost ->> p.key is not null)
                   then sum(p.value::numeric * (v_part_cost ->> p.key)::numeric) end as cost
         from jsonb_each_text(coalesce(s.parts, '{}'::jsonb)) p) made
  ), rows as (
    select c.*, case when c.unit_cost is null then null else round(c.units * c.unit_cost)::bigint end as cogs,
           row_number() over (order by c.net desc, c.item) as rank
      from costed c
  )
  select jsonb_build_object(
           'method', v_method,
           'items', count(*),
           'uncosted', count(*) filter (where unit_cost is null),
           'unresolved_cost_lines', v_cost_unresolved,
           'revenue_minor', case when v_mixed then null else coalesce(sum(net), 0)::text end,
           -- The cost and margin of the costed items only, with their
           -- revenue beside them; none costed: unknown, never 0.
           'costed_revenue_minor', case when v_mixed or (count(*) > 0 and count(cogs) = 0) then null
                                        else coalesce(sum(net) filter (where cogs is not null), 0)::text end,
           'cost_minor', case when v_mixed or (count(*) > 0 and count(cogs) = 0) then null
                              else coalesce(sum(cogs) filter (where cogs is not null), 0)::text end,
           'margin_minor', case when v_mixed or (count(*) > 0 and count(cogs) = 0) then null
                                else coalesce(sum(net - cogs) filter (where cogs is not null), 0)::text end,
           'rows', coalesce(jsonb_agg(jsonb_build_object(
                     'item_id', r.item, 'item', sv.name, 'units', r.units,
                     'revenue_minor', case when v_mixed then null else r.net::text end,
                     'unit_cost_minor', case when v_mixed or r.unit_cost is null then null
                                             else round(r.unit_cost)::text end,
                     'cost_minor', case when v_mixed then null else r.cogs::text end,
                     'margin_minor', case when v_mixed or r.cogs is null then null
                                          else (r.net - r.cogs)::text end)
                   order by r.rank) filter (where r.rank <= c_rows), '[]'::jsonb))
    into v_products
    from rows r join public.services sv on sv.id = r.item;

  -- Each supplier against the lowest unit price paid for the same item in
  -- the months: what its units cost above that price.
  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, supplier_id uuid, currency text, dated date, created timestamptz,
      qty numeric, cost bigint, in_range boolean)
  ), bought as (
    select l.supplier_id, l.item, sum(l.qty) as units, sum(l.cost) as cost,
           sum(l.cost) / sum(l.qty) as unit_price
      from lines l
     where l.in_range and l.supplier_id is not null
     group by 1, 2
  ), priced as (
    select b.*, min(b.unit_price) over (partition by b.item) as lowest,
           count(*) over (partition by b.item) as offers
      from bought b
  ), per_supplier as (
    select p.supplier_id, count(*) as items,
           count(*) filter (where p.offers > 1) as compared,
           sum(p.units) as units, sum(p.cost) as cost,
           round(sum((p.unit_price - p.lowest) * p.units))::bigint as premium
      from priced p group by 1
  )
  select jsonb_build_object(
           'suppliers', count(*),
           'margin_minor', null,
           'premium_minor', case when v_mixed then null else coalesce(sum(premium), 0)::text end,
           'rows', coalesce(jsonb_agg(jsonb_build_object(
                     'supplier_id', p.supplier_id, 'supplier', sp.name,
                     'items', p.items, 'compared_items', p.compared, 'units', p.units,
                     'cost_minor', case when v_mixed then null else p.cost::text end,
                     'premium_minor', case when v_mixed then null else p.premium::text end)
                   order by p.premium desc, sp.name, p.supplier_id), '[]'::jsonb))
    into v_vendors
    from per_supplier p join public.suppliers sp on sp.id = p.supplier_id;

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  -- The supplier margin is never known (see above); the products' margin
  -- leaves the uncosted items out.
  v_reasons := v_reasons || 'no_consumption_link'::text;
  if (v_products ->> 'uncosted')::int > 0 then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'uncosted_items'::text;
  end if;
  if v_unresolved + v_ambiguous + v_cost_unresolved > 0 then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'unresolved_items'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'items.margins', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz, 'cutoff', v_cut,
    'currency', v_currency,
    'cost_method', v_method,
    'unit_prices', v_prices,
    'products', v_products,
    'vendors', v_vendors,
    'quality', to_jsonb(array(select distinct q from unnest(v_quality) q order by q)),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now());
end
$function$;
revoke execute on function public.kpi_item_margins(uuid, text, text) from public, anon;

select public.set_deskilo_schema_version(1426);
