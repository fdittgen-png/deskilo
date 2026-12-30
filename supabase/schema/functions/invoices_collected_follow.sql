-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoices_collected_follow()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ids uuid[];
begin
  select array_agg(distinct x) into v_ids
    from old_rows o join new_rows n on n.id = o.id
    join public.invoices c on c.id = o.settled_by_invoice_id
   cross join lateral public.invoices_collected_by(n.id) x
   where n.settled_by_invoice_id is distinct from o.settled_by_invoice_id
     and (c.total_cents <= 0 or exists (select 1 from public.invoice_matches m where m.invoice_id = c.id));
  perform public.invoices_paid_follow(v_ids);
  return null;
end;
$function$
