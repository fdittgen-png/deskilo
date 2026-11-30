-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_reconciliation_due(p_workspace_id uuid)
 RETURNS TABLE(intent_id uuid, last_checked_at timestamp with time zone, created_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select i.id, c.last_checked_at, i.created_at
    from public.payment_intents i
    left join public.payment_reconciliation_checks c on c.intent_id = i.id
   where i.workspace_id = p_workspace_id
     and i.status = 'created'
     and public.payment_open_lifetime(i.provider) is not null
     and case when i.order_id like 'pending:%'
              then i.created_at < now() - public.payment_resend_window()
              else i.created_at < now() - public.payment_read_after(i.provider) end
     and (c.last_checked_at is null
          or c.last_checked_at < now() - case
               when i.created_at > now() - public.payment_open_lifetime(i.provider)
               then public.payment_reconcile_backoff(0)
               else public.payment_reconcile_backoff(c.checks) end);
$function$
