-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_second_person_told(p_second jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_second ? 'approved_by' then jsonb_build_object('approved_by',
                (select public.account_display_name(m.user_id) from public.members m where m.id = (p_second ->> 'approved_by')::uuid))
              else p_second end;
$function$
