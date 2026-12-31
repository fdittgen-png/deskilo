-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_fields_check(w uuid, op text, data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 entry boolean := op in ('add','convert');
 name text := case when entry then 'label' else 'title' end;
 first_day text := case when entry then 'day' else 'starts' end;
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 kept public.freelance_projects; -- the project as it stands: what it has may stay, also after it left the lists
 field text;
 amount numeric;
 wrong jsonb;
 goods jsonb; -- what the issuer of invoices finds missing on a line of this item
begin
 if not entry then select * into kept from public.freelance_projects where workspace_id=w and id=(data->>'id')::uuid; end if;
 wrong:=case
  when coalesce(trim(data->>name),'')='' then jsonb_build_object('field',name,'reason','missing')
  when length(trim(data->>name))>(case when entry then 180 else 90 end) then jsonb_build_object('field',name,'reason','too_long')
  when entry and (data->>'kind' in ('Time','Sale','Purchase','Event','Partner')) is not true then '{"field": "kind", "reason": "unknown"}'
  when data->>first_day is null then jsonb_build_object('field',first_day,'reason','missing')
  when entry and data->>'minutes' is null then '{"field": "minutes", "reason": "missing"}'
  when entry and (data->>'billable')::boolean is false and data->>'kind'<>'Time' then '{"field": "billable", "reason": "unexpected"}'
  when entry and (data->>'billable')::boolean is false and data->>'sell' is not null then '{"field": "sell", "reason": "unexpected"}'
  when entry and (data->>'billable')::boolean is false and (data->>'extra')::boolean then '{"field": "extra", "reason": "unexpected"}'
  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null and (data->>'billable')::boolean is not false then '{"field": "sell", "reason": "missing"}'
  when entry and (data->>'sell_gross')::boolean and (data->>'sell' is null or data->>'kind' not in ('Time','Sale')) then '{"field": "sell_gross", "reason": "unexpected"}'
  when entry and data->>'supplier' is null and (data->>'kind'='Purchase' or data->>'kind'='Partner' and data->>'worker' is null) then '{"field": "supplier", "reason": "missing"}'
  when entry and data->>'kind'='Time' and data->>'supplier' is null and data ? 'worker' and data->>'worker' is null then '{"field": "worker", "reason": "missing"}'
  when entry and data->>'kind' in ('Sale','Purchase') and data->>'worker' is not null then '{"field": "worker", "reason": "unexpected"}'
  when entry and data->>'worker' is not null and data->>'supplier' is not null then '{"field": "worker", "reason": "not_both"}'
  when entry and data->>'kind'<>'Sale' and coalesce(data->>'quantity',data->>'unit',data->>'item',data->>'variant') is not null then
   jsonb_build_object('field',(select f from unnest(array['quantity','unit','item','variant']) f where data->>f is not null limit 1),'reason','unexpected')
  when entry and data->>'kind'<>'Event' and nullif(btrim(data->>'place'),'') is not null then '{"field": "place", "reason": "unexpected"}'
  when entry and length(btrim(data->>'place'))>120 then '{"field": "place", "reason": "too_long"}'
  when entry and length(trim(data->>'unit'))>20 then '{"field": "unit", "reason": "too_long"}'
  when entry and data->>'item' is null and data->>'variant' is not null then '{"field": "item", "reason": "missing"}'
  -- a category picked from the list replaces the text beside it, so only a typed one is measured
  when not entry and nullif(data->>'category_id','') is null and length(trim(data->>'category'))>60 then '{"field": "category", "reason": "too_long"}'
  when not entry and (data->>'ends')::date<(data->>'starts')::date then '{"field": "ends", "reason": "before_start"}'
  when not entry and data->>'lead' is not null and (data->>'lead')::uuid is distinct from kept.lead and not exists(select from public.members m
    where m.workspace_id=w and m.id=(data->>'lead')::uuid and m.status='active' and not m.is_kiosk) then '{"field": "lead", "reason": "unknown"}'
  when not entry and data->>'supply' not in ('general','property') then '{"field": "supply", "reason": "unknown"}'
  when not entry and nullif(btrim(data->>'place_country'),'') is not null and (case when data ? 'supply' then data->>'supply' else kept.supply end) is distinct from 'property' then
   '{"field": "place_country", "reason": "unexpected"}'
  when not entry and nullif(btrim(data->>'place_country'),'') is not null and public.country_known(public.eu_country_code(data->>'place_country'),'postal') is not true then
   '{"field": "place_country", "reason": "unknown"}'
  when not entry and data->>'vat_rate_id' is not null and (data->>'vat_rate_id')::uuid is distinct from kept.vat_rate_id and not exists(select
    from public.vat_rates r where r.workspace_id=w and r.id=(data->>'vat_rate_id')::uuid and r.active) then '{"field": "vat_rate_id", "reason": "unknown"}' end;
 if wrong is null and entry and data->>'item' is not null then
  -- the issuer of invoices is asked, so that no sale is filed whose invoice it would refuse; the two countries are the invoice's to judge
  goods:=public.standalone_invoice_goods_input(w,jsonb_build_object('item_id',data->'item','variant_id',data->'variant','unit',jsonb_build_object('code',trim(data->>'unit'))),1,'','','auto')->'missing';
  wrong:=case when goods ? 'line_1_goods_off' then '{"field": "item", "reason": "goods_off"}'
   when goods ? 'line_1_item' then '{"field": "item", "reason": "unknown"}'
   when goods ? 'line_1_variant' then jsonb_build_object('field','variant','reason',case when data->>'variant' is null then 'missing' else 'unknown' end)
   when goods ? 'line_1_unit' then '{"field": "unit", "reason": "unknown"}' end;
 end if;
 foreach field in array case when entry then array['sell','cost','cost_net','minutes','quantity'] else array['hours','budget','cost_budget'] end loop
  exit when wrong is not null;
  amount:=(data->>field)::numeric;
  if field='hours' then amount:=round(amount,2); end if; -- as the column keeps them
  if field='quantity' then digits:=6; end if; -- as a line of an invoice keeps it; it comes last
  if amount<=0 or amount='NaN' then wrong:=jsonb_build_object('field',field,'reason','not_positive');
  elsif amount>(case field when 'minutes' then 525600 when 'hours' then 99999999 when 'quantity' then 999999999999 when 'budget' then 999999999999 when 'cost_budget' then 999999999999 else 9999999999 end) then
   wrong:=jsonb_build_object('field',field,'reason','too_large');
  elsif field not in ('hours','minutes') and scale(trim_scale(amount))>digits then
   wrong:=jsonb_build_object('field',field,'reason','precision','digits',digits);
  end if;
 end loop;
 if wrong is not null then perform public.refuse('DKG11', wrong, (wrong->>'field')||' '||(wrong->>'reason')); end if;
end $function$
