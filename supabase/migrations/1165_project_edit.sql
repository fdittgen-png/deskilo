-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (project_work_v1 gains the action 'update'; restated whole from its live definition, which carries 1155's body and
-- the patches of 1162 (the currency's minor digits) and 1163 (category_id), with 1164's search_path)
--
-- A project is changed on the form it was created with: its name, customer, category, dates, hours and budget.
--   * The caller is an active member with the right to issue invoices, never a delegated assistant (command_actor); the
--     invoicing feature is on, as for every action of the door.
--   * The same rules as the create: the customer is a billing subject of the business (standalone_invoice_subject), the
--     name and the text are within their lengths, the last day is not before the first (the table's checks), and the
--     category is by identity the business's own and active, else DKX04 (freelance_projects_category_rules).
--   * A project of another business is not found: DKG11 (project, unknown).
--   * A period that would leave entries outside it is refused: DKG11 (day, outside_project, and in `entries` how many
--     fall outside); nothing changes.
--   * A project whose kept text names no category and that is saved without a pick keeps its text (the category rules
--     link it when the text is a category's label).
--   * The other actions keep their meaning: an app that never sends 'update' sees no change.

-- restates 1155: 13 of 89 lines change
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

select public.set_deskilo_schema_version(1165);
