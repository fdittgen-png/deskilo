-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_charge_place_day(p_charge reservation_charges)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('place', coalesce(le.text_facts #>> '{values,room}', p_charge.description),
                            'day', coalesce(le.text_facts #>> '{values,day}', le.occurred_on::text))
    from public.ledger_entries le where le.id = p_charge.ledger_charge_id;
$function$
