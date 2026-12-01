-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_receipt_split(p_invoice_id uuid, p_ledger_id uuid, p_paid bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with pays as (
    select p.payment_ledger_id, p.amount_cents
      from public.invoice_match_payments p
     where p.invoice_id = p_invoice_id
    union all
    select p_ledger_id, p_paid
     where p_ledger_id is not null and p_paid > 0
       and not exists (select 1 from public.invoice_match_payments q where q.invoice_id = p_invoice_id)
  )
  select coalesce(jsonb_agg(jsonb_build_object('provider', g.provider, 'cents', g.cents) order by g.provider), '[]'::jsonb)
    from (
      select pi.provider, sum(pays.amount_cents)::bigint as cents
        from pays
        join public.payment_intents pi on pi.ledger_entry_id = pays.payment_ledger_id and pi.status in ('captured', 'reversed')
       where pays.amount_cents > 0
       group by pi.provider
    ) g;
$function$
