-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_withdrawal_terms(p_country text, p_day date, p_sessions integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select case when p_sessions = 1 and (t.value ->> 'dated_class_excepted')::boolean
                then jsonb_build_object('state', 'excepted')
                else jsonb_build_object('state', 'open', 'days', (t.value ->> 'days')::int,
                                        'until', p_day + (t.value ->> 'days')::int) end
           || jsonb_build_object('rule_id', t.id)
      from public.tax_reference t
     where t.domain = 'withdrawal_period' and t.key = 'online_pass' and t.country = upper(btrim(p_country)) and t.confirmed
       and t.valid_from <= p_day and (t.valid_to is null or t.valid_to > p_day)), jsonb_build_object('state', 'none'))
$function$
