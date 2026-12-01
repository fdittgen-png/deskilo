-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tender_reconcile_v1(p_workspace_id uuid, p_request_id uuid, p_tender_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_tender public.counter_tenders;
  v_result jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'not allowed to reconcile a tender' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_tender_id is null then
    raise exception 'a tender is reconciled with a request id' using errcode = '22023';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  v_digest := md5(p_tender_id::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_tender_reconcile', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_tender from public.counter_tenders t where t.id = p_tender_id and t.workspace_id = p_workspace_id for update;
  if v_tender.id is null or v_tender.state <> 'accepted' or v_tender.reconciliation is distinct from 'needed' then
    raise exception 'this tender does not wait for a reconciliation' using errcode = 'DKL11';
  end if;
  update public.counter_tenders set reconciliation = 'done' where id = v_tender.id;
  v_result := jsonb_build_object('tender_id', v_tender.id, 'reconciliation', 'done', 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_tender_reconcile', v_digest, v_result);
end;
$function$
