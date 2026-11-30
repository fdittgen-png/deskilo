-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.asset_valuations_page_v1(p_workspace_id uuid, p_filters jsonb, p_cursor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_batch uuid := nullif(p_filters->>'batch_id', '')::uuid;
  v_basis text := nullif(p_filters->>'basis', '');
  v_status text := nullif(p_filters->>'status', '');
  v_items jsonb;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active') then
    raise exception 'not an active member';
  end if;
  if not public.feature_effective(p_workspace_id, 'assetRegister') then
    raise exception 'the equipment register is switched off in this space';
  end if;
  if not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'you may not read valuations';
  end if;
  if v_batch is not null then
    return jsonb_build_object('batch',
      (select public.valuation_batch_json(b) from public.asset_valuation_batches b
        where b.id = v_batch and b.workspace_id = p_workspace_id),
      'rows', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'asset_id', r.asset_id, 'asset_number', a.asset_number, 'description', a.description,
                 'external_reference', r.external_reference,
                 'opening_minor', r.opening_minor, 'additions_minor', r.additions_minor,
                 'disposals_minor', r.disposals_minor, 'depreciation_minor', r.depreciation_minor,
                 'impairment_minor', r.impairment_minor, 'closing_minor', r.closing_minor,
                 'bridge', public.valuation_bridge(r)) order by a.asset_number)
          from public.asset_valuation_rows r join public.workspace_assets a on a.id = r.asset_id
         where r.batch_id = v_batch and r.workspace_id = p_workspace_id), '[]'::jsonb));
  end if;
  select coalesce(jsonb_agg(public.valuation_batch_json(q) order by q.id), '[]'::jsonb) into v_items
    from (select b.* from public.asset_valuation_batches b
           where b.workspace_id = p_workspace_id
             and (v_basis is null or b.basis = v_basis)
             and (v_status is null or b.status = v_status)
             and (p_cursor is null or b.id > p_cursor)
           order by b.id
           limit 50) q;
  return jsonb_build_object('batches', v_items);
end;
$function$
