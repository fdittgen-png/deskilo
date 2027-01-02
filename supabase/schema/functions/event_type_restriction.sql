-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_type_restriction(p_type text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p_type
    when 'privacy_incident' then 'managePrivacy'
    when 'member_left' then 'manageMembers'
    when 'payment_attempt_unreadable' then 'viewFinances'
  end;
$function$
