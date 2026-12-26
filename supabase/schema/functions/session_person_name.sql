-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_person_name(p_member members)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(nullif(public.account_display_name(p_member.user_id), ''),
                  case when p_member.status = 'customer' then b.person end,
                  nullif(p_member.managed_name, ''), b.person, '')
    from (select (select nullif(btrim(btrim(x.first_name) || ' ' || btrim(x.last_name)), '')
                    from public.billing_parties x where x.member_id = p_member.id) as person) b;
$function$
