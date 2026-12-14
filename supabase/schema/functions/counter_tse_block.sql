-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_block(p_tx counter_tse_transactions)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_strip_nulls(jsonb_build_object(
    'state', p_tx.state, 'tx_id', p_tx.tx_id, 'number', p_tx.tx_number,
    'time_start', p_tx.time_start, 'time_end', p_tx.time_end,
    'signature', p_tx.signature_value, 'signature_counter', p_tx.signature_counter, 'algorithm', p_tx.signature_algorithm,
    'public_key', p_tx.public_key, 'tss_serial_number', p_tx.tss_serial_number,
    'client_serial_number', p_tx.client_serial_number, 'qr_code_data', p_tx.qr_code_data,
    'failure', p_tx.failure_reason, 'start_recorded_at', p_tx.started_at, 'closed', p_tx.close_reason))
$function$
