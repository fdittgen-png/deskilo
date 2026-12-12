-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- One optimistic version per small project. Only the server attaches document IDs.
create table public.work_projects (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  id uuid not null,
  revision integer not null default 1,
  data jsonb not null,
  documents jsonb not null default '{}',
  primary key (workspace_id,id)
);
alter table public.work_projects enable row level security;
revoke all on public.work_projects from public, anon, authenticated;
grant select on public.work_projects to authenticated;
create policy project_reader on public.work_projects for select to authenticated using (
 public.has_permission(workspace_id,'manageBilling') and public.has_permission(workspace_id,'issueInvoices')
);

create function public.work_project_change_v1(p_workspace_id uuid,p_id uuid,p_revision integer,
 p_action text,p_data jsonb,p_entry uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
 p public.work_projects;
 e jsonb;
 d jsonb;
 k text;
 cust uuid;
 s uuid;
 bill jsonb;
 sale jsonb;
begin
 perform public.mcp_require_native();
 if not public.has_permission(p_workspace_id,'manageBilling') or not public.has_permission(p_workspace_id,'issueInvoices')
 then raise exception 'project access denied' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
 select * into p from public.work_projects where workspace_id=p_workspace_id and id=p_id for update;
 if p_action='save' then
   if coalesce(p.revision,0) is distinct from p_revision then raise exception 'project changed' using errcode='40001'; end if;
   cust := (p_data->>'customer')::uuid;
   perform public.standalone_invoice_subject(p_workspace_id,cust);
   if cust is null or nullif(trim(p_data->>'name'),'') is null or jsonb_typeof(p_data->'entries') is distinct from 'array'
     or length(p_data::text)>2000000 then raise exception 'invalid project'; end if;
   if jsonb_array_length(p_data->'entries')<>(select count(distinct (x->>'id')::uuid) from jsonb_array_elements(p_data->'entries') x)
   then raise exception 'duplicate entry'; end if;
   for e in select value from jsonb_array_elements(p_data->'entries') loop
     s := (e->>'supplier')::uuid;
     if s is not null and not exists(select 1 from public.suppliers where workspace_id=p_workspace_id and id=s and status='active')
       and not coalesce(p.data->'entries' @> jsonb_build_array(e),false) then raise exception 'invalid supplier'; end if;
     if nullif(trim(e->>'name'),'') is null or (e->>'minutes')::int not between 1 and 1440
       or (e->>'cost')::bigint < 0 or (e->>'price')::bigint < 0 then raise exception 'invalid activity'; end if;
   end loop;
   for k in select jsonb_object_keys(p.documents) loop
     select value into e from jsonb_array_elements(p.data->'entries') where value->>'id'=k;
     if not (p_data->'entries' @> jsonb_build_array(e)) or p_data->>'customer' is distinct from p.data->>'customer'
     then raise exception 'a billed entry is frozen'; end if;
   end loop;
   if p.id is null then
     insert into public.work_projects(workspace_id,id,data) values(p_workspace_id,p_id,p_data) returning * into p;
   else
     update public.work_projects set data=p_data, revision=revision+1 where workspace_id=p_workspace_id and id=p_id returning * into p;
   end if;
 else
   if p.id is null or p_entry is null then raise exception 'unknown project'; end if;
   select value into e from jsonb_array_elements(p.data->'entries') where value->>'id'=p_entry::text;
   d:=p.documents->p_entry::text;
   if e is null then raise exception 'unknown activity'; end if;
   if (p_action='prepare' and d is not null) or (p_action='issue' and d ? 'invoice') then return to_jsonb(p); end if;
   if p.revision is distinct from p_revision then raise exception 'project changed' using errcode='40001'; end if;
   if p_action='prepare' then
     d:='{}';
     if (e->>'price')::bigint>0 then
       sale:=public.save_standalone_invoice_draft_v1(p_workspace_id,null,null,(p.data->>'customer')::uuid,
         (e->>'day')::date,(e->>'due')::date,left(p.data->>'name',120),'',jsonb_build_array(e->'line'));
       d:=jsonb_build_object('draft',sale->>'draft_id','version',sale->'revision');
     end if;
     if (e->>'cost')::bigint>0 then
       if e->>'supplier' is null then raise exception 'missing supplier'; end if;
       bill:=public.save_purchase_draft_v1(p_workspace_id,p_entry,0,jsonb_build_object(
        'kind','bill','supplier_id',e->>'supplier','service_from',e->>'day','service_to',e->>'day',
        'lines',jsonb_build_array(jsonb_build_object('description',left((p.data->>'name')||' / '||(e->>'name'),200),
        'gross_cents',(e->>'cost')::bigint))));
       d:=d||jsonb_build_object('purchase',bill->>'purchase_id');
     end if;
     if d='{}' then raise exception 'nothing to prepare'; end if;
   elsif p_action='issue' and d ? 'draft' then
     sale:=public.issue_standalone_invoice_v1(p_workspace_id,(d->>'draft')::uuid,(d->>'version')::int,p_entry);
     d:=d||jsonb_build_object('invoice',sale->>'invoice_id');
   else raise exception 'unknown action'; end if;
   update public.work_projects set documents=jsonb_set(documents,array[p_entry::text],d),revision=revision+1
    where workspace_id=p_workspace_id and id=p_id returning * into p;
 end if;
 return to_jsonb(p);
end $$;
revoke all on function public.work_project_change_v1(uuid,uuid,integer,text,jsonb,uuid) from public,anon;
grant execute on function public.work_project_change_v1(uuid,uuid,integer,text,jsonb,uuid) to authenticated;
select public.set_deskilo_schema_version(1155);
