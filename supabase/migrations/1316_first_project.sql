-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A first project needs its title and its customer, nothing else.
--   * freelance_projects.category may be empty: a project without a category is a fact, not a missing entry. A text that
--     is given still has 1 to 60 characters, and a named category stays the business's own (1163).
--   * project_work_v1 files an empty category as none, when a project is made and when it is changed. An app that always
--     sends a category is answered as before, and reads a project without one as an empty text.
--   * project_entries.cost_net holds what a supplier asks before VAT; cost stays what it was, an amount with VAT. An entry
--     with a supplier has exactly one of them. An app that sends cost is answered as before.
--   * project_bill_line writes the one line of the supplier's bill. From a cost before VAT it states net, VAT and total,
--     at the rate the supplier's last submitted bill stated, else the business's own default rate on that day; with
--     neither, the VAT stays not stated. The bill is a draft the person checks against the paper. A cost with VAT makes
--     the line it made before.

alter table public.freelance_projects alter column category drop not null;

alter table public.project_entries
 add column cost_net numeric(12,2) check(cost_net>0),
 drop constraint project_entries_check2,
 add constraint project_entries_one_cost check(kind not in ('Purchase','Time','Sale')
  or num_nonnulls(cost,cost_net)=(case when supplier is null then 0 else 1 end)),
 add constraint project_entries_no_cost check(kind not in ('Partner','Event') or cost_net is null);
-- audience: all row readers (no app role reads the table itself; project_work_v1 gives a cost only to whoever manages
-- purchases)

create function public.project_bill_line(title text, e public.project_entries)
 returns jsonb language plpgsql stable set search_path to 'public'
as $function$
declare
 qty numeric := case when e.kind='Time' then round(e.minutes/60.0,6) else 1 end;
 minor numeric := power(10, public.currency_minor_digits((select x.currency_code from public.workspaces x where x.id=e.workspace_id)));
 line jsonb := jsonb_build_object('description',title||' · '||e.label,'quantity',qty,'unit',case when e.kind='Time' then 'hour' else 'piece' end);
 net bigint;
 gross bigint;
 rate numeric;
begin
 if e.cost_net is null then return line||jsonb_build_object('gross_cents',round(e.cost*minor*qty)); end if;
 net:=round(e.cost_net*minor*qty);
 rate:=coalesce(
  (select l.tax_rate_percent from public.purchase_lines l
    join public.purchase_documents d on d.workspace_id=l.workspace_id and d.id=l.purchase_id
   where d.workspace_id=e.workspace_id and d.supplier_id=e.supplier and d.kind='bill' and d.state in ('pending','approved')
    and l.tax_rate_percent is not null order by d.created_datetime desc,l.line_no limit 1),
  public.vat_rate_percent_at(public.workspace_default_vat_rate_id(e.workspace_id),e.day));
 if rate is null then return line||jsonb_build_object('gross_cents',net); end if;
 gross:=round(net*(100+rate)/100);
 return line||jsonb_build_object('gross_cents',gross,'net_cents',net,'tax_cents',gross-net,'tax_rate_percent',rate);
end $function$;
revoke execute on function public.project_bill_line(text, public.project_entries) from public, anon, authenticated;

-- restates 1168: 7 of 116 lines change
CREATE OR REPLACE FUNCTION public.project_work_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 e public.project_entries;
 sid uuid := (data->>'supplier')::uuid;
 key_id uuid := (data->>'id')::uuid;
 qty numeric;
 sale jsonb;
 buy jsonb;
 zone_name text;
 draft_lines jsonb;
 last_day date;
begin
 perform public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(a order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   'entries',(select coalesce(jsonb_agg(case when public.has_permission(w,'managePurchases') then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end order by day desc,at_time),'[]') from public.project_entries b where workspace_id=w and (b.supplier is null or public.has_permission(w,'managePurchases'))));
 elsif op='create' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid);
  return '{}';
 elsif op='update' then
  perform public.command_actor(w,'issueInvoices','standaloneInvoicing');
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  update public.freelance_projects set customer=(data->>'customer')::uuid,title=data->>'title',category=nullif(btrim(data->>'category'),''),
   category_id=nullif(data->>'category_id','')::uuid,starts=(data->>'starts')::date,ends=(data->>'ends')::date,
   hours=(data->>'hours')::numeric,budget=(data->>'budget')::numeric
   where workspace_id=w and id=key_id returning * into p;
  if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
  perform public.refuse('DKG11', jsonb_build_object('field','day','reason','outside_project','entries',o.n),
   'entries lie outside the project dates')
   from (select count(*) n from public.project_entries x where x.workspace_id=w and x.project=p.id
    and (x.day<p.starts or x.day>p.ends)) o where o.n>0;
  return '{}';
 end if;
 select * into strict p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 if op='invoice' then
  -- every open time and sale of the project the person may bill: the time first, then the sales, each as it was done
  select coalesce(jsonb_agg(jsonb_build_object('description',p.title||' · '||x.label,
     'quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else 1 end)::text,'unit_price',x.sell::text,
     'basis','net','base_quantity','1','supply','general',
     'unit',case when x.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
      else '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb end)
    order by x.kind desc,x.day,x.at_time nulls last,x.id),'[]'::jsonb),max(x.day)
   into draft_lines,last_day
   from public.project_entries x where x.workspace_id=w and x.project=p.id and x.kind in ('Time','Sale')
    and x.invoice is null and x.bill is null and (x.supplier is null or public.has_permission(w,'managePurchases'));
  if jsonb_array_length(draft_lines)=0 then perform public.refuse('DKG11', '{"field": "entries", "reason": "none_open"}'::jsonb, 'nothing open to invoice'); end if;
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,last_day,null,'','',draft_lines);
  for e in select * from public.project_entries x where x.workspace_id=w and x.project=p.id and x.kind in ('Time','Sale')
    and x.invoice is null and x.bill is null and (x.supplier is null or public.has_permission(w,'managePurchases')) loop
   buy:=null;
   if e.supplier is not null then
    buy:=public.save_purchase_draft_v1(w,gen_random_uuid(),null,jsonb_build_object('kind','bill','supplier_id',e.supplier,
     'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(public.project_bill_line(p.title,e))));
   end if;
   update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
  end loop;
  select jsonb_build_object('issued',issued_invoice_id,'draft_id',id,'revision',revision,'lines',lines,'day',service_date,'due',due_on,
    'reference',buyer_reference,'order',purchase_order,'customer',subject_member_id)
   into strict sale from public.standalone_invoice_drafts where workspace_id=w and id=(sale->>'draft_id')::uuid;
  return sale;
 end if;
 if op in ('add','convert') then
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time';
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if sid is not null and not public.has_permission(w,'managePurchases') then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,day,at_time,minutes,sell,cost,cost_net)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric) returning * into e;
  select timezone into strict zone_name from public.workspaces where id=w;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  return '{}';
 end if;
 select * into strict e from public.project_entries where workspace_id=w and project=p.id and id=key_id for update;
 if e.supplier is not null and not public.has_permission(w,'managePurchases') then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op='remove' and e.invoice is null and e.bill is null then
  delete from public.project_entries where id=e.id;
  return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  select jsonb_build_object('issued',issued_invoice_id,'draft_id',id,'revision',revision,'lines',lines,'day',service_date,'due',due_on,
    'reference',buyer_reference,'order',purchase_order,'customer',subject_member_id)
   into strict sale from public.standalone_invoice_drafts where workspace_id=w and id=e.invoice;
  return sale;
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 if e.invoice is not null or e.bill is not null then return '{}'; end if;
 qty:=case when e.kind='Time' then round(e.minutes/60.0,6) else 1 end;
 if e.kind<>'Purchase' then
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,e.day,null,'','',jsonb_build_array(jsonb_build_object(
   'description',p.title||' · '||e.label,'quantity',qty::text,'unit_price',e.sell::text,'basis','net','base_quantity','1','supply','general',
   'unit',case when e.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
    else '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb end)));
 end if;
 if e.supplier is not null then
  buy:=public.save_purchase_draft_v1(w,gen_random_uuid(),null,jsonb_build_object('kind','bill','supplier_id',e.supplier,
   'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(public.project_bill_line(p.title,e))));
 end if;
 update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
 return '{}';
end $function$;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;

select public.set_deskilo_schema_version(1316);
