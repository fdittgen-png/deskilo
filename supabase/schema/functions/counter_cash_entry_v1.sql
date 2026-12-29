-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_cash_entry_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_kind text, p_amount_minor bigint, p_reason text, p_purchase_document_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_session public.counter_till_sessions;
  v_reasons text[];
  v_limit bigint;
  v_approved uuid;
  v_entry public.counter_cash_entries;
  v_result jsonb;
  v_signed bigint;
  v_tse public.counter_tse_transactions;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if p_request_id is null or p_session_id is null or p_kind is null or p_kind not in ('paid_in', 'paid_out') or p_amount_minor is null or p_amount_minor <= 0 then
    perform public.refuse('DKL02', '{"reason": "entry_shape"}'::jsonb, 'an entry is recorded with a request id, a session, a kind and an amount');
  end if;
  v_reasons := array(select r.code from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and not r.archived and p_kind = any (r.processes)); -- #4514 (0999)
  if btrim(coalesce(p_reason, '')) = '' or not (btrim(p_reason) = any (v_reasons)) then
    raise exception 'this reason is not on the business''s list' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'reason_unknown')::text;
  end if;
  if p_purchase_document_id is not null and (p_kind <> 'paid_out' or not exists (select 1 from public.purchase_documents d where d.id = p_purchase_document_id and d.workspace_id = p_workspace_id)) then
    raise exception 'a paid-out names a purchase document of this business' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'purchase_unknown')::text;
  end if;
  v_digest := md5(p_session_id::text || '|' || p_kind || '|' || p_amount_minor::text || '|' || btrim(p_reason) || '|' || coalesce(p_purchase_document_id::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_cash_entry', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_session from public.counter_till_sessions s where s.id = p_session_id and s.workspace_id = p_workspace_id for update;
  if v_session.id is null or v_session.state <> 'open' then
    raise exception 'this session is not open' using errcode = 'DKL12', detail = jsonb_build_object('reason', case when v_session.id is null then 'session_unknown' else 'closed' end)::text;
  end if;
  if v_session.opened_by_member_id is distinct from v_me and not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'an entry goes into the session of whoever opened it, or is made by someone who may see the finances' using errcode = 'DKN01';
  end if;
  v_limit := coalesce((public.setting_value(p_workspace_id, 'counter.paid_out_limit_minor') #>> '{}')::bigint, 0);
  if p_kind = 'paid_out' and v_limit > 0 and p_amount_minor > v_limit then
    if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
      raise exception 'a paid-out above the limit is recorded by someone who may record outgoing payments' using errcode = 'DKL13',
        detail = jsonb_build_object('reason', 'above_limit', 'limit_minor', v_limit::text)::text;
    end if;
    v_approved := v_me;
  end if;
  -- #4614 -- under Germany's register obligation the cash moved is signed by the TSE first: TRANSFER, CASH, in or out
  if public.counter_tse_required(p_workspace_id) then
    v_signed := case when p_kind = 'paid_in' then p_amount_minor else -p_amount_minor end;
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_session.till_id,
      public.counter_tse_transfer_data(jsonb_build_object('CASH', v_signed), (select w.currency_code from public.workspaces w where w.id = p_workspace_id)));
  end if;
  insert into public.counter_cash_entries (workspace_id, session_id, kind, amount_minor, reason, purchase_document_id, recorded_by_member_id, approved_by_member_id, request_id)
  values (p_workspace_id, v_session.id, p_kind, p_amount_minor, btrim(p_reason), p_purchase_document_id, v_me, v_approved, p_request_id)
  returning * into v_entry;
  v_result := jsonb_build_object('entry_id', v_entry.id, 'session_id', v_session.id, 'kind', p_kind, 'amount_minor', p_amount_minor::text, 'replayed', false);
  if v_entry.purchase_document_id is not null then
    v_result := v_result || jsonb_build_object('bill', public.till_bill_settle_at_drawer(v_entry, v_me, p_request_id));
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_cash_entry', v_digest, v_result);
end;
$function$
