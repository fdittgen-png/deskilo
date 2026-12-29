-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_receipt_split(p_workspace_id uuid, p_payer_id uuid, p_ledger_id uuid, p_day date, p_from bigint, p_cents bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('role', case when x.kind = 'cash' then 'cash' else 'card_receipts' end,
                                               'provider', x.qualifier, 'cents', x.cents) order by x.part), '[]'::jsonb)
    from (select t.part, t.kind, public.till_tender_qualifier(t.kind, t.provider_key) as qualifier,
                 least(p_from + p_cents, sum(t.amount_minor) over w) - greatest(p_from, sum(t.amount_minor) over w - t.amount_minor) as cents
            from public.counter_receipts r
            join public.counter_tenders t on t.workspace_id = r.workspace_id and t.receipt_id = r.id and t.state = 'accepted'
           where r.workspace_id = p_workspace_id and r.kind = 'payment' and r.state = 'finalized' and r.corrects_receipt_id is null
             and r.source_ref = p_payer_id::text and r.frozen #>> '{settles,ledger_id}' = p_ledger_id::text
          window w as (order by t.part)) x
   where x.cents > 0 and not public.till_day_left_out(p_workspace_id, p_day);
$function$
