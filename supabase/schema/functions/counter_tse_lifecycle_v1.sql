-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_lifecycle_v1(p_workspace_id uuid, p_receipt_id uuid, p_action text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_tx public.counter_tse_transactions;
begin
  v_me := public.counter_actor(p_workspace_id);
  if coalesce(p_action, '') not in ('sync', 'cancel', 'emptied') or p_receipt_id is null then
    perform public.refuse('DKL02', '{"reason": "tse_action"}'::jsonb, 'a sale''s TSE transaction is synced, or cancelled with its reason');
  end if;
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('requested', 'unknown')
   order by (t.close_reason is null) desc, t.created_datetime desc
   limit 1 for update;
  if v_tx.id is null then
    return jsonb_build_object('state', 'none', 'receipt_id', p_receipt_id);
  end if;
  if p_action <> 'sync' and v_tx.close_reason is null then
    update public.counter_tse_transactions set close_reason = case p_action when 'emptied' then 'emptied' else 'cancelled' end
     where id = v_tx.id returning * into v_tx;
  end if;
  return public.counter_tse_tx_brief(v_tx);
end;
$function$
