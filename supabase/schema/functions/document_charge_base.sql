-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charge_base(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text, p_on date)
 RETURNS TABLE(line_no integer, goods boolean, stopped boolean, vat_rate_id uuid, percent numeric, net bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_regime text;
  v_buyer jsonb := public.standalone_invoice_buyer(p_workspace_id, p_member_id);
  v_day date := least(p_on, public.workspace_today(p_workspace_id));
  v_default uuid;
  v_line jsonb;
  v_item uuid;
  v_general text;
  v_property text;
begin
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');
  -- a category the customer or the place gives leaves no percentage; goods are asked for as a general supply, as the
  -- issuer asks for them
  select max(c.category) filter (where c.supply = 'general'), max(c.category) filter (where c.supply = 'property')
    into v_general, v_property
    from (select s.supply, public.supply_vat_category_for(p_workspace_id, v_day, coalesce(v_buyer ->> 'vat_treatment', 'auto'),
                   s.supply, v_regime, public.member_issuer_country(p_workspace_id, p_member_id),
                   coalesce(nullif(v_buyer ->> 'country', ''), v_ws.country_code),
                   coalesce(public.invoice_legal_snapshot(p_workspace_id, p_member_id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown'),
                   coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true)) as category
            from (values ('general'), ('property')) s (supply)) c;
  select r.id into v_default from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active order by r.valid_from desc limit 1;
  for v_line in select e from jsonb_array_elements(p_lines) e where not e ? 'charge' loop
    line_no := (v_line ->> 'line_no')::integer;
    goods := v_line ->> 'supply' = 'goods';
    stopped := coalesce((v_line #>> '{policies,delivery_charges}')::boolean, true) is false;
    vat_rate_id := null;
    if v_regime <> 'not_subject' then
      -- goods without a rate of their own are issued with their item's, anything else with the business's default
      v_item := case when goods then (v_line ->> 'item_id')::uuid end;
      select r.id into vat_rate_id from public.vat_rates r
       where r.workspace_id = p_workspace_id
         and r.id = coalesce((v_line ->> 'vat_rate_id')::uuid,
                             (select s.vat_rate_id from public.services s where s.id = v_item and s.workspace_id = p_workspace_id),
                             case when v_item is not null then public.item_rate_in_force(p_workspace_id, v_item, 'vat_rate_id') end,
                             v_default);
    end if;
    percent := coalesce(public.vat_rate_percent_at(vat_rate_id, v_day), 0);
    -- the words and the unit of a line change nothing about its amount, so a draft without them still has a net
    net := coalesce((public.standalone_invoice_line_v1(
             v_line || '{"description": "-", "supply": "general", "unit": {"code": "-", "label": "-"}}'::jsonb, 1, p_currency,
             case when case when v_line ->> 'supply' = 'property' then v_property else v_general end <> '' then 0
                  else percent end, '', v_day)
             #>> '{line,commercial,amounts,net_minor}')::bigint, 0);
    return next;
  end loop;
end;
$function$
