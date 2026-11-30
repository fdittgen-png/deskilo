-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_frozen_terms(p_member_id uuid, p_first date)
 RETURNS member_period_terms
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.* from public.member_period_terms t
    join public.invoices i on i.id = t.invoice_id
   where t.member_id = p_member_id and t.period = to_char(p_first, 'YYYY-MM')
     and i.voided_at is null
     and position(i.id::text in coalesce(current_setting('deskilo.invoice_unseen', true), '')) = 0
   order by i.issued_at desc limit 1
$function$
