-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stage_asset_valuations_v1(p_workspace_id uuid, p_request_id uuid, p_metadata jsonb, p_rows jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  b public.asset_valuation_batches;
  e jsonb;
  v_asset public.workspace_assets;
  v_n int := 0;
  v_basis text := p_metadata->>'basis';
  v_hash text := lower(coalesce(p_metadata->>'source_hash', ''));
  v_currency text := upper(coalesce(p_metadata->>'currency', ''));
  v_result jsonb;
begin
  v_me := public.valuation_actor(p_workspace_id);
  v_digest := md5(v_me::text || coalesce(p_metadata::text, '') || coalesce(p_rows::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'asset_valuation_stage', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext('asset-valuations:' || p_workspace_id));

  if jsonb_typeof(p_metadata) <> 'object' or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'the batch is a description and a list of rows';
  end if;
  if jsonb_array_length(p_rows) not between 1
       and coalesce((public.setting_value(p_workspace_id, 'assets.valuation_max_rows') #>> '{}')::int, 2000) then
    raise exception 'a batch has between 1 and % rows',
      coalesce((public.setting_value(p_workspace_id, 'assets.valuation_max_rows') #>> '{}')::int, 2000);
  end if;
  if v_basis not in ('book', 'tax') then raise exception 'the basis is book or tax'; end if;
  if coalesce(p_metadata->>'movements', '') not in ('period', 'ytd') then
    raise exception 'say whether the movements are for the period or year to date';
  end if;
  if v_hash !~ '^[0-9a-f]{64}$' then raise exception 'the source hash is a sha-256 in hex'; end if;
  if v_currency !~ '^[A-Z]{3}$' then raise exception 'the currency is a three-letter code'; end if;
  if jsonb_typeof(p_metadata->'complete_scope') is distinct from 'boolean' then
    raise exception 'say whether the batch covers every asset';
  end if;
  if coalesce(btrim(p_metadata->>'source_system'), '') = '' then
    raise exception 'name the accountant or the system the figures come from';
  end if;
  if (p_metadata->>'period_to')::date < (p_metadata->>'period_from')::date then
    raise exception 'the period ends before it starts';
  end if;

  -- The same source bytes for the same basis answer the batch already held.
  select * into b from public.asset_valuation_batches
   where workspace_id = p_workspace_id and source_hash = v_hash and basis = v_basis;
  if b.id is not null then
    v_result := public.valuation_batch_json(b);
    return public.purchase_request_end(p_workspace_id, p_request_id, 'asset_valuation_stage', v_digest, v_result);
  end if;

  insert into public.asset_valuation_batches
    (workspace_id, basis, source_system, source_reference, source_hash, period_from, period_to,
     currency, movements, complete_scope, created_by_member_id)
  values (p_workspace_id, v_basis, btrim(p_metadata->>'source_system'),
          coalesce(p_metadata->>'source_reference', ''), v_hash,
          (p_metadata->>'period_from')::date, (p_metadata->>'period_to')::date,
          v_currency, p_metadata->>'movements', (p_metadata->>'complete_scope')::boolean, v_me)
  returning * into b;

  for e in select * from jsonb_array_elements(p_rows) loop
    v_n := v_n + 1;
    select * into v_asset from public.workspace_assets a
     where a.workspace_id = p_workspace_id and a.asset_number = (e->>'asset_number')::int;
    if v_asset.id is null then
      raise exception 'row %: unknown asset number %', v_n, e->>'asset_number';
    end if;
    if v_asset.currency <> v_currency then
      raise exception 'row %: the asset is in %, the batch in %', v_n, v_asset.currency, v_currency;
    end if;
    if exists (select 1 from public.asset_valuation_rows x where x.batch_id = b.id and x.asset_id = v_asset.id) then
      raise exception 'row %: the asset appears twice in the batch', v_n;
    end if;
    insert into public.asset_valuation_rows
      (workspace_id, batch_id, asset_id, external_reference, opening_minor, additions_minor,
       disposals_minor, depreciation_minor, impairment_minor, closing_minor)
    values (p_workspace_id, b.id, v_asset.id, coalesce(e->>'external_reference', ''),
            (e->>'opening_minor')::bigint, (e->>'additions_minor')::bigint,
            (e->>'disposals_minor')::bigint, (e->>'depreciation_minor')::bigint,
            (e->>'impairment_minor')::bigint, (e->>'closing_minor')::bigint);
  end loop;

  v_result := public.valuation_batch_json(b);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'asset_valuation_stage', v_digest, v_result);
end;
$function$
