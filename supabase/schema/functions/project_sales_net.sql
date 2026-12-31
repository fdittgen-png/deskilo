-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_sales_net(w uuid, entries project_entries[])
 RETURNS TABLE(entry uuid, net bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
 -- what each of these entries whose price has the VAT in it comes to before VAT, in the smallest unit of the money: document_charge_base says it
 -- of a line as the issuer of invoices does. Once for each project and day, because a rate is one of a day and the customer is the project's
 with line as (
  select x.id,x.project,x.day,row_number() over (order by x.id)::int line_no,
    jsonb_build_object('quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end)::text,'unit_price',x.sell::text,
     -- a building abroad has no VAT of this seller in its price
     'basis',case when x.item is null and p.supply='property' and b.vat_regime='vat_registered'
       and public.eu_country_code(p.place_country)<>public.eu_country_code(public.member_issuer_country(w,p.customer)) and p.place_country<>'' then 'net' else 'gross' end,
     'line_id',x.id,'sells','service','supply',case when x.item is null then coalesce(p.supply,'general') else 'goods' end,'item_id',x.item,
     'vat_rate_id',coalesce(i.vat_rate_id,public.item_rate_in_force(w,i.id,'vat_rate_id'),p.vat_rate_id)) said
   from unnest(entries) x join public.workspaces b on b.id=w join public.freelance_projects p on p.workspace_id=w and p.id=x.project
    left join public.services i on i.workspace_id=w and i.id=x.item
   where x.workspace_id=w and x.sell_gross
 ), day as (
  select l.project,l.day,jsonb_agg(l.said||jsonb_build_object('line_no',l.line_no)) lines from line l group by 1,2
 )
 select l.id,c.net from day d join public.freelance_projects p on p.id=d.project join public.workspaces b on b.id=w
  cross join lateral public.document_charge_base(w,p.customer,d.lines,b.currency_code,d.day) c join line l on l.line_no=c.line_no
$function$
