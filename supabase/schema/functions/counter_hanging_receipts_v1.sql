-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_hanging_receipts_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_till public.counter_tills;
  v_sess public.counter_till_sessions;
  v_no jsonb;
  v_back jsonb;
  v_paid bigint;
  v_may boolean;
  v_out jsonb := '[]'::jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  v_may := public.has_permission(p_workspace_id, 'recordOutgoingPayments');
  for v_rec in select r.* from public.counter_receipts r
                where r.workspace_id = p_workspace_id and r.kind = 'sale' and r.state in ('draft', 'ended')
                  and exists (select 1 from public.counter_tenders t where t.receipt_id = r.id and t.kind = 'card' and t.state = 'accepted' and t.given_back_at is null)
                order by r.created_datetime, r.id limit 100 loop
    select * into v_sess from public.counter_till_sessions s where s.id = v_rec.till_session_id;
    select * into v_till from public.counter_tills t where t.id = v_sess.till_id;
    v_paid := public.counter_card_to_give_back(v_rec.id);
    v_no := public.counter_paid_sale_refusal(v_me, v_rec);
    v_back := case when not v_may then '{"code": "DKN01", "message": "not allowed to give money back", "detail": null}'::jsonb
                   when v_no is null and exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_workspace_id and t.receipt_id = v_rec.id
                          and t.draft_revision = v_rec.revision and t.state in ('signed', 'failed'))
                     then '{"code": "DKL03", "message": "this sale is signed", "detail": "{\"reason\": \"tse_final\"}"}'::jsonb end;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'receipt_id', v_rec.id, 'revision', v_rec.revision, 'state', v_rec.state, 'currency', v_rec.currency, 'total_minor', v_rec.total_minor,
      'paid_minor', v_paid, 'left_minor', greatest(v_rec.total_minor - v_paid, 0),
      'paid_at', (select max(t.resolved_at) from public.counter_tenders t where t.receipt_id = v_rec.id and t.kind = 'card' and t.state = 'accepted' and t.given_back_at is null),
      'till_id', v_till.id, 'till_name', v_till.name, 'session_open', coalesce(v_sess.state = 'open', false),
      'financial_subject_id', v_rec.financial_subject_id,
      'lines', (select jsonb_agg(jsonb_build_object('line_no', x.line_no, 'description', x.frozen ->> 'description', 'quantity', trim_scale(x.quantity)::text,
                                                    'gross_minor', x.gross_minor) order by x.line_no)
                  from public.counter_receipt_lines x where x.receipt_id = v_rec.id),
      'cards', (select jsonb_agg(jsonb_build_object('tender_id', t.id, 'amount_minor', t.amount_minor, 'state', t.state, 'provider_ref', t.provider_ref,
                                                    'paid_at', t.resolved_at, 'reconciliation', t.reconciliation) order by t.part)
                  from public.counter_tenders t where t.receipt_id = v_rec.id and t.kind = 'card' and t.state in ('requested', 'unknown', 'accepted')
                   and t.given_back_at is null),
      'finish', jsonb_build_object('open', v_no is null, 'refusal', v_no),
      'give_back', jsonb_build_object('open', v_back is null, 'refusal', v_back)));
  end loop;
  return jsonb_build_object('receipts', v_out);
end;
$function$
