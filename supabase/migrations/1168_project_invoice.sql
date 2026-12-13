-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (project_work_v1 gains the action 'invoice'; restated whole from 1165)
--
-- A project is invoiced in one draft: its recorded time and its sales become the lines of one standalone invoice
-- draft, the one the invoice editor opens, as a single entry's draft always was.
--   * The caller and the feature are those of every action of the door; a project of another business is not found.
--   * The lines are every open time and sale of the project (no document made from it yet): a time is its hours
--     (minutes / 60, six places) at its hourly net, a sale one piece at its net, each named after the project and the
--     entry; the time first, then the sales, each in the order it was done. The draft's service day is the last one.
--   * An entry with a supplier is billed only by who manages the purchases, and makes its supplier bill as before.
--   * Each entry billed names the draft, so it is never invoiced twice; nothing open is refused: DKG11 (entries,
--     none_open), and nothing changes.
--   * The answer is the draft, in the shape of the action 'draft'.
--   * The other actions keep their meaning: an app that never sends 'invoice' sees no change.

-- restates 1165: 32 of 121 lines change
create or replace function public.project_work_v1(w uuid, op text, data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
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
      else to_jsonb(b)-'bill'-'cost'-'supplier' end order by day desc,at_time),'[]') from public.project_entries b where workspace_id=w and (b.supplier is null or public.has_permission(w,'managePurchases'))));
 elsif op='create' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id) values(key_id,w,(data->>'customer')::uuid,data->>'title',data->>'category',
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid);
  return '{}';
 elsif op='update' then
  perform public.command_actor(w,'issueInvoices','standaloneInvoicing');
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  update public.freelance_projects set customer=(data->>'customer')::uuid,title=data->>'title',category=data->>'category',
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
    qty:=case when e.kind='Time' then round(e.minutes/60.0,6) else 1 end;
    buy:=public.save_purchase_draft_v1(w,gen_random_uuid(),null,jsonb_build_object('kind','bill','supplier_id',e.supplier,
     'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(jsonb_build_object('description',p.title||' · '||e.label,
      'quantity',qty,'unit',case when e.kind='Time' then 'hour' else 'piece' end,
      'gross_cents',round(e.cost*power(10, public.currency_minor_digits((select y.currency_code from public.workspaces y where y.id = w)))*qty)))));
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
   if not found then perform public.refuse('DK409', '{"reason": "event_changed"}'::jsonb, 'the event changed'); end if;
  end if;
  if sid is not null and not public.has_permission(w,'managePurchases') then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,day,at_time,minutes,sell,cost)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric) returning * into e;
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
   'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(jsonb_build_object('description',p.title||' · '||e.label,
    'quantity',qty,'unit',case when e.kind='Time' then 'hour' else 'piece' end,
    'gross_cents',round(e.cost*power(10, public.currency_minor_digits((select x.currency_code from public.workspaces x where x.id = w)))*qty)))));
 end if;
 update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
 return '{}';
end $fn$;

revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;
grant execute on function public.project_work_v1(uuid, text, jsonb) to authenticated;

select public.set_deskilo_schema_version(1168);
