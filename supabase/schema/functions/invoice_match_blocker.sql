-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_blocker(p_invoice uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when i.id is null then 'unknown'
           when i.voided_at is not null then 'voided'
           when i.settled_by_invoice_id is not null then 'settled'
           when m.invoice_id is not null
                and (m.status <> 'confirmed' or m.writeoff_at is not null
                     or (m.resolution <> 'under_accepted' and d.due <= 0)) then 'matched'
           when d.due <= 0 then 'nothing_due'
         end
    from (select p_invoice as id) x
    left join public.invoices i on i.id = x.id
    left join public.invoice_matches m on m.invoice_id = x.id
    left join lateral (select public.invoice_still_due_cents(i.id) as due) d on true;
$function$
