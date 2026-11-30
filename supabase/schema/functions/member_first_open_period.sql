-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_first_open_period(p_member_id uuid, p_day date)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select greatest(date_trunc('month', p_day)::date,
    coalesce((select (max(to_date(i.period || '-01', 'YYYY-MM-DD')) + interval '1 month')::date
                from public.invoices i
               where i.member_id = p_member_id and i.kind in ('subscription', 'full')
                 and i.voided_at is null
                 and position(i.id::text in coalesce(current_setting('deskilo.invoice_unseen', true), '')) = 0
                 and to_date(i.period || '-01', 'YYYY-MM-DD') >= date_trunc('month', p_day)::date),
             date_trunc('month', p_day)::date))
$function$
