-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_collective_json(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('invoice_id', case when r.may then s.collector_id end, 'number', case when r.may then s.collector_number end,
                            'divided', s.divided)
    from public.invoice_standing(p_invoice_id) s
   cross join lateral (select public.may_view_member_finances(s.collector_member_id) as may) r
   where s.collector_id is not null
$function$
