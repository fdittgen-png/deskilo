-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_month_done(p_member_id uuid, p_period text, p_kind text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.invoices i
                  where i.member_id = p_member_id and i.period = p_period and i.kind in (p_kind, 'full')
                    and (p_kind = 'subscription' or i.voided_at is null))
$function$
