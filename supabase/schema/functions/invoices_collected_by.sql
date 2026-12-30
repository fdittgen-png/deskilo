-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoices_collected_by(p_invoice_id uuid)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive inside(id) as (
    select i.id from public.invoices i where i.id = p_invoice_id
    union
    select i.id from inside x join public.invoices i on i.settled_by_invoice_id = x.id
  )
  select id from inside order by id
$function$
