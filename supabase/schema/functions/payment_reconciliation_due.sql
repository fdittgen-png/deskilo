-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_reconciliation_due(p_workspace_id uuid, p_with_adjustments boolean DEFAULT false)
 RETURNS TABLE(intent_id uuid, last_checked_at timestamp with time zone, created_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select i.id, c.last_checked_at, i.created_at
    from (select o.id from public.payment_intents o
           where o.workspace_id = p_workspace_id and o.status = 'created'
             and case when o.order_id like 'pending:%'
                      then o.created_at < now() - public.payment_resend_window()
                      else o.created_at < now() - public.payment_read_after(o.provider) end
          union
          select a.intent_id from public.payment_adjustments a
            join public.payment_intents p on p.id = a.intent_id and p.status in ('captured', 'reversed')
           where p_with_adjustments and a.workspace_id = p_workspace_id and a.state = 'open'
             and a.first_reported_at > now() - public.payment_adjustment_asked_for()) t
    join public.payment_intents i on i.id = t.id
    left join public.payment_reconciliation_checks c on c.intent_id = i.id
   where public.payment_open_lifetime(i.provider) is not null
     and (i.order_id like 'pending:%' or public.payment_provider_open(i.workspace_id, i.provider))
     and (c.last_checked_at is null
          or c.last_checked_at < now() - case
               when i.created_at > now() - public.payment_open_lifetime(i.provider)
               then public.payment_reconcile_backoff(0)
               else public.payment_reconcile_backoff(c.checks) end);
$function$
