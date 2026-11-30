-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_reminder_evidence(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_member uuid;
begin
  select workspace_id, member_id into v_ws, v_member from public.invoices where id = p_invoice_id;
  if v_ws is null or auth.uid() is null
     or not (public.has_permission(v_ws, 'issueInvoices')
             or exists (select 1 from public.members m
                         where m.id = v_member and m.user_id = auth.uid())) then
    raise exception 'not allowed to read the reminder evidence of this invoice';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
            'intent_id', ri.id, 'level', ri.level, 'origin', ri.origin, 'status', ri.status,
            'collectible_cents', ri.collectible_cents, 'currency', ri.currency,
            'prepared_at', ri.prepared_at,
            'attempts', (select coalesce(jsonb_agg(jsonb_build_object(
                            'channel', a.channel, 'outcome', a.outcome, 'detail', a.detail, 'at', a.at)
                            order by a.at, a.id), '[]'::jsonb)
                           from public.reminder_attempts a where a.intent_id = ri.id))
            order by ri.prepared_at, ri.id), '[]'::jsonb)
            from public.reminder_intents ri where ri.invoice_id = p_invoice_id);
end $function$
