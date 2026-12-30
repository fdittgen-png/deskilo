-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_record_v1(p_workspace_id uuid, p_tx_id uuid, p_state text, p_answer jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tx public.counter_tse_transactions;
  v_outage uuid;
  v_rev int;
begin
  select * into v_tx from public.counter_tse_transactions t where t.workspace_id = p_workspace_id and t.tx_id = p_tx_id for update;
  if v_tx.id is null then
    perform public.refuse('DKL02', '{"reason": "tse_tx"}'::jsonb, 'no such TSE transaction');
  end if;
  if coalesce(p_state, '') not in ('active', 'unknown', 'signed', 'failed', 'cancelled') then
    perform public.refuse('DKL02', '{"reason": "tse_state"}'::jsonb, 'a TSE transaction is active, ends signed, failed or cancelled, or is unknown');
  end if;
  if coalesce(p_answer ->> 'revision', '0') !~ '^[0-9]{1,9}$' then
    perform public.refuse('DKL02', '{"reason": "tse_revision"}'::jsonb, 'a provider revision is a whole number');
  end if;
  v_rev := coalesce((p_answer ->> 'revision')::int, 0);
  if v_tx.state in ('signed', 'failed', 'cancelled') then
    if v_tx.state = p_state or p_state = 'active' then
      return public.counter_tse_block(v_tx) || jsonb_build_object('replayed', true);
    end if;
    perform public.refuse('DKL03', jsonb_build_object('reason', 'tse_final', 'state', v_tx.state), 'this TSE transaction is final');
  end if;
  if p_state = 'active' then
    update public.counter_tse_transactions set provider_revision = greatest(provider_revision, v_rev)
     where id = v_tx.id returning * into v_tx;
  elsif p_state = 'signed' then
    update public.counter_tse_transactions set
      state = 'signed',
      provider_revision = greatest(provider_revision, v_rev),
      tx_number = (p_answer ->> 'number')::bigint,
      time_start = to_timestamp((p_answer ->> 'time_start')::double precision),
      time_end = to_timestamp((p_answer ->> 'time_end')::double precision),
      signature_value = p_answer #>> '{signature,value}',
      signature_algorithm = p_answer #>> '{signature,algorithm}',
      signature_counter = (p_answer #>> '{signature,counter}')::bigint,
      public_key = p_answer #>> '{signature,public_key}',
      tss_serial_number = p_answer ->> 'tss_serial_number',
      client_serial_number = p_answer ->> 'client_serial_number',
      qr_code_data = p_answer ->> 'qr_code_data'
     where id = v_tx.id returning * into v_tx;
    update public.counter_tse_outages set ended_at = coalesce(v_tx.time_end, now()) -- real time: an outage lasts real hours
     where workspace_id = p_workspace_id and till_id = v_tx.till_id and ended_at is null;
  elsif p_state = 'failed' then
    select o.id into v_outage from public.counter_tse_outages o
     where o.workspace_id = p_workspace_id and o.till_id = v_tx.till_id and o.ended_at is null;
    if v_outage is null then
      insert into public.counter_tse_outages (workspace_id, till_id, started_at, reason)
      values (p_workspace_id, v_tx.till_id, now(), left(coalesce(nullif(p_answer ->> 'reason', ''), 'unreachable'), 500)) -- real time: an outage lasts real hours
      returning id into v_outage;
    end if;
    update public.counter_tse_transactions set state = 'failed', outage_id = v_outage,
           failure_reason = left(coalesce(nullif(p_answer ->> 'reason', ''), 'unreachable'), 500)
     where id = v_tx.id returning * into v_tx;
  elsif p_state = 'cancelled' then
    update public.counter_tse_transactions set state = 'cancelled', close_reason = coalesce(close_reason, 'cancelled'),
           provider_revision = greatest(provider_revision, v_rev), cancel_answer = coalesce(p_answer, '{}'::jsonb)
     where id = v_tx.id returning * into v_tx;
  else
    update public.counter_tse_transactions set state = 'unknown' where id = v_tx.id returning * into v_tx;
  end if;
  return public.counter_tse_block(v_tx) || jsonb_build_object('replayed', false, 'provider_revision', v_tx.provider_revision);
end;
$function$
