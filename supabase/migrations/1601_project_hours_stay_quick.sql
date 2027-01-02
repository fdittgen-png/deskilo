-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no answer changes its shape or an amount; the hours and the overview of a project come sooner)
--
-- What the hours and sales with the VAT in their price come to before VAT was asked of document_charge_base once for each project and day.
-- Each time it read the customer, their address, the legal facts and the rules between the two countries again, so a project with an hour on
-- each working day of a year came near the time limit of the server. Now one question answers for all days: a customer is read once, a rule once
-- for each day and the percentage of a rate once for each day. Every line keeps the rate and the rules of its own day.
--
-- The amounts are the ones document_charge_base says, which quotes, orders and invoices go on asking and which stays as it is: the test of this
-- migration compares both line by line.

-- restates 1562
create or replace function public.project_sales_net(w uuid, entries public.project_entries[])
returns table(entry uuid, net bigint)
language sql stable set search_path to 'public' as $function$
 -- what each of these entries whose price has the VAT in it comes to before VAT, in the smallest unit of the money, as document_charge_base says it
 -- of a line of the customer on the day of the entry: who changes a rule there changes it here
 with business as materialized (
  select b.*,coalesce(b.vat_regime,'not_subject') regime,public.workspace_today(w) today,
    (select r.id from public.vat_rates r where r.workspace_id=w and r.is_default and r.active order by r.valid_from desc limit 1) usual_rate
   from public.workspaces b where b.id=w
 ), project as materialized (
  select p.id,p.customer,coalesce(p.supply,'general') supply,p.vat_rate_id,p.place_country
   from public.freelance_projects p where p.workspace_id=w and p.id in (select x.project from unnest(entries) x where x.workspace_id=w and x.sell_gross)
 ), customer as materialized (
  select c.id,public.standalone_invoice_buyer(w,c.id) buyer,public.member_issuer_country(w,c.id) seller_country,
    coalesce(public.invoice_legal_snapshot(w,c.id,'{}'::jsonb)->>'buyer_capacity','unknown') capacity
   from (select distinct p.customer id from project p) c
 ), item as materialized (
  select i.id,coalesce(i.vat_rate_id,public.item_rate_in_force(w,i.id,'vat_rate_id')) rate
   from public.services i where i.workspace_id=w and i.id in (select x.item from unnest(entries) x where x.workspace_id=w and x.sell_gross)
 ), line as materialized (
  select x.id,p.customer,least(x.day,b.today) as day,case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end quantity,x.sell,
    -- goods are asked for as a general supply, as the issuer asks for them
    case when x.item is null then p.supply else 'general' end supply,
    -- a building abroad has no VAT of this seller in its price
    case when x.item is null and p.supply='property' and b.regime='vat_registered'
      and public.eu_country_code(p.place_country)<>public.eu_country_code(c.seller_country) and p.place_country<>'' then 'net' else 'gross' end basis,
    case when b.regime<>'not_subject' then coalesce(i.rate,p.vat_rate_id,b.usual_rate) end rate
   from unnest(entries) x cross join business b join project p on p.id=x.project join customer c on c.id=p.customer left join item i on i.id=x.item
   where x.workspace_id=w and x.sell_gross
 ), rule as materialized (
  -- a category that the customer or the place gives leaves no percentage
  select l.customer,l.day,l.supply,public.supply_vat_category_for(w,l.day,coalesce(c.buyer->>'vat_treatment','auto'),l.supply,b.regime,c.seller_country,
    coalesce(nullif(c.buyer->>'country',''),b.country_code),c.capacity,coalesce((b.invoice_legal->>'reverse_charge')::boolean,true)) category
   from (select distinct customer,day,supply from line) l join customer c on c.id=l.customer cross join business b
 ), rate as materialized (
  select l.rate id,l.day,public.vat_rate_percent_at(l.rate,l.day) percent
   from (select distinct rate,day from line) l join public.vat_rates v on v.workspace_id=w and v.id=l.rate
 )
 select l.id,coalesce((public.standalone_invoice_line_v1(jsonb_build_object('quantity',l.quantity::text,'unit_price',l.sell::text,'basis',l.basis,'line_id',l.id,
    'sells','service','description','-','supply','general','unit',jsonb_build_object('code','-','label','-')),1,b.currency_code,
    case when k.category<>'' then 0 else coalesce(r.percent,0) end,'',l.day)#>>'{line,commercial,amounts,net_minor}')::bigint,0)
  from line l cross join business b join rule k on k.customer=l.customer and k.day=l.day and k.supply=l.supply left join rate r on r.id=l.rate and r.day=l.day
$function$;
revoke execute on function public.project_sales_net(uuid, public.project_entries[]) from public, anon, authenticated;

select public.set_deskilo_schema_version(1601);
