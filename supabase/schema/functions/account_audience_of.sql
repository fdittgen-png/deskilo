-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_audience_of(p_user uuid, p_field text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select a.audience from public.account_field_audience a
      where a.user_id = p_user and a.field = p_field),
    case when p_field = 'reachability' then
      (select case when s.available then 'signed_in' else 'nobody' end
         from public.account_contact_settings s where s.user_id = p_user) end,
    case p_field when 'identity' then 'my_spaces'
                 when 'reachability' then 'my_spaces'
                 else 'nobody' end);
$function$
