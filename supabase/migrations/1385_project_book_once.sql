-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (four amount columns hold four decimals instead of two; no stored value changes and nothing is removed)
-- audience: all row readers (no app role reads the two tables itself; project_work_v1 answers the amounts)
--
-- A project, an entry or a draft asked for twice is there once, and an amount follows the currency of the business.
--
--   * An app that lost the answer sends the same request again. 'create', 'add' and 'convert' then answer
--     {"replayed": true} and change nothing; before, the second request failed on the key of the row. The same id with other
--     content is refused with DKG30, and so is an id that a row made before this file already has.
--   * 'invoice' takes a request_id. The same request again answers the draft it made, as that draft stands now. An app that
--     sends none is answered as before.
--   * 'remove' of an entry that is no longer there answers {"replayed": true}.
--   * An assistant that works for a person is refused every operation that writes; before, only 'update' asked.
--   * A business in yen cannot store half a yen, one in Tunisian dinar can store its three decimals: more decimals than the
--     currency has are refused by the name of the field. The price a draft carries keeps the look it had.
--   * A title, a label, a period, an amount or a kind that cannot be filed is refused by its name (DKG11 with field and
--     reason) instead of by the name of a constraint. The constraints stay.
--
-- An app of the last release sends what it sent, reads 80.0000 as 80, and meets the new answers only where it met an error.

alter table public.freelance_projects alter column budget type numeric(16,4);
alter table public.project_entries
 alter column sell type numeric(14,4),
 alter column cost type numeric(14,4),
 alter column cost_net type numeric(14,4);

alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book', 'service_charge', 'move_reservation', 'withdraw_event', 'stuck_decisions',
                       'absence_request', 'absence_withdraw', 'absence_report', 'absence_extend', 'absence_return',
                       'take_on_stage', 'project_create', 'project_add', 'project_convert', 'project_invoice'));

create function public.project_fields_check(w uuid, op text, data jsonb)
 returns void language plpgsql stable set search_path to 'public'
as $function$
declare
 entry boolean := op in ('add','convert');
 name text := case when entry then 'label' else 'title' end;
 first_day text := case when entry then 'day' else 'starts' end;
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 field text;
 amount numeric;
 wrong jsonb;
begin
 wrong:=case
  when coalesce(trim(data->>name),'')='' then jsonb_build_object('field',name,'reason','missing')
  when length(trim(data->>name))>(case when entry then 180 else 90 end) then jsonb_build_object('field',name,'reason','too_long')
  when entry and (data->>'kind' in ('Time','Sale','Purchase','Event','Partner')) is not true then '{"field": "kind", "reason": "unknown"}'
  when data->>first_day is null then jsonb_build_object('field',first_day,'reason','missing')
  when entry and data->>'minutes' is null then '{"field": "minutes", "reason": "missing"}'
  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null then '{"field": "sell", "reason": "missing"}'
  when entry and data->>'kind' in ('Partner','Purchase') and data->>'supplier' is null then '{"field": "supplier", "reason": "missing"}'
  when entry and data->>'kind'='Event' and data->>'at_time' is null then '{"field": "at_time", "reason": "missing"}'
  -- a category picked from the list replaces the text beside it, so only a typed one is measured
  when not entry and nullif(data->>'category_id','') is null and length(trim(data->>'category'))>60 then '{"field": "category", "reason": "too_long"}'
  when not entry and (data->>'ends')::date<(data->>'starts')::date then '{"field": "ends", "reason": "before_start"}' end;
 foreach field in array case when entry then array['sell','cost','cost_net','minutes'] else array['hours','budget'] end loop
  exit when wrong is not null;
  amount:=(data->>field)::numeric;
  if field='hours' then amount:=round(amount,2); end if; -- as the column keeps them
  if amount<=0 or amount='NaN' then wrong:=jsonb_build_object('field',field,'reason','not_positive');
  elsif amount>(case field when 'minutes' then 525600 when 'hours' then 99999999 when 'budget' then 999999999999 else 9999999999 end) then
   wrong:=jsonb_build_object('field',field,'reason','too_large');
  elsif field not in ('hours','minutes') and scale(trim_scale(amount))>digits then
   wrong:=jsonb_build_object('field',field,'reason','precision','digits',digits);
  end if;
 end loop;
 if wrong is not null then perform public.refuse('DKG11', wrong, (wrong->>'field')||' '||(wrong->>'reason')); end if;
end $function$;
comment on function public.project_fields_check(uuid, text, jsonb) is
 'Refuses what a person typed into a project or an entry and what cannot be filed, by field and reason; an amount may have the decimals of the business''s currency.';
revoke execute on function public.project_fields_check(uuid, text, jsonb) from public, anon, authenticated;

create function public.project_draft_answer(w uuid, draft uuid)
 returns jsonb language sql stable set search_path to 'public'
as $function$
 select jsonb_build_object('issued',issued_invoice_id,'draft_id',id,'revision',revision,'lines',lines,'day',service_date,'due',due_on,
   'reference',buyer_reference,'order',purchase_order,'customer',subject_member_id)
  from public.standalone_invoice_drafts where workspace_id=w and id=draft
$function$;
comment on function public.project_draft_answer(uuid, uuid) is
 'The sales draft of a project as it stands now, in the words the invoice editor reads; nothing when it is gone.';
revoke execute on function public.project_draft_answer(uuid, uuid) from public, anon, authenticated;

-- restates 1318: 42 of 142 lines change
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
 digits int;
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'invoice' then (data->>'request_id')::uuid
  when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
 kept jsonb;
begin
 perform public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','draft') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(a order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   'entries',(select coalesce(jsonb_agg(case when public.has_permission(w,'managePurchases') then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end order by day desc,at_time),'[]') from public.project_entries b where workspace_id=w and (b.supplier is null or public.has_permission(w,'managePurchases'))));
 elsif op='create' then
  if public.command_request_begin(w,asked,'project_create',content) is not null then return '{"replayed": true}'; end if;
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid)
   on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another project'); end if;
  return public.command_request_end(w,asked,'{}');
 elsif op='update' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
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
  if asked is not null then kept:=public.command_request_begin(w,asked,'project_invoice',md5(p.id::text)); end if;
  if kept is not null then
   sale:=public.project_draft_answer(w,(kept->>'draft_id')::uuid);
   if sale is null then perform public.refuse('DKG11', '{"field": "draft", "reason": "unknown"}'::jsonb, 'the draft is gone'); end if;
   return sale||'{"replayed": true}';
  end if;
  digits:=public.currency_minor_digits((select currency_code from public.workspaces where id=w));
  -- every open time and sale of the project the person may bill: the time first, then the sales, each as it was done
  select coalesce(jsonb_agg(jsonb_build_object('description',p.title||' · '||x.label,
     'quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else 1 end)::text,'unit_price',round(x.sell,greatest(digits,scale(trim_scale(x.sell))))::text,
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
  if asked is not null then perform public.command_request_end(w,asked,jsonb_build_object('draft_id',sale->'draft_id')); end if;
  return public.project_draft_answer(w,(sale->>'draft_id')::uuid);
 end if;
 if op in ('add','convert') then
  if sid is not null and not public.has_permission(w,'managePurchases') then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if public.command_request_begin(w,asked,'project_'||op,content) is not null then return '{"replayed": true}'; end if;
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time';
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,day,at_time,minutes,sell,cost,cost_net)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,(data->>'day')::date,(data->>'at_time')::timestamptz,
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
 if e.supplier is not null and not public.has_permission(w,'managePurchases') then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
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
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,e.day,null,'','',jsonb_build_array(jsonb_build_object(
   'description',p.title||' · '||e.label,'quantity',qty::text,'unit_price',round(e.sell,greatest(digits,scale(trim_scale(e.sell))))::text,'basis','net','base_quantity','1','supply','general',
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
comment on function public.project_work_v1(uuid, text, jsonb) is
 'The one door of the project book: reads it, and files, changes, bills and removes projects and entries. A request sent again after a lost answer is answered as replayed and changes nothing.';

select public.set_deskilo_schema_version(1385);
