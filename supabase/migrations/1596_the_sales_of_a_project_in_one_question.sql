-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the same answers, sooner: no name, no parameter and no amount changes)
--
-- The prices with the VAT in them on a project are reckoned in one go (#5930).
--
--   * What an hour or a sale with such a price comes to before VAT was asked once for each day of the project, and each time the customer, their
--     address and the rules between the two countries were read anew. A project with an hour on each working day of a year waited for that 250 times,
--     and its page for seconds.
--   * The lines of all days are now asked for together. The customer is read once, the rules once for each day, and the percentage of a rate once
--     for each day and rate. Each line is still reckoned at the rate of its own day, as the invoice does.
--   * The charges of a quote, an order or an invoice ask as before, for lines of one day.

create function public.document_lines_base(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text)
returns table(line_no integer, goods boolean, stopped boolean, vat_rate_id uuid, percent numeric, net bigint)
language plpgsql stable security definer set search_path to 'public' as $function$
-- what each of the lines comes to before VAT, on its own day, "on"; a line of a charge is left out
declare
  v_ws public.workspaces;
  v_regime text;
  v_buyer jsonb := public.standalone_invoice_buyer(p_workspace_id, p_member_id);
  v_today date := public.workspace_today(p_workspace_id);
  v_seller text := public.member_issuer_country(p_workspace_id, p_member_id);
  v_capacity text := coalesce(public.invoice_legal_snapshot(p_workspace_id, p_member_id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown');
  v_day date;
  v_default uuid;
  v_line jsonb;
  v_item uuid;
  v_general text;
  v_property text;
  v_known jsonb := '{}'; -- the percentages of the day by their rate
begin
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');
  select r.id into v_default from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active order by r.valid_from desc limit 1;
  for v_line in select e.line from jsonb_array_elements(p_lines) with ordinality e (line, at) where not e.line ? 'charge'
                 order by least((e.line ->> 'on')::date, v_today), e.at loop
    if v_day is distinct from least((v_line ->> 'on')::date, v_today) or v_general is null then
      v_day := least((v_line ->> 'on')::date, v_today);
      v_known := '{}';
      -- a category the customer or the place gives leaves no percentage; goods are asked for as a general supply, as the
      -- issuer asks for them
      select coalesce(max(c.category) filter (where c.supply = 'general'), ''), max(c.category) filter (where c.supply = 'property')
        into v_general, v_property
        from (select s.supply, public.supply_vat_category_for(p_workspace_id, v_day, coalesce(v_buyer ->> 'vat_treatment', 'auto'),
                       s.supply, v_regime, v_seller, coalesce(nullif(v_buyer ->> 'country', ''), v_ws.country_code), v_capacity,
                       coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true)) as category
                from (values ('general'), ('property')) s (supply)) c;
    end if;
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
    if vat_rate_id is null then
      percent := 0;
    else
      if not v_known ? vat_rate_id::text then
        v_known := v_known || jsonb_build_object(vat_rate_id, coalesce(public.vat_rate_percent_at(vat_rate_id, v_day), 0));
      end if;
      percent := (v_known ->> vat_rate_id::text)::numeric;
    end if;
    -- the words and the unit of a line change nothing about its amount, so a draft without them still has a net
    net := coalesce((public.standalone_invoice_line_v1(
             v_line || '{"description": "-", "supply": "general", "unit": {"code": "-", "label": "-"}}'::jsonb, 1, p_currency,
             case when case when v_line ->> 'supply' = 'property' then v_property else v_general end <> '' then 0
                  else percent end, '', v_day)
             #>> '{line,commercial,amounts,net_minor}')::bigint, 0);
    return next;
  end loop;
end;
$function$;
revoke execute on function public.document_lines_base(uuid, uuid, jsonb, text) from public, anon, authenticated;

-- restates 1395: the reckoning itself moved into document_lines_base
create or replace function public.document_charge_base(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text, p_on date)
returns table(line_no integer, goods boolean, stopped boolean, vat_rate_id uuid, percent numeric, net bigint)
language sql stable security definer set search_path to 'public' as $function$
  -- the lines of one document, all of them on the day [p_on], whatever they say themselves
  select b.* from public.document_lines_base(p_workspace_id, p_member_id,
    (select jsonb_agg(e.line || jsonb_build_object('on', p_on) order by e.at) from jsonb_array_elements(p_lines) with ordinality e (line, at)), p_currency) b;
$function$;
revoke execute on function public.document_charge_base(uuid, uuid, jsonb, text, date) from public, anon, authenticated;

-- restates 1562: the lines of all days are asked for together
create or replace function public.project_sales_net(w uuid, entries project_entries[])
returns table(entry uuid, net bigint)
language sql stable set search_path to 'public' as $function$
 -- what each of these entries whose price has the VAT in it comes to before VAT, in the smallest unit of the money: document_lines_base says it
 -- of a line as the issuer of invoices does, at the rate of its day. Once for each project, because the customer is the project's
 with place as materialized (
  select p.id,p.customer,p.supply,p.vat_rate_id,b.currency_code,
    -- a building abroad has no VAT of this seller in its price
    case when p.supply='property' and b.vat_regime='vat_registered' and p.place_country<>''
     then public.eu_country_code(p.place_country)<>public.eu_country_code(public.member_issuer_country(w,p.customer)) else false end abroad
   from public.freelance_projects p join public.workspaces b on b.id=w
   where p.workspace_id=w and p.id in (select x.project from unnest(entries) x where x.workspace_id=w and x.sell_gross)
 ), line as materialized (
  select x.id,x.project,row_number() over (order by x.id)::int line_no,
    jsonb_build_object('on',x.day,'quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end)::text,'unit_price',x.sell::text,
     'basis',case when x.item is null and p.abroad then 'net' else 'gross' end,
     'line_id',x.id,'sells','service','supply',case when x.item is null then coalesce(p.supply,'general') else 'goods' end,'item_id',x.item,
     'vat_rate_id',coalesce(i.vat_rate_id,case when i.id is not null then public.item_rate_in_force(w,i.id,'vat_rate_id') end,p.vat_rate_id)) said
   from unnest(entries) x join place p on p.id=x.project
    left join public.services i on i.workspace_id=w and i.id=x.item
   where x.workspace_id=w and x.sell_gross
 )
 select l.id,c.net from (select g.project,jsonb_agg(g.said||jsonb_build_object('line_no',g.line_no)) lines from line g group by 1) d
  join place p on p.id=d.project
  cross join lateral public.document_lines_base(w,p.customer,d.lines,p.currency_code) c join line l on l.line_no=c.line_no
$function$;
revoke execute on function public.project_sales_net(uuid, public.project_entries[]) from public, anon, authenticated;

select public.set_deskilo_schema_version(1596);
