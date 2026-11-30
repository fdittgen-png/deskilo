-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_pct_in(p_member_id uuid, p_first date, p_current integer)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when (public.member_frozen_terms(p_member_id, p_first)).id is not null
      then (public.member_frozen_terms(p_member_id, p_first)).subscription_pct
    when public.member_period_invoiced(p_member_id, p_first) then p_current
    else public.member_share_as_of(p_member_id, p_first, p_current) end
$function$
