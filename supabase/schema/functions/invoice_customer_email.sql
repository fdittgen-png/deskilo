-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_customer_email(p_invoice_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select nullif(btrim(p.email), '')
    from public.invoices i
    join public.members m on m.id = i.member_id
    join public.profiles p on p.id = m.user_id
   where i.id = p_invoice_id
     and p.email ~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$'
     and p.email !~ '[\r\n]';
$function$
