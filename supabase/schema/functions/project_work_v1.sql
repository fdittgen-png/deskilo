-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_work_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 n public.freelance_projects;
 seen int := (data->>'expected_revision')::int;
 buys boolean := public.has_permission(w,'managePurchases'); -- asked once, also for a book of thousands of entries
 e public.project_entries;
 me public.members;
 sid uuid := (data->>'supplier')::uuid;
 wid uuid := (data->>'worker')::uuid;
 employed boolean := exists(select from public.members m where m.workspace_id=w and m.id=wid and m.status='active' and not m.is_kiosk);
 key_id uuid := (data->>'id')::uuid;
 qty numeric;
 sale jsonb;
 buy jsonb;
 zone_name text;
 draft_lines jsonb;
 last_day date;
 digits int;
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'invoice' then (data->>'request_id')::uuid
  when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
 kept jsonb;
begin
 me:=public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','draft','overview') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','update') and data ? 'cost_budget' and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(case when buys then to_jsonb(a)
      else to_jsonb(a)-'cost_budget' end order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   'entries',(select coalesce(jsonb_agg(case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end order by day desc,at_time),'[]') from public.project_entries b where workspace_id=w and (b.supplier is null or buys)));
 elsif op='overview' then
  return public.project_overview(w,(data->>'project')::uuid);
 elsif op='create' then
  if public.command_request_begin(w,asked,'project_create',content) is not null then return '{"replayed": true}'; end if;
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id,lead,supply,vat_rate_id,cost_budget) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid,
   (data->>'lead')::uuid,data->>'supply',(data->>'vat_rate_id')::uuid,(data->>'cost_budget')::numeric)
   on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another project'); end if;
  return public.command_request_end(w,asked,'{}');
 elsif op='update' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  select * into p from public.freelance_projects where workspace_id=w and id=key_id for update;
  if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
  -- the project as this save leaves it: what every app sends, and of the newer facts only those that were sent
  n:=p;
  n.customer:=(data->>'customer')::uuid; n.title:=data->>'title'; n.category:=nullif(btrim(data->>'category'),'');
  n.category_id:=nullif(data->>'category_id','')::uuid; n.starts:=(data->>'starts')::date; n.ends:=(data->>'ends')::date;
  n.hours:=(data->>'hours')::numeric; n.budget:=(data->>'budget')::numeric;
  if data ? 'lead' then n.lead:=(data->>'lead')::uuid; end if;
  if data ? 'supply' then n.supply:=data->>'supply'; end if;
  if data ? 'vat_rate_id' then n.vat_rate_id:=(data->>'vat_rate_id')::uuid; end if;
  if data ? 'cost_budget' then n.cost_budget:=(data->>'cost_budget')::numeric; end if;
  if seen<>p.revision then
   -- a category is kept under its name in the list: one that was typed stands there with its id, one that was picked with its label
   if n.category_id=p.category_id or (n.category_id is null and lower(n.category)=lower(btrim(p.category))) then
    n.category_id:=p.category_id; n.category:=p.category;
   end if;
   if p.revision=seen+1 and n is not distinct from p then return jsonb_build_object('replayed',true,'revision',p.revision); end if;
   raise exception 'the project changed' using errcode = 'DK409', detail = '{"reason": "project_changed"}';
  end if;
  update public.freelance_projects set customer=n.customer,title=n.title,category=n.category,category_id=n.category_id,starts=n.starts,ends=n.ends,
   hours=n.hours,budget=n.budget,lead=n.lead,supply=n.supply,vat_rate_id=n.vat_rate_id,cost_budget=n.cost_budget,revision=revision+1
   where id=p.id returning * into p;
  perform public.refuse('DKG11', jsonb_build_object('field','day','reason','outside_project','entries',o.n),
   'entries lie outside the project dates')
   from (select count(*) n from public.project_entries x where x.workspace_id=w and x.project=p.id
    and (x.day<p.starts or x.day>p.ends)) o where o.n>0;
  return case when seen is null then '{}' else jsonb_build_object('revision',p.revision) end;
 end if;
 select * into strict p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 if op='invoice' then
  if asked is not null then kept:=public.command_request_begin(w,asked,'project_invoice',md5(p.id::text)); end if;
  if kept is not null then
   sale:=public.project_draft_answer(w,(kept->>'draft_id')::uuid);
   if sale is null then perform public.refuse('DKG11', '{"field": "draft", "reason": "unknown"}'::jsonb, 'the draft is gone'); end if;
   return sale||'{"replayed": true}';
  end if;
  digits:=public.currency_minor_digits((select currency_code from public.workspaces where id=w));
  -- every open time and sale of the project the person may bill: the time first, then the sales, each as it was done
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('description',p.title||' · '||x.label,
     'quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else 1 end)::text,'unit_price',round(x.sell,greatest(digits,scale(trim_scale(x.sell))))::text,
     'basis','net','base_quantity','1','supply',coalesce(p.supply,'general'),'vat_rate_id',p.vat_rate_id,
     'unit',case when x.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
      else '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb end))
    order by x.kind desc,x.day,x.at_time nulls last,x.id),'[]'::jsonb),max(x.day)
   into draft_lines,last_day
   from public.project_entries x where x.workspace_id=w and x.project=p.id and x.kind in ('Time','Sale')
    and x.invoice is null and x.bill is null and (x.supplier is null or buys);
  if jsonb_array_length(draft_lines)=0 then perform public.refuse('DKG11', '{"field": "entries", "reason": "none_open"}'::jsonb, 'nothing open to invoice'); end if;
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,last_day,null,'','',draft_lines);
  for e in select * from public.project_entries x where x.workspace_id=w and x.project=p.id and x.kind in ('Time','Sale')
    and x.invoice is null and x.bill is null and (x.supplier is null or buys) loop
   buy:=null;
   if e.supplier is not null then
    buy:=public.save_purchase_draft_v1(w,gen_random_uuid(),null,jsonb_build_object('kind','bill','supplier_id',e.supplier,
     'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(public.project_bill_line(p.title,e))));
   end if;
   update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
  end loop;
  if asked is not null then perform public.command_request_end(w,asked,jsonb_build_object('draft_id',sale->'draft_id')); end if;
  return public.project_draft_answer(w,(sale->>'draft_id')::uuid);
 end if;
 if op in ('add','convert') then
  if sid is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if public.command_request_begin(w,asked,'project_'||op,content) is not null then return '{"replayed": true}'; end if;
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time' returning * into e;
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric)
   on conflict do nothing returning * into e;
  if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  select timezone into strict zone_name from public.workspaces where id=w;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  return public.command_request_end(w,asked,'{}');
 end if;
 if op='remove' and not exists(select from public.project_entries where workspace_id=w and project=p.id and id=key_id) then
  return '{"replayed": true}'; -- somebody already took it out
 end if;
 select * into strict e from public.project_entries where workspace_id=w and project=p.id and id=key_id for update;
 if e.supplier is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('assign','done','reopen') then
  if e.kind<>'Event' then perform public.refuse('DKG11', '{"field": "id", "reason": "not_an_event"}'::jsonb, 'not an event'); end if;
  if op='assign' then
   if not data ? 'worker' then perform public.refuse('DKG11', '{"field": "worker", "reason": "missing"}'::jsonb, 'a worker, or nobody, is required'); end if;
   -- first what stands already: a request sent again finds its own answer, also after the event was done or the member left
   if wid is not distinct from e.worker then return '{"replayed": true}'; end if;
   if e.done_on is not null then perform public.refuse('DKG11', '{"field": "id", "reason": "done"}'::jsonb, 'the event is done'); end if;
   if data ? 'expected_worker' and (data->>'expected_worker')::uuid is distinct from e.worker then
    raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}';
   end if;
   if wid is not null and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
   update public.project_entries set worker=wid where id=e.id;
   return '{}';
  end if;
  last_day:=case when op='done' then coalesce((data->>'day')::date,public.workspace_today(w)) end;
  if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if (e.done_on is null)=(last_day is null) then return '{"replayed": true}'; end if; -- the first day stays
  update public.project_entries set done_on=last_day where id=e.id;
  return '{}';
 end if;
 if op='remove' and e.invoice is null and e.bill is null then
  delete from public.project_entries where id=e.id;
  return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 if e.invoice is not null or e.bill is not null then return '{}'; end if;
 qty:=case when e.kind='Time' then round(e.minutes/60.0,6) else 1 end;
 if e.kind<>'Purchase' then
  digits:=public.currency_minor_digits((select currency_code from public.workspaces where id=w));
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,e.day,null,'','',jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
   'description',p.title||' · '||e.label,'quantity',qty::text,'unit_price',round(e.sell,greatest(digits,scale(trim_scale(e.sell))))::text,'basis','net','base_quantity','1',
   'supply',coalesce(p.supply,'general'),'vat_rate_id',p.vat_rate_id,
   'unit',case when e.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
    else '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb end))));
 end if;
 if e.supplier is not null then
  buy:=public.save_purchase_draft_v1(w,gen_random_uuid(),null,jsonb_build_object('kind','bill','supplier_id',e.supplier,
   'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(public.project_bill_line(p.title,e))));
 end if;
 update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
 return '{}';
end $function$
