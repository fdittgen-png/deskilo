-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_sale_paid(p_receipt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return exists (select 1 from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                  where r.id = p_receipt_id and t.kind = 'card' and t.state = 'accepted' and t.offered_revision = r.revision);
end;
$function$
