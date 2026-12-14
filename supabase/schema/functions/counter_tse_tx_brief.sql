-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_tx_brief(p_tx counter_tse_transactions)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'tx_id', p_tx.tx_id, 'state', p_tx.state, 'receipt_id', p_tx.receipt_id, 'revision', p_tx.draft_revision,
    'till_id', p_tx.till_id, 'tss_id', c.tss_id, 'environment', c.environment,
    'client_id', (select k.client_id from public.counter_tse_clients k where k.workspace_id = p_tx.workspace_id and k.till_id = p_tx.till_id),
    'provider_revision', p_tx.provider_revision, 'tendered', p_tx.tendered_at is not null, 'closing', p_tx.close_reason is not null and p_tx.state in ('requested', 'unknown'),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', p_tx.signed_data - 'tendered_minor')),
    'signed', case when p_tx.state = 'signed' then public.counter_tse_block(p_tx) end)
    from (select 1) one left join public.counter_tse_connections c on c.workspace_id = p_tx.workspace_id
$function$
