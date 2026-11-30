-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.number_sequence_pair_valid(p_date_part text, p_reset text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_date_part
    when 'none' then p_reset = 'never'
    when 'year' then p_reset in ('never', 'yearly')
    when 'year_month' then p_reset in ('never', 'yearly', 'monthly')
    else false
  end;
$function$
