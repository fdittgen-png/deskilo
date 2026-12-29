-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_rest_obstacles(p_businesses uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'count', x.n) order by x.kind collate "C"), '[]'::jsonb)
    from (select 'message_to_other_server' as kind, count(*) as n from public.business_outbox o
           where o.workspace_id = any (p_businesses) and o.state = 'sending' and o.lease_until > now()
          union all
          select 'einvoice_handed_over', count(*) from public.invoice_transmissions t
           where t.workspace_id = any (p_businesses) and t.phase in ('prepared', 'sent')
          union all
          select 'purchase_order_on_its_way', count(*) from public.purchase_order_sends s
           where s.workspace_id = any (p_businesses) and s.state = 'pending'
          union all
          select 'invoice_on_its_way', count(*) from public.invoice_email_sends e
           where e.workspace_id = any (p_businesses) and e.state = 'pending'
          union all
          select 'reminder_on_its_way', count(*) from public.reminder_intents i
           where i.workspace_id = any (p_businesses) and i.status = 'queued'
          union all
          select 'import', count(*) from public.take_on_batches b
           where b.workspace_id = any (p_businesses) and b.state in ('applying', 'undoing')
          union all
          select 'card_payment_at_the_till', count(*) from public.counter_tenders t
           where t.workspace_id = any (p_businesses) and t.state in ('requested', 'unknown')
          union all
          select 'open_till', count(*) from public.counter_till_sessions s
           where s.workspace_id = any (p_businesses) and s.state = 'open'
          union all
          select 'einvoices_being_fetched', count(*) from public.einvoice_receive_states s
           where s.workspace_id = any (p_businesses) and s.lease_until > now()
          union all
          select 'payments_being_compared', count(*) from public.payment_reconciliation_state s
           where s.workspace_id = any (p_businesses) and s.lease_until > now()
          union all
          select 'payouts_being_fetched', count(*) from public.provider_settlement_polls s
           where s.workspace_id = any (p_businesses) and s.lease_until > now()) x
   where x.n > 0
$function$
