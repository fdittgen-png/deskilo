-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_sales_net(w uuid, entries project_entries[])
 RETURNS TABLE(entry uuid, net bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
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
$function$
