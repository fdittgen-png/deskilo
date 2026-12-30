-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decide_asset_v1(p_workspace_id uuid, p_asset_id uuid, p_revision integer, p_decision text, p_basis text, p_available_for_use_on date, p_site_id uuid, p_custodian_member_id uuid, p_external_asset_id text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  a public.workspace_assets;
  v_basis text := btrim(coalesce(p_basis, ''));
  v_result jsonb;
begin
  v_me := public.asset_actor(p_workspace_id, true);
  v_digest := md5(v_me::text || coalesce(p_asset_id::text, '') || coalesce(p_revision, 0)::text
                  || coalesce(p_decision, '') || v_basis || coalesce(p_available_for_use_on::text, '')
                  || coalesce(p_site_id::text, '') || coalesce(p_custodian_member_id::text, '')
                  || coalesce(p_external_asset_id, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'asset_decide', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into a from public.workspace_assets
   where id = p_asset_id and workspace_id = p_workspace_id for update;
  if a.id is null then raise exception 'unknown asset'; end if;
  if a.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if a.state in ('in_use', 'expensed', 'disposed') then
    raise exception 'a decided asset is corrected in the open period, not here';
  end if;
  if coalesce(p_decision, '') not in ('capitalise', 'expense') then
    raise exception 'capitalise or expense';
  end if;
  if v_basis = '' then raise exception 'state the basis of the decision'; end if;
  if p_decision = 'capitalise' and a.acquisition_cost_cents is null then
    raise exception 'qualify the deductible share of the purchase before capitalising it';
  end if;
  if p_decision = 'expense' and p_available_for_use_on is not null then
    raise exception 'an expensed item has no date of availability for use';
  end if;
  if p_site_id is not null and not exists (select 1 from public.sites s
                                            where s.id = p_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'unknown site';
  end if;
  if p_custodian_member_id is not null and not exists (
       select 1 from public.members m
        where m.id = p_custodian_member_id and m.workspace_id = p_workspace_id and m.status = 'active') then
    raise exception 'the custodian must be an active member of this space';
  end if;

  update public.workspace_assets
     set decision = p_decision, decision_basis = left(v_basis, 300),
         state = case p_decision
                   when 'expense' then 'expensed'
                   when 'capitalise' then case when p_available_for_use_on is null then 'candidate' else 'in_use' end
                 end,
         available_for_use_on = p_available_for_use_on, site_id = p_site_id,
         custodian_member_id = p_custodian_member_id,
         external_asset_id = left(btrim(coalesce(p_external_asset_id, '')), 100),
         decided_by_member_id = v_me, decided_at = public.business_now(p_workspace_id), revision = revision + 1
   where id = a.id and workspace_id = p_workspace_id
  returning * into a;

  v_result := public.workspace_asset_json(a);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'asset_decide', v_digest, v_result);
end;
$function$
