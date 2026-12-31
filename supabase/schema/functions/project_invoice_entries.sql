-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_invoice_entries(w uuid, op text, data jsonb, p freelance_projects, buys boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
 asked uuid := case when op='invoice' then (data->>'request_id')::uuid end;
 -- the same choice is the same request, in whatever order it was sent
 chosen uuid[] := case when op='bill' then array[(data->>'id')::uuid]
  else array(select distinct x::uuid from jsonb_array_elements_text(data->'entries') x order by 1) end;
 sold uuid[]; -- those of them that go on the draft
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 taxed boolean := (select coalesce(vat_regime,'not_subject')<>'not_subject' from public.workspaces where id=w);
 -- the building of the project where it stands in another country than the one this customer is invoiced from, as the issuer compares them
 abroad text := case when p.supply='property' and public.eu_country_code(p.place_country)<>public.eu_country_code(public.member_issuer_country(w,p.customer))
  then nullif(p.place_country,'') end;
 kept jsonb;
 wrong jsonb;
 days jsonb;
 draft_lines jsonb;
 line_ids jsonb;
 last_day date;
 sale jsonb;
 work record;
 bill public.purchase_documents;
 bills jsonb := '[]';
begin
 if op='bill' then
  sold:=array(select s.entry from public.project_entry_state(w,p.id) s where s.entry=any(chosen) and s.state='ready');
 else
  if asked is not null then kept:=public.command_request_begin(w,asked,'project_invoice',md5(p.id::text||case when data ? 'entries' then chosen::text else '' end)); end if;
  if kept is not null then
   sale:=public.project_draft_answer(w,(kept->>'draft_id')::uuid);
   if sale is null then perform public.refuse('DKG11', '{"field": "draft", "reason": "unknown"}'::jsonb, 'the draft is gone'); end if;
   return sale||case when buys then jsonb_build_object('bills',coalesce(kept->'bills','[]')) else '{}' end||'{"replayed": true}';
  end if;
  if cardinality(chosen)>100 then perform public.refuse('DKG11', '{"field": "entries", "reason": "too_many", "most": 100}'::jsonb, 'an invoice takes a hundred lines'); end if;
  if data ? 'entries' then
   -- who may not manage purchases learns of a supplier's work that it is one, not how far it is
   select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',c.id,'state',t.state,'draft',case when t.state in ('in_review','invoiced') then x.invoice end)) order by c.id)
    into wrong
    from unnest(chosen) c(id) left join public.project_entries x on x.workspace_id=w and x.project=p.id and x.id=c.id
     left join public.project_entry_state(w,p.id) s on s.entry=x.id
     cross join lateral (select case when s.state is null then 'unknown' when x.supplier is not null and not buys then 'supplier' else s.state end state) t
    where t.state<>'ready';
   if wrong is not null then perform public.refuse('DKG11', jsonb_build_object('field','entries','reason','not_ready','entries',wrong), 'not every entry is ready to invoice'); end if;
  else
   chosen:=array(select x.id from public.project_entries x join public.project_entry_state(w,p.id) s on s.entry=x.id
    where x.workspace_id=w and s.state='ready' and (x.supplier is null or buys) order by x.day,x.id limit 100);
  end if;
  if cardinality(chosen)=0 then perform public.refuse('DKG11', '{"field": "entries", "reason": "none_open"}'::jsonb, 'nothing open to invoice'); end if;
  sold:=chosen;
 end if;
 if cardinality(sold)>0 then
  -- the time first, then the sales, each as it was done; an item with a rate of its own keeps it, else the project's holds
  with entry as materialized (
   select x.*,gen_random_uuid() line,r.rate,coalesce(x.unit,i.inventory_unit,'piece') sold_in
    from public.project_entries x left join public.services i on i.workspace_id=w and i.id=x.item
     cross join lateral (select coalesce(i.vat_rate_id,public.item_rate_in_force(w,i.id,'vat_rate_id'),p.vat_rate_id) rate) r
    where x.workspace_id=w and x.id=any(sold)
  ), percent as (
   select r.id rate,public.vat_rate_percent_at(r.id,e.day) percent,min(e.day) first_day from entry e
    cross join lateral (select coalesce(e.rate,public.workspace_default_vat_rate_id(w)) id) r where taxed group by 1,2
  )
  select (select jsonb_agg(distinct first_day order by first_day) from percent where rate in (select rate from percent group by rate having count(percent)>1)),
    jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line_id',e.line,'description',p.title||' · '||e.label,
     'quantity',(case when e.kind='Time' then round(e.minutes/60.0,6) else coalesce(e.quantity,1) end)::text,
     'unit_price',round(e.sell,greatest(digits,scale(trim_scale(e.sell))))::text,'basis',case when e.sell_gross then 'gross' else 'net' end,'base_quantity','1',
     'supply',case when e.item is null then coalesce(p.supply,'general') else 'goods' end,
     'place_country',case when e.item is null then abroad end,'place_vat_reviewed',case when e.item is null and abroad is not null then coalesce(p.place_vat_reviewed,false) end,
     'sells',case when e.kind='Time' or e.id=public.project_milestone_line_id(e.milestone) then 'service' end,'item_id',e.item,'variant_id',e.variant,'vat_rate_id',e.rate,
     'unit',case when e.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
      when e.sold_in='piece' then '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb
      else jsonb_build_object('code',e.sold_in,'label',e.sold_in,'un_ece_code',
       coalesce((select u.un_ece_code from public.workspace_units u where u.workspace_id=w and u.code=e.sold_in),'')) end))
     order by e.kind desc,e.day,e.at_time nulls last,e.id),
    jsonb_object_agg(e.id,e.line),max(e.day)
   into days,draft_lines,line_ids,last_day from entry e;
  if days is not null then perform public.refuse('DKG11', jsonb_build_object('field','entries','reason','mixed_rates','days',days), 'the VAT rate changed between these days'); end if;
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,last_day,null,'','',draft_lines);
  update public.project_entries x set invoice=(sale->>'draft_id')::uuid,invoice_line=(line_ids->>x.id::text)::uuid where x.workspace_id=w and x.id=any(sold);
 end if;
 if buys and (op='bill' or coalesce((data->>'bills')::boolean,true)) then
  for work in select x.supplier,min(x.day) first_day,max(x.day) last_day,
    jsonb_agg(public.project_bill_line(p.title,x) order by x.kind desc,x.day,x.at_time nulls last,x.id) lines
    from public.project_entries x where x.workspace_id=w and x.id=any(chosen) and x.supplier is not null and x.bill is null group by x.supplier order by x.supplier loop
   -- the supplier's open draft with work of this project, while a bill has room; one in another currency is not ours to add to
   select d.* into bill from public.purchase_documents d where op='invoice' and d.workspace_id=w and d.supplier_id=work.supplier and d.kind='bill' and d.state='draft'
     and d.currency=(select currency_code from public.workspaces where id=w)
     and exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and x.bill=d.id)
     and (select count(*) from public.purchase_lines l where l.workspace_id=w and l.purchase_id=d.id)+jsonb_array_length(work.lines)<=200
    order by d.created_datetime desc,d.id limit 1 for update;
   -- saving a bill writes its head and all its lines anew, so what stands is sent again as it is
   kept:=public.save_purchase_draft_v1(w,gen_random_uuid(),bill.revision,case when bill.id is null then '{"kind": "bill"}' else to_jsonb(bill) end
    ||jsonb_build_object('purchase_id',bill.id,'supplier_id',work.supplier,
     'service_from',least(bill.service_from,work.first_day),'service_to',greatest(bill.service_to,work.last_day),
     'lines',coalesce((select jsonb_agg(to_jsonb(l)-case when l.supply is null then 'supply' else '' end order by l.line_no)
       from public.purchase_lines l where l.workspace_id=w and l.purchase_id=bill.id),'[]')||work.lines));
   update public.project_entries x set bill=(kept->>'purchase_id')::uuid where x.workspace_id=w and x.id=any(chosen) and x.supplier=work.supplier and x.bill is null;
   bills:=bills||jsonb_build_array(kept->'purchase_id');
  end loop;
 end if;
 if op='bill' then return '{}'; end if;
 if asked is not null then perform public.command_request_end(w,asked,jsonb_build_object('draft_id',sale->'draft_id','bills',bills)); end if;
 return public.project_draft_answer(w,(sale->>'draft_id')::uuid)||case when buys then jsonb_build_object('bills',bills) else '{}' end;
end $function$
