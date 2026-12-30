-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.confirm_asset_valuations_v1(p_workspace_id uuid, p_batch_id uuid, p_revision integer, p_supersedes uuid, p_reason text, p_request_id uuid)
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
  o public.asset_valuation_batches;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_overlap uuid[];
  v_result jsonb;
begin
  v_me := public.valuation_actor(p_workspace_id);
  v_digest := md5(v_me::text || coalesce(p_batch_id::text, '') || coalesce(p_revision::text, '')
                  || coalesce(p_supersedes::text, '') || v_reason);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'asset_valuation_confirm', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext('asset-valuations:' || p_workspace_id));

  select * into b from public.asset_valuation_batches
   where id = p_batch_id and workspace_id = p_workspace_id for update;
  if b.id is null then raise exception 'unknown batch'; end if;
  if b.revision <> p_revision then raise exception 'the batch changed meanwhile'; end if;
  if b.status <> 'staged' then raise exception 'only a staged batch is confirmed'; end if;
  if exists (select 1 from public.asset_valuation_rows r where r.batch_id = b.id
              and public.valuation_bridge(r) = 'mismatch') then
    raise exception 'a row does not balance: opening plus additions less disposals, depreciation and impairment is not the closing value';
  end if;

  -- Confirmed batches of the same basis and currency whose period overlaps and
  -- that value one of the same assets.
  select coalesce(array_agg(distinct x.id), '{}') into v_overlap
    from public.asset_valuation_batches x
   where x.workspace_id = p_workspace_id and x.id <> b.id and x.status = 'confirmed'
     and x.basis = b.basis and x.currency = b.currency
     and daterange(x.period_from, x.period_to, '[]') && daterange(b.period_from, b.period_to, '[]')
     and exists (select 1 from public.asset_valuation_rows xr
                   join public.asset_valuation_rows br on br.asset_id = xr.asset_id and br.batch_id = b.id
                  where xr.batch_id = x.id);
  if cardinality(v_overlap) > 0 then
    if p_supersedes is null or v_overlap <> array[p_supersedes] then
      raise exception 'a confirmed batch already values some of these assets in this period; name it and say why it is replaced';
    end if;
    if v_reason = '' then raise exception 'say why the earlier batch is replaced'; end if;
    update public.asset_valuation_batches set status = 'superseded', revision = revision + 1
     where id = p_supersedes returning * into o;
  elsif p_supersedes is not null then
    raise exception 'there is no overlapping batch to replace';
  end if;

  update public.asset_valuation_batches
     set status = 'confirmed', revision = revision + 1, supersedes = p_supersedes, reason = v_reason,
         reviewed_by_member_id = v_me, reviewed_at = public.business_now(p_workspace_id)
   where id = b.id returning * into b;

  v_result := public.valuation_batch_json(b);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'asset_valuation_confirm', v_digest, v_result);
end;
$function$
