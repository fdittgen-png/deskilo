-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_write_lines(p_workspace_id uuid, p_purchase_id uuid, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  n int := 0;
  v_gross bigint;
  v_net bigint;
  v_tax bigint;
  v_rec bigint;
  v_kind text;
  v_site uuid;
  v_rkind text;
  v_rid uuid;
  v_found boolean;
  v_rsite uuid;
  v_item uuid;
  v_qty numeric;
  v_price boolean;
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array'
     or jsonb_array_length(p_lines) not between 1 and 200 then
    perform public.refuse('DKG11', '{"field": "lines", "reason": "count"}'::jsonb, 'a purchase has between 1 and 200 lines');
  end if;
  delete from public.purchase_lines where purchase_id = p_purchase_id;
  for e in select value from jsonb_array_elements(p_lines) loop
    n := n + 1;
    v_gross := (e ->> 'gross_cents')::bigint;
    if v_gross is null or v_gross < 0 then perform public.refuse('DKG11', '{"field": "gross", "reason": "missing"}'::jsonb, 'a line needs a gross amount'); end if;
    v_net := nullif(e ->> 'net_cents', '')::bigint;
    v_tax := nullif(e ->> 'tax_cents', '')::bigint;
    if (v_net is null) <> (v_tax is null) then
      perform public.refuse('DKG11', '{"field": "net", "reason": "incomplete"}'::jsonb, 'net and tax are given together or not at all');
    end if;
    if v_net is not null and v_net + v_tax <> v_gross then
      perform public.refuse('DKG11', '{"field": "gross", "reason": "sum"}'::jsonb, 'net plus tax is not the gross amount');
    end if;
    v_rec := nullif(e ->> 'recoverable_tax_cents', '')::bigint;
    if v_rec is not null and (v_tax is null or v_rec < 0 or v_rec > v_tax) then
      perform public.refuse('DKG11', '{"field": "recoverable_tax", "reason": "range"}'::jsonb, 'the recoverable tax lies between 0 and the tax');
    end if;
    v_kind := coalesce(nullif(e ->> 'recognition_kind', ''), 'unresolved');
    if coalesce((e ->> 'is_service')::boolean, false) and v_kind <> 'operating' then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].is_service', n - 1), 'reason', 'not_operating'),
        'a bought service is a day-to-day cost');
    end if;
    -- Where the cost belongs: the space's own site and resource, never
    -- another space's; a resource alone names its site.
    v_site := nullif(e ->> 'cost_site_id', '')::uuid;
    v_rkind := nullif(e ->> 'resource_kind', '');
    v_rid := nullif(e ->> 'resource_id', '')::uuid;
    if (v_rkind is null) <> (v_rid is null) then
      perform public.refuse('DKG11', '{"field": "resource", "reason": "incomplete"}'::jsonb, 'a resource is named by its kind and its id');
    end if;
    if v_rkind is not null then
      if v_rkind not in ('level', 'office', 'desk', 'seat') then
        perform public.refuse('DKN04', '{"field": "resource_kind", "reason": "unknown"}'::jsonb, 'unknown resource kind');
      end if;
      v_found := false;
      v_rsite := null;
      select r.found, r.site_id into v_found, v_rsite
        -- the day of the bill, now while it has none
        from public.purchase_resource_site(p_workspace_id, v_rkind, v_rid, (select coalesce(d.original_date, d.received_on)
               from public.purchase_documents d where d.id = p_purchase_id and d.workspace_id = p_workspace_id)) r;
      if not coalesce(v_found, false) then perform public.refuse('DKN04', '{"field": "resource", "reason": "unknown"}'::jsonb, 'unknown resource'); end if;
      if v_site is not null and v_rsite is not null and v_site <> v_rsite then
        perform public.refuse('DKG11', '{"field": "site", "reason": "other_site"}'::jsonb, 'the resource lies on another site');
      end if;
      -- a site that was deleted since is not written on the line: the place still says it
      v_site := coalesce(v_site, (select s.id from public.sites s where s.id = v_rsite and s.workspace_id = p_workspace_id));
    end if;
    -- #3294 step 4 -- the item the line bought: a catalogue entry of this
    -- space, with how many of it; an item without a quantity is refused.
    v_item := nullif(e ->> 'service_id', '')::uuid;
    -- a line for the price alone names the goods it corrects and an amount, and no pieces of them
    v_price := coalesce((e ->> 'price_only')::boolean, false);
    if v_price and not exists (select 1 from public.purchase_documents d where d.id = p_purchase_id and d.kind = 'credit_note') then
      perform public.refuse('DKG11', '{"field": "price_only", "reason": "not_a_credit_note"}'::jsonb, 'only a credit note corrects a price alone');
    end if;
    if v_price and v_gross = 0 then
      perform public.refuse('DKG11', '{"field": "gross", "reason": "not_positive"}'::jsonb, 'a price is corrected by an amount above zero');
    end if;
    v_qty := case when v_price then 0 else coalesce(nullif(e ->> 'quantity', '')::numeric, 1) end;
    if v_item is not null then
      if not exists (select 1 from public.services s
                      where s.id = v_item and s.workspace_id = p_workspace_id) then
        perform public.refuse('DKN04', '{"field": "item", "reason": "unknown"}'::jsonb, 'unknown item');
      end if;
      if not v_price and (nullif(e ->> 'quantity', '') is null or v_qty <= 0) then
        perform public.refuse('DKG11', '{"field": "quantity", "reason": "not_positive"}'::jsonb, 'an item is bought in a quantity above zero');
      end if;
    end if;
    if v_item is not null and not public.unit_is_pickable(p_workspace_id, e ->> 'unit', v_item) then
      perform public.stock_config_refuse(format('lines[%s].unit', n - 1), 'unit_unknown');
    end if;
    if v_site is not null and not exists (
         select 1 from public.sites s where s.id = v_site and s.workspace_id = p_workspace_id) then
      perform public.refuse('DKN04', '{"field": "site", "reason": "unknown"}'::jsonb, 'unknown site');
    end if;
    insert into public.purchase_lines
      (workspace_id, purchase_id, line_no, description, quantity, unit, gross_cents,
       net_cents, tax_cents, tax_rate_percent, recoverable_tax_cents,
       nonrecoverable_tax_cents, tax_component_keys, supply, recognition_kind,
       cost_site_id, resource_kind, resource_id, service_id, is_service, price_only)
    values
      (p_workspace_id, p_purchase_id, n, left(coalesce(e ->> 'description', ''), 500),
       v_qty, left(coalesce(e ->> 'unit', ''), 20),
       v_gross, v_net, v_tax, nullif(e ->> 'tax_rate_percent', '')::numeric, v_rec,
       case when v_rec is null then null else v_tax - v_rec end,
       coalesce(array(select jsonb_array_elements_text(e -> 'tax_component_keys')), '{}'),
       e -> 'supply', v_kind, v_site, v_rkind, v_rid, v_item, coalesce((e ->> 'is_service')::boolean, false), v_price);
  end loop;
end;
$function$
