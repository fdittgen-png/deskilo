-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_accepted(p_workspace_id uuid, p_country text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.national_channel_acceptances a
                  where a.workspace_id = p_workspace_id
                    and a.country_code = upper(btrim(coalesce(p_country, '')))
                    and (a.environment = 'production'
                         or a.receipt ->> 'binding'
                            = public.national_channel_binding(p_workspace_id, a.channel)))
$function$
