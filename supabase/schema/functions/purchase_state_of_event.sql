-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_state_of_event(p_status text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p_status
           when 'confirmed' then 'approved'
           when 'applied' then 'approved'
           when 'rejected' then 'rejected'
           when 'expired' then 'cancelled'
           else 'pending' end;
$function$
