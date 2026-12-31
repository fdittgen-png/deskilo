-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payment_shares_of(p_workspace_id uuid, p_payer_ids uuid[])
 RETURNS TABLE(payer_id uuid, grouped boolean, invoice_id uuid, "position" bigint, part bigint, cents bigint, over_cents bigint, paid_at timestamp with time zone, moved_money boolean, payment_ledger_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.payer_id, x.grouped, x.invoice_id, x.pos,
         row_number() over (partition by x.payer_id, x.invoice_id order by x.pos), x.cents, x.over_cents, x.paid_at, x.moved_money, x.payment_ledger_id
    from (select t.payer_id, t.grouped, t.invoice_id, s."position" as pos, s.paid_at, s.moved_money, s.payment_ledger_id,
                 case when t.grouped then greatest(least(s.to_cents, t.to_cents) - greatest(s.from_cents, t.from_cents), 0) else s.cents end as cents,
                 case when t.grouped and t.is_last then greatest(s.to_cents - greatest(s.from_cents, t.to_cents), 0) else 0 end as over_cents
            from public.invoice_payments_standing(p_workspace_id, p_payer_ids) s
            join public.invoice_payment_targets(p_workspace_id) t on t.payer_id = s.invoice_id) x
   where x.cents <> 0 or x.over_cents <> 0;
$function$
