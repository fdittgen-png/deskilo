-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_provider(p_workspace_id uuid, p_a timestamp with time zone, p_b timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with missing as (
    select pi.* from public.payment_intents pi
     where pi.workspace_id = p_workspace_id and pi.status = 'captured' and pi.created_at >= p_a and pi.created_at < p_b
       and not exists (select 1 from public.ledger_entries l
                        where l.id = pi.ledger_entry_id and l.workspace_id = pi.workspace_id and l.member_id = pi.member_id and l.kind = 'credit'
                          and l.category = 'payment' and l.amount_cents = pi.amount_cents and l.period = pi.period)
  )
  select jsonb_build_object('state', case when count(*) = 0 then 'clean' else 'differences' end,
    'differences', coalesce(jsonb_agg(jsonb_build_object('reason', 'captured_not_credited', 'payment_id', m.id, 'customer_id', m.member_id, 'provider', m.provider,
      'reference', m.reference, 'currency', m.currency, 'amount_cents', m.amount_cents, 'started_at', m.created_at) order by m.created_at, m.id), '[]'::jsonb),
    'known', '[]'::jsonb)
    from missing m;
$function$
