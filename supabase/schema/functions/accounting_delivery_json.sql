-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_delivery_json(d accounting_deliveries)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', d.id, 'issuer_site_id', d.issuer_site_id, 'connection_id', d.connection_id,
    'target_id', d.target_id, 'book_export_id', d.book_export_id,
    'idempotency_key', d.idempotency_key, 'period_from', d.period_from, 'period_to', d.period_to,
    'document_kind', d.document_kind, 'document_id', d.document_id,
    'document_number', d.document_number, 'event_date', d.event_date,
    'payload_sha256', d.payload_sha256, 'remote_id', d.remote_id, 'remote_number', d.remote_number,
    'remote_version', d.remote_version, 'remote_state', d.remote_state, 'status', d.status,
    'error', d.error, 'attempts', d.attempts, 'generation', d.generation, 'sent_at', d.sent_at,
    'acknowledged_at', d.acknowledged_at, 'recorded_by_member_id', d.recorded_by_member_id,
    'recorded_at', d.created_datetime);
$function$
