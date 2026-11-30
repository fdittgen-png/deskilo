-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_refund_v1(p_workspace_id uuid, p_request_id uuid, p_correction_id uuid, p_refunds jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_t jsonb;
  v_sum bigint := 0;
  v_given bigint;
  v_part int;
  v_result jsonb;
  v_session uuid;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_correction_id is null or coalesce(jsonb_typeof(p_refunds), '') <> 'array' or jsonb_array_length(p_refunds) = 0 then
    raise exception 'a refund is recorded with a request id, the correction and its parts' using errcode = '22023';
  end if;
  v_digest := md5(p_correction_id::text || '|' || p_refunds::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_refund', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_correction_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.kind <> 'correction' or v_rec.state <> 'finalized' then
    raise exception 'a refund follows a finalized correction' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  for v_t in select value from jsonb_array_elements(p_refunds) loop
    if coalesce(v_t ->> 'kind', '') not in ('cash', 'other') or coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this refund is not taken here' using errcode = 'DKL06', detail = 'refund_part';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  select coalesce(sum(r.amount_minor), 0), coalesce(max(r.part), 0) into v_given, v_part from public.counter_refunds r where r.receipt_id = v_rec.id;
  if v_given + v_sum > v_rec.total_minor then
    raise exception 'more is refunded than the correction credits' using errcode = 'DKL08',
      detail = jsonb_build_object('reason', 'refund_beyond', 'left', (v_rec.total_minor - v_given)::text)::text;
  end if;
  for v_t in select value from jsonb_array_elements(p_refunds) loop
    v_part := v_part + 1;
    -- cash comes out of a drawer: with the sessions on, each cash part names a till that has an open session, share-locked
    v_session := null;
    if v_t ->> 'kind' = 'cash' and public.feature_effective(p_workspace_id, 'counterTillSessions') then
      v_session := public.counter_open_session(p_workspace_id, v_t ->> 'till_id');
    end if;
    insert into public.counter_refunds (workspace_id, receipt_id, part, kind, amount_minor, request_id, refunded_by_member_id, till_session_id)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, p_request_id, v_me, v_session);
  end loop;
  v_result := jsonb_build_object('correction_id', v_rec.id, 'refunded_minor', (v_given + v_sum)::text, 'left_minor', (v_rec.total_minor - v_given - v_sum)::text, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_refund', v_digest, v_result);
end;
$function$
