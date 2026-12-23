-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_checks(p_workspace_id uuid, p_a timestamp with time zone, p_b timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with found as (
    select r."check" as name, r.subject, r.detail, coalesce(m.invoice_id, p.invoice_id, i.id) as invoice_id,
           array[m.matched_at, p.matched_at, i.issued_at, le.created_at, pi.created_at] as moments
      from public.reconcile_workspace(p_workspace_id) r
      left join public.invoice_matches m on r."check" in ('match_credit_amount', 'match_crosses_workspaces') and m.id = r.subject
      left join public.invoice_match_payments p on r."check" = 'extra_payment_unbacked' and p.id = r.subject
      left join public.invoices i on r."check" = 'invoice_crosses_workspaces' and i.id = r.subject
      left join public.ledger_entries le on r."check" = 'ledger_crosses_workspaces' and le.id = r.subject
      left join public.payment_intents pi on r."check" = 'captured_payment_uncredited' and pi.id = r.subject
  ), mine as (
    -- a check this function does not know has no moment: it is kept, an unknown finding is no reason to say clean
    select f.*, i.number from found f left join public.invoices i on i.id = f.invoice_id
     where coalesce(array_remove(f.moments || i.issued_at, null), '{}') = '{}'
        or exists (select 1 from unnest(f.moments || i.issued_at) t where t >= p_a and t < p_b)
  )
  select jsonb_build_object('state', case when count(*) = 0 then 'clean' else 'differences' end,
    'differences', coalesce(jsonb_agg(jsonb_build_object('reason', m.name, 'subject', m.subject, 'detail', m.detail, 'document_id', m.invoice_id,
      'number', coalesce(m.number, '')) order by m.name, m.number, m.subject), '[]'::jsonb),
    'known', '[]'::jsonb)
    from mine m;
$function$
