-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.release_purchase_hold_v1(p_workspace_id uuid, p_obligation_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  v_result jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or public.feature_effective(p_workspace_id, 'purchases') is not true then
    perform public.refuse('DKN01', '{"reason": "release_hold"}'::jsonb, 'releasing a held payable is not available');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not coalesce(public.has_permission(p_workspace_id, 'approveExpenses'), false) then
    perform public.refuse('DKN01', '{"reason": "release_hold"}'::jsonb, 'releasing a held payable is not available');
  end if;
  if p_request_id is null then
    perform public.refuse('DKX11', '{"problem": "request"}'::jsonb, 'a release has its request id');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKX11', '{"problem": "reason"}'::jsonb, 'state why the held payable is released');
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_revision, 0)::text || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'release_hold', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then
    perform public.refuse('DKX11', '{"problem": "unknown"}'::jsonb, 'unknown payable');
  end if;
  if o.state <> 'held' then
    perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not held');
  end if;
  if o.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
  end if;
  update public.purchase_obligations
     set state = 'open', release_reason = left(btrim(p_reason), 300), released_by_member_id = v_me,
         released_at = now(), revision = revision + 1
   where id = o.id;
  select jsonb_build_object('obligation', public.purchase_obligation_json(po)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'release_hold', v_digest, v_result);
end;
$function$
