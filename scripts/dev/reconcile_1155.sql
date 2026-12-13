-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- ONE-OFF FOR THE DEV PROJECT ONLY (zwzbynivewivvjmripeb). Never run it anywhere else: every other database gets
-- these objects from supabase/migrations/1155_freelance_projects.sql itself.
--
-- 1155 was applied to dev before it was corrected in place. This brings dev to the corrected file:
--   * the six system columns on freelance_projects and project_entries (ensure_system_columns);
--   * their guards (ensure_table_guards: RLS, the read policy, mcp_delegated_deny), then the direct grants revoked again,
--     as the file does: project_work_v1 stays the one way in;
--   * project_work_v1 refusing with DK codes through public.refuse (DKN01, DK409, DKG11) and naming its
--     one-microsecond step with make_interval; same logic, same signature and grants (create or replace keeps the ACL);
--   * the two tables appended to public.export_tables, so the workspace export carries them.
begin;
select public.ensure_system_columns('freelance_projects');
select public.ensure_system_columns('project_entries');
select public.ensure_table_guards('public.freelance_projects', array['issueInvoices'], null);
select public.ensure_table_guards('public.project_entries', array['managePurchases'], null);
revoke all on public.freelance_projects,public.project_entries from public,anon,authenticated;

create or replace function public.project_work_v1(w uuid, op text, data jsonb)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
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
  insert into public.freelance_projects values(key_id,w,(data->>'customer')::uuid,data->>'title',data->>'category',
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric);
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
    'gross_cents',round(e.cost*100*qty)))));
 end if;
 update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
 return '{}';
end $$;

insert into public.export_tables (table_name, required_permission) values
('freelance_projects', null),
('project_entries', null);
commit;
