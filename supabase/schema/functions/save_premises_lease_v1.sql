-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_premises_lease_v1(p_workspace_id uuid, p_lease_id uuid, p_revision integer, p_payload jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  l public.premises_leases;
  v_supplier uuid := nullif(p_payload ->> 'supplier_id', '')::uuid;
  v_responsible uuid := coalesce(nullif(p_payload ->> 'responsible_member_id', '')::uuid, null);
  v_doc uuid := nullif(p_payload ->> 'contract_document_id', '')::uuid;
  v_site uuid := nullif(p_payload ->> 'site_id', '')::uuid;
  v_result jsonb;
  v_start date; -- the start of the lease before this change
  v_before jsonb; -- what the lease covered before this change
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  v_me := public.lease_actor(p_workspace_id, true);
  v_digest := md5(v_me::text || coalesce(p_lease_id::text, '') || coalesce(p_revision, 0)::text
                  || coalesce(p_payload::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'lease_save', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  if v_doc is not null and not exists (select 1 from public.workspace_documents d
                                        where d.id = v_doc and d.workspace_id = p_workspace_id) then
    raise exception 'unknown contract document';
  end if;
  if v_site is not null and not exists (select 1 from public.sites s
                                         where s.id = v_site and s.workspace_id = p_workspace_id) then
    raise exception 'unknown site';
  end if;

  if p_lease_id is null then
    if coalesce(p_revision, 0) <> 0 then raise exception 'stale revision'; end if;
    if v_supplier is null or not exists (
         select 1 from public.suppliers s
          where s.id = v_supplier and s.workspace_id = p_workspace_id and s.status = 'active') then
      raise exception 'the lessor must be an active supplier of this space';
    end if;
    insert into public.premises_leases
      (workspace_id, supplier_id, responsible_member_id, premises, site_id, area_m2, covered_levels,
       starts_on, fixed_until, notice_months, indexation_note, deposit_cents,
       contract_document_id, created_by)
    values (p_workspace_id, v_supplier, coalesce(v_responsible, v_me),
            btrim(coalesce(p_payload ->> 'premises', '')), v_site,
            nullif(p_payload ->> 'area_m2', '')::numeric,
            coalesce(p_payload ->> 'covered_levels', ''),
            (p_payload ->> 'starts_on')::date, nullif(p_payload ->> 'fixed_until', '')::date,
            coalesce(nullif(p_payload ->> 'notice_months', '')::int, 0),
            coalesce(p_payload ->> 'indexation_note', ''),
            coalesce(nullif(p_payload ->> 'deposit_cents', '')::int, 0),
            v_doc, v_me)
    returning * into l;
  else
    select * into l from public.premises_leases
     where id = p_lease_id and workspace_id = p_workspace_id for update;
    if l.id is null then raise exception 'unknown lease'; end if;
    if l.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
    v_start := l.starts_on;
    v_before := public.lease_places_json(l.id);
    if l.status in ('notice_given', 'ended') then
      raise exception 'a lease that has been terminated is no longer edited';
    end if;
    if l.status = 'active' and (
         (p_payload ? 'supplier_id' and v_supplier is distinct from l.supplier_id)
         or (p_payload ? 'starts_on' and (p_payload ->> 'starts_on')::date is distinct from l.starts_on)) then
      raise exception 'the lessor and the start of an active lease are changed by a new lease';
    end if;
    update public.premises_leases set
      premises = case when p_payload ? 'premises' then btrim(p_payload ->> 'premises') else premises end,
      site_id = case when p_payload ? 'site_id' then v_site else site_id end,
      area_m2 = case when p_payload ? 'area_m2' then nullif(p_payload ->> 'area_m2', '')::numeric else area_m2 end,
      covered_levels = case when p_payload ? 'covered_levels' then p_payload ->> 'covered_levels' else covered_levels end,
      fixed_until = case when p_payload ? 'fixed_until' then nullif(p_payload ->> 'fixed_until', '')::date else fixed_until end,
      notice_months = case when p_payload ? 'notice_months' then (p_payload ->> 'notice_months')::int else notice_months end,
      indexation_note = case when p_payload ? 'indexation_note' then p_payload ->> 'indexation_note' else indexation_note end,
      deposit_cents = case when p_payload ? 'deposit_cents' then (p_payload ->> 'deposit_cents')::int else deposit_cents end,
      contract_document_id = case when p_payload ? 'contract_document_id' then v_doc else contract_document_id end,
      supplier_id = case when l.status = 'draft' and p_payload ? 'supplier_id' then coalesce(v_supplier, supplier_id) else supplier_id end,
      starts_on = case when l.status = 'draft' and p_payload ? 'starts_on' then (p_payload ->> 'starts_on')::date else starts_on end,
      responsible_member_id = case when p_payload ? 'responsible_member_id' and v_responsible is not null
                                   then v_responsible else responsible_member_id end,
      revision = revision + 1
     where id = l.id
    returning * into l;
  end if;
  l := public.lease_first_amount_save(l, p_payload);
  perform public.lease_places_save(l, p_payload, v_start, v_me);
  v_result := public.premises_lease_json(l) || public.lease_left_json(l, v_before);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_save', v_digest, v_result);
end;
$function$
