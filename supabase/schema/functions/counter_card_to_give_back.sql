-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_card_to_give_back(p_receipt_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return (select coalesce(sum(t.amount_minor), 0)::bigint
            from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
           where t.receipt_id = p_receipt_id and t.kind = 'card' and t.state = 'accepted' and t.given_back_at is null
             and r.kind = 'sale' and r.state in ('draft', 'ended'));
end;
$function$
