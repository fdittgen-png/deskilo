-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoices_collected_approved()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.invoices_paid_follow(array(select public.invoices_collected_by(c.id)))
     from public.invoices c
    where c.id::text = new.payload ->> 'invoice_id' and c.workspace_id = new.workspace_id and c.kind = 'settlement' and c.total_cents <= 0;
  return null;
end;
$function$
