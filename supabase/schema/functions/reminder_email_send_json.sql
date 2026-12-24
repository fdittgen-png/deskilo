-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reminder_email_send_json(p_send uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', s.id, 'invoice_id', s.invoice_id, 'level', s.level,
    'state', s.state, 'recipient', s.recipient, 'recipient_replaced', s.recipient_replaced, 'language', s.language,
    'provider_id', s.provider_id, 'reason', s.reason,
    'created_at', s.created_datetime, 'finished_at', s.finished_at)
    from public.reminder_email_sends s where s.id = p_send;
$function$
