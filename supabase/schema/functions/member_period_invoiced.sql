-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_period_invoiced(p_member_id uuid, p_first date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.invoices i
     where i.member_id = p_member_id and i.period = to_char(p_first, 'YYYY-MM')
       and i.kind in ('subscription', 'full') and i.voided_at is null
       and position(i.id::text in coalesce(current_setting('deskilo.invoice_unseen', true), '')) = 0)
$function$
